//! Build the whole tree in memory before writing. A late CRC error, unsafe
//! name or oversized member must not leave the first few files installed.
use super::{Context, Create, Failure, Result, fs, invalid, limit, unsafe_entry};
use crate::{
    permissions::{Access, descend, io_error},
    stdlib::{changes, tree},
};
use cap_std::fs::{Dir, OpenOptions};
use std::{
    collections::{BTreeMap, BTreeSet},
    ffi::OsStr,
    io::{Read, Write},
    path::Path,
};

pub(super) const MAX_ENTRIES: usize = 1024;

/// Reject names that change meaning across supported platforms, including
/// Windows device aliases and alternate streams, even on a Unix host.
fn validate(name: &str) -> Result<()> {
    if name.len() > 1024 || name.split('/').count() > 32 {
        return Err(limit());
    }
    for part in name.split('/') {
        let base = part
            .split('.')
            .next()
            .unwrap()
            .trim_end()
            .to_ascii_uppercase();
        let device = matches!(
            base.as_str(),
            "CON" | "PRN" | "AUX" | "NUL" | "CONIN$" | "CONOUT$"
        ) || base
            .strip_prefix("COM")
            .or_else(|| base.strip_prefix("LPT"))
            .is_some_and(|s| {
                matches!(
                    s,
                    "0" | "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8" | "9" | "¹" | "²" | "³"
                )
            });
        if part.is_empty()
            || part.ends_with(['.', ' '])
            || part.contains(['\\', ':', '*', '?', '"', '<', '>', '|'])
            || part.chars().any(char::is_control)
            || device
        {
            return Err(unsafe_entry());
        }
    }
    Ok(())
}

#[derive(Default)]
pub(super) struct Plan {
    // None represents a directory. Bytewise order puts each parent before
    // its children and gives reproducible order when creating an archive.
    pub(super) entries: BTreeMap<String, Option<Vec<u8>>>,
    explicit: BTreeSet<String>,
    folded: BTreeSet<String>,
    bytes: u64,
}

impl Plan {
    fn insert(&mut self, name: &str, data: Option<Vec<u8>>) -> Result<()> {
        if self.entries.len() >= MAX_ENTRIES {
            return Err(limit());
        }
        if !self.folded.insert(name.to_lowercase()) {
            return Err(unsafe_entry());
        }
        self.entries.insert(name.to_owned(), data);
        Ok(())
    }

    /// Count implicit directories too. One deep member must not create
    /// dozens of unbudgeted entries. An explicit parent may occur later.
    pub(super) fn add(
        &mut self,
        name: &str,
        dir: bool,
        size: u64,
        reader: impl Read,
    ) -> Result<()> {
        let name = if dir {
            name.strip_suffix('/').unwrap_or(name)
        } else {
            name
        };
        validate(name)?;
        if !self.explicit.insert(name.to_owned()) {
            return Err(unsafe_entry());
        }
        for (end, _) in name.match_indices('/') {
            let parent = &name[..end];
            match self.entries.get(parent) {
                Some(Some(_)) => return Err(unsafe_entry()),
                Some(None) => (),
                None => self.insert(parent, None)?,
            }
        }
        let remaining = fs::MAX_BYTES - self.bytes;
        if size > remaining {
            return Err(limit());
        }
        // Never allocate from an untrusted size field. Read through EOF for
        // checksum verification, including zero-length files and directories.
        let mut bytes = Vec::new();
        reader
            .take(remaining + 1)
            .read_to_end(&mut bytes)
            .map_err(|_| invalid())?;
        let actual = bytes.len() as u64;
        if actual > remaining {
            return Err(limit());
        }
        if actual != size || (dir && actual != 0) {
            return Err(invalid());
        }
        self.bytes += actual;
        if dir && self.entries.get(name) == Some(&None) {
            return Ok(());
        }
        self.insert(name, (!dir).then_some(bytes))
    }

    pub(super) fn collect(ctx: &Context, arg: &Create) -> Result<Self> {
        ctx.locate(&arg.destination, Access::Write)?;
        let (root, rel) = ctx.locate(&arg.source, Access::Read)?;
        let source = descend(root, &rel, false)?;
        let mut plan = Self::default();
        for entry in tree::snapshot(ctx, &source, true, MAX_ENTRIES)? {
            if entry.directory {
                plan.add(&entry.name, true, 0, std::io::empty())?;
            } else {
                validate(&entry.name)?;
                let path = Path::new(&arg.source).join(&entry.name);
                let file = fs::open(ctx, path.to_str().ok_or_else(unsafe_entry)?)?;
                let size = file.metadata().map_err(io_error)?.len();
                plan.add(&entry.name, false, size, file)?;
            }
        }
        Ok(plan)
    }

    fn write_tree(&self, stage: &Dir) -> Result<()> {
        for (name, data) in &self.entries {
            let path = Path::new(name);
            let dir = descend(stage, path.parent().unwrap(), false)?;
            let leaf = path.file_name().unwrap();
            // Exclusive creation catches additional OS-specific aliases, such
            // as Unicode normalization collisions on some filesystems.
            if let Some(bytes) = data {
                let mut options = OpenOptions::new();
                options.write(true).create_new(true);
                let mut file = dir.open_with(leaf, &options).map_err(io_error)?;
                file.write_all(bytes).map_err(io_error)?;
            } else {
                dir.create_dir(leaf).map_err(io_error)?;
            }
        }
        Ok(())
    }

    /// Stage under the authorized parent. The no-replace rename publishes
    /// only a complete tree and cannot clobber a concurrent destination.
    pub(super) fn publish(self, ctx: &Context, destination: &str) -> Result<u64> {
        let (root, rel) = ctx.locate(destination, Access::Write)?;
        let leaf = rel.file_name().ok_or_else(Failure::denied)?;
        let parent = descend(root, rel.parent().unwrap(), false)?;
        match parent.symlink_metadata(leaf) {
            Ok(_) => return Err(Failure::new("FS_EXISTS", "Destination exists")),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => (),
            Err(e) => return Err(io_error(e)),
        }
        ctx.checkpoint()?;
        let temp = format!("rover-{}", uuid::Uuid::new_v4().simple());
        parent.create_dir(&temp).map_err(io_error)?;
        let result = descend(&parent, Path::new(&temp), false)
            .and_then(|stage| self.write_tree(&stage))
            .and_then(|_| ctx.checkpoint())
            .and_then(|_| {
                changes::rename(&parent, OsStr::new(&temp), &parent, leaf).map_err(io_error)
            });
        if let Err(error) = result {
            // Only our newly created staging tree is eligible for cleanup.
            let _ = parent.remove_dir_all(&temp);
            return Err(error);
        }
        Ok(self.bytes)
    }
}
