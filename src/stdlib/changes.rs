//! Name-changing operations use a checked parent and a single leaf component.
//! A grant authorizes contents only. Its root can never be the leaf.
use super::PathArg;
use crate::{
    Context, Failure, Result,
    permissions::{Access, descend, io_error, is_link},
};
use cap_std::fs::{Dir, OpenOptions};
use std::{ffi::OsString, io, path::Path};

fn parent(ctx: &Context, path: &str, access: Access) -> Result<(Dir, OsString)> {
    let (root, rel) = ctx.locate(path, access)?;
    let leaf = rel.file_name().ok_or_else(|| Failure::denied().at(path))?;
    let dir = descend(root, rel.parent().unwrap(), false).map_err(|e| e.at(path))?;
    Ok((dir, leaf.to_owned()))
}

pub(super) fn source(ctx: &Context, path: &str) -> Result<(Dir, OsString, bool)> {
    let (dir, leaf) = parent(ctx, path, Access::Delete)?;
    let meta = dir
        .symlink_metadata(&leaf)
        .map_err(|e| io_error(e).at(path))?;
    if is_link(&meta) || (!meta.is_dir() && !meta.is_file()) {
        return Err(Failure::denied().at(path));
    }
    Ok((dir, leaf, meta.is_dir()))
}

/// Temporary names persist across CLI invocations. Exclusivity comes from the
/// creation syscall, not the random suffix. Never fall back to the OS temp root.
fn temporary(ctx: &Context, path: &str, directory: bool) -> Result<String> {
    let (root, rel) = ctx.locate(path, Access::Write)?;
    let dir = descend(root, &rel, false).map_err(|e| e.at(path))?;
    let name = format!("rover-{}", uuid::Uuid::new_v4().simple());
    if directory {
        dir.create_dir(&name)
    } else {
        let mut opts = OpenOptions::new();
        opts.write(true).create_new(true);
        dir.open_with(&name, &opts).map(drop)
    }
    .map_err(|e| io_error(e).at(path))?;
    super::path::text(&Path::new(path).join(name))
}

pub(super) fn temp_file(ctx: &Context, arg: PathArg) -> Result<String> {
    temporary(ctx, &arg.path, false)
}
pub(super) fn temp_dir(ctx: &Context, arg: PathArg) -> Result<String> {
    temporary(ctx, &arg.path, true)
}

#[derive(serde::Deserialize, schemars::JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct Move {
    source: String,
    destination: String,
}

pub(super) fn move_entry(ctx: &Context, arg: Move) -> Result<bool> {
    // Check both sides before probing either. A failed cross-volume move
    // must not degrade into a copy followed by an unrelated deletion.
    ctx.locate(&arg.source, Access::Read)?;
    ctx.locate(&arg.destination, Access::Write)?;
    let (from, old, directory) = source(ctx, &arg.source)?;
    // Reject a cycle even in preview, before a rename can report OS-specific errors.
    if directory
        && ctx
            .grants
            .cwd
            .join(&arg.destination)
            .parent()
            .is_some_and(|p| p.starts_with(ctx.grants.cwd.join(&arg.source)))
    {
        return Err(Failure::invalid("Cannot move a directory into itself"));
    }
    let (to, new) = parent(ctx, &arg.destination, Access::Write)?;
    // Give aliases and existing directories a consistent error even where
    // the OS treats a case-only rename as success. The syscall still enforces
    // exclusion if the target appears between this check and the move.
    match to.symlink_metadata(&new) {
        Ok(_) => return Err(Failure::new("FS_EXISTS", "Destination exists").at(&arg.destination)),
        Err(e) if e.kind() == io::ErrorKind::NotFound => (),
        Err(e) => return Err(io_error(e).at(&arg.destination)),
    }
    ctx.checkpoint()?;
    if ctx.call.preview {
        return Ok(true);
    }
    rename(&from, &old, &to, &new).map_err(|e| io_error(e).at(&arg.destination))?;
    Ok(true)
}

#[cfg(any(target_os = "linux", target_os = "macos"))]
pub(super) fn rename(
    from: &Dir,
    old: &std::ffi::OsStr,
    to: &Dir,
    new: &std::ffi::OsStr,
) -> io::Result<()> {
    // One syscall prevents a competing writer from losing a newly created file.
    rustix::fs::renameat_with(from, old, to, new, rustix::fs::RenameFlags::NOREPLACE)
        .map_err(Into::into)
}

#[cfg(windows)]
pub(super) fn rename(
    from: &Dir,
    old: &std::ffi::OsStr,
    to: &Dir,
    new: &std::ffi::OsStr,
) -> io::Result<()> {
    use std::os::windows::{ffi::OsStrExt, io::AsRawHandle};
    use windows_sys::Win32::Storage::FileSystem::{GetFinalPathNameByHandleW, MoveFileExW};

    fn full(dir: &Dir, leaf: &std::ffi::OsStr) -> io::Result<Vec<u16>> {
        let mut buf = vec![0u16; 32768];
        // SAFETY: the directory outlives this call and the buffer length is
        // passed in UTF-16 code units. A short buffer is rejected before use.
        let n = unsafe {
            GetFinalPathNameByHandleW(dir.as_raw_handle(), buf.as_mut_ptr(), buf.len() as u32, 0)
        } as usize;
        if n == 0 {
            return Err(io::Error::last_os_error());
        }
        if n >= buf.len() {
            return Err(io::Error::other("Directory path too long"));
        }
        buf.truncate(n);
        const SEPARATOR: u16 = b'\\' as u16;
        if buf.last() != Some(&SEPARATOR) {
            buf.push(SEPARATOR);
        }
        buf.extend(leaf.encode_wide());
        buf.push(0);
        Ok(buf)
    }
    let src = full(from, old)?;
    let dst = full(to, new)?;
    // SAFETY: both checked names are live, NUL-terminated UTF-16 strings.
    // Zero flags disable both replacement and cross-volume copy fallback.
    if unsafe { MoveFileExW(src.as_ptr(), dst.as_ptr(), 0) } == 0 {
        return Err(io::Error::last_os_error());
    }
    Ok(())
}

#[cfg(not(any(windows, target_os = "linux", target_os = "macos")))]
pub(super) fn rename(_: &Dir, _: &std::ffi::OsStr, _: &Dir, _: &std::ffi::OsStr) -> io::Result<()> {
    Err(io::ErrorKind::Unsupported.into())
}
