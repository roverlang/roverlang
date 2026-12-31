//! Filesystem handlers work only relative to the granted handles.
use super::PathArg;
use crate::{
    Context, Failure, Result,
    permissions::{Access, descend, io_error, is_link},
};
use cap_fs_ext::{FollowSymlinks, MetadataExt, OpenOptionsFollowExt};
use cap_std::fs::{File, Metadata, OpenOptions};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use std::io::{Read, Write};

pub(super) const MAX_BYTES: u64 = crate::limits::DATA as u64;

/// Check the entry type before opening so an ordinary read cannot block on
/// a named pipe. Reapply no-follow at open time in case the entry changed.
pub(super) fn open(ctx: &Context, path: &str) -> Result<File> {
    let (root, rel) = ctx.locate(path, Access::Read)?;
    let name = rel
        .file_name()
        .ok_or_else(|| Failure::new("FS_IO", "Expected a regular file"))?;
    let parent = descend(root, rel.parent().unwrap(), false)?;
    let meta = parent.symlink_metadata(name).map_err(io_error)?;
    if is_link(&meta) {
        return Err(Failure::denied());
    }
    if !meta.is_file() {
        return Err(Failure::new("FS_IO", "Expected a regular file"));
    }
    let mut options = OpenOptions::new();
    options.read(true).follow(FollowSymlinks::No);
    parent.open_with(name, &options).map_err(io_error)
}

/// Probe one byte beyond the limit. A metadata length check alone can race a
/// growing file, and silently returning a prefix can corrupt a subsequent edit.
pub(super) fn bounded(file: File) -> Result<Vec<u8>> {
    let mut bytes = Vec::new();
    file.take(MAX_BYTES + 1)
        .read_to_end(&mut bytes)
        .map_err(io_error)?;
    if bytes.len() as u64 > MAX_BYTES {
        return Err(Failure::new("LIMIT_EXCEEDED", "File exceeds 8 MiB"));
    }
    Ok(bytes)
}

pub(super) fn read(ctx: &Context, args: PathArg) -> Result<String> {
    open(ctx, &args.path)
        .and_then(bounded)
        .and_then(|v| {
            String::from_utf8(v).map_err(|_| Failure::new("INVALID_UTF8", "Expected UTF-8 text"))
        })
        .map_err(|e| e.at(&args.path))
}

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct WriteArgs {
    pub path: String,
    pub text: String,
    #[serde(default)]
    pub overwrite: bool,
}
#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct CopyArgs {
    source: String,
    destination: String,
    #[serde(default)]
    overwrite: bool,
}

/// New destinations use exclusive creation. Overwrites stage a new file beside
/// the target so a failed write cannot truncate the original or its hard links.
pub(super) fn store(
    ctx: &Context,
    path: &str,
    data: &[u8],
    overwrite: bool,
    source: Option<Metadata>,
) -> Result<u64> {
    let (root, rel) = ctx.locate(path, Access::Write)?;
    let name = rel
        .file_name()
        .ok_or_else(|| Failure::new("FS_IO", "Expected a file name"))?;
    let parent = descend(root, rel.parent().unwrap(), false)?;
    match parent.symlink_metadata(name) {
        Ok(meta) => {
            if is_link(&meta) {
                return Err(Failure::denied());
            }
            if !meta.is_file() {
                return Err(Failure::new("FS_IO", "Expected a regular file"));
            }
            if let Some(src) = source {
                // Compare metadata from open handles, including case aliases
                // and hard links. Windows needs handles for file identifiers.
                let mut opts = OpenOptions::new();
                opts.read(true).follow(FollowSymlinks::No);
                let dst = parent
                    .open_with(name, &opts)
                    .and_then(|f| f.metadata())
                    .map_err(io_error)?;
                if (src.dev(), src.ino()) == (dst.dev(), dst.ino()) {
                    return Err(Failure::invalid("Cannot copy onto the source"));
                }
            }
            if !overwrite {
                return Err(Failure::new("FS_EXISTS", "Destination exists"));
            }
        }
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => (),
        Err(e) => return Err(io_error(e)),
    }
    ctx.checkpoint()?;
    if ctx.call.preview {
        return Ok(data.len() as u64);
    }
    if overwrite {
        let mut temp = cap_tempfile::TempFile::new(&parent).map_err(io_error)?;
        temp.write_all(data).map_err(io_error)?;
        ctx.checkpoint()?;
        temp.replace(name).map_err(io_error)?;
    } else {
        let mut options = OpenOptions::new();
        options
            .write(true)
            .create_new(true)
            .follow(FollowSymlinks::No);
        let mut file = parent.open_with(name, &options).map_err(io_error)?;
        if let Err(e) = file.write_all(data) {
            drop(file);
            let _ = parent.remove_file(name);
            return Err(io_error(e));
        }
    }
    Ok(data.len() as u64)
}

pub(super) fn write(ctx: &Context, args: WriteArgs) -> Result<u64> {
    store(ctx, &args.path, args.text.as_bytes(), args.overwrite, None).map_err(|e| e.at(&args.path))
}

pub(super) fn copy(ctx: &Context, args: CopyArgs) -> Result<u64> {
    // Check both grants before doing I/O. No destination is created until
    // the entire bounded binary source has been read successfully.
    ctx.locate(&args.destination, Access::Write)?;
    let file = open(ctx, &args.source).map_err(|e| e.at(&args.source))?;
    let meta = file.metadata().map_err(io_error)?;
    let bytes = bounded(file).map_err(|e| e.at(&args.source))?;
    store(ctx, &args.destination, &bytes, args.overwrite, Some(meta))
        .map_err(|e| e.at(&args.destination))
}

pub(super) fn mkdirs(ctx: &Context, args: PathArg) -> Result<bool> {
    let (root, rel) = ctx.locate(&args.path, Access::Write)?;
    descend(root, &rel, true).map_err(|e| e.at(&args.path))?;
    Ok(true)
}

pub(super) fn list(ctx: &Context, args: PathArg) -> Result<Vec<String>> {
    let (root, rel) = ctx.locate(&args.path, Access::Read)?;
    let dir = descend(root, &rel, false).map_err(|e| e.at(&args.path))?;
    let mut names = vec![];
    for entry in dir.entries().map_err(io_error)? {
        ctx.checkpoint()?;
        if names.len() >= 100_000 {
            return Err(Failure::new(
                "LIMIT_EXCEEDED",
                "Directory exceeds 100000 entries",
            ));
        }
        names.push(
            entry
                .map_err(io_error)?
                .file_name()
                .into_string()
                .map_err(|_| Failure::new("INVALID_UTF8", "File name is not UTF-8"))?,
        );
    }
    names.sort();
    Ok(names)
}

#[derive(Serialize, JsonSchema)]
pub(super) struct Stat {
    kind: &'static str,
    size: Option<u64>,
}

pub(super) fn stat(ctx: &Context, args: PathArg) -> Result<Stat> {
    let (root, rel) = ctx.locate(&args.path, Access::Read)?;
    let meta = if let Some(name) = rel.file_name() {
        let dir = descend(root, rel.parent().unwrap(), false).map_err(|e| e.at(&args.path))?;
        dir.symlink_metadata(name)
    } else {
        root.dir_metadata()
    }
    .map_err(|e| io_error(e).at(&args.path))?;
    let kind = if is_link(&meta) {
        "symlink"
    } else if meta.is_dir() {
        "directory"
    } else if meta.is_file() {
        "file"
    } else {
        "other"
    };
    Ok(Stat {
        kind,
        size: (kind == "file").then(|| meta.len()),
    })
}

pub(super) fn exists(ctx: &Context, args: PathArg) -> Result<bool> {
    match stat(ctx, args) {
        Ok(_) => Ok(true),
        Err(e) if e.code == "FS_NOT_FOUND" => Ok(false),
        Err(e) => Err(e),
    }
}
