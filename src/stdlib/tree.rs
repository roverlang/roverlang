//! Traverse only through authorized handles. Patterns filter returned names,
//! never ambient paths, so globbing cannot expand a directory grant.
use super::PathArg;
use crate::{
    Context, Failure, Result,
    permissions::{Access, descend, io_error, is_link},
};
use cap_std::fs::Dir;
use std::path::Path;

const MAX_DEPTH: usize = 64;
const MAX_ENTRIES: usize = 100_000;

pub(super) struct Entry {
    pub(super) name: String,
    pub(super) directory: bool,
}

/// Collect a bounded snapshot before reporting success. Sort the complete
/// relative paths, since sorting each directory alone gives a different order
/// for siblings such as "a.txt" and "a/b".
pub(super) fn snapshot(
    ctx: &Context,
    root: &Dir,
    reject_links: bool,
    max_entries: usize,
) -> Result<Vec<Entry>> {
    let mut entries = Vec::new();
    visit(ctx, root, "", 0, reject_links, max_entries, &mut entries)?;
    entries.sort_unstable_by(|a, b| a.name.cmp(&b.name));
    Ok(entries)
}

fn visit(
    ctx: &Context,
    dir: &Dir,
    prefix: &str,
    depth: usize,
    reject_links: bool,
    max_entries: usize,
    out: &mut Vec<Entry>,
) -> Result<()> {
    for item in dir.entries().map_err(io_error)? {
        ctx.checkpoint()?;
        if depth >= MAX_DEPTH || out.len() >= max_entries {
            return Err(Failure::new(
                "LIMIT_EXCEEDED",
                format!("Tree exceeds 64 levels or {max_entries} entries"),
            ));
        }
        let leaf = item
            .map_err(io_error)?
            .file_name()
            .into_string()
            .map_err(|_| Failure::new("INVALID_UTF8", "File name is not UTF-8"))?;
        let meta = dir.symlink_metadata(&leaf).map_err(io_error)?;
        if is_link(&meta) || (!meta.is_dir() && !meta.is_file()) {
            if reject_links {
                return Err(Failure::denied());
            }
            continue;
        }
        let name = format!("{prefix}{leaf}");
        out.push(Entry {
            name: name.clone(),
            directory: meta.is_dir(),
        });
        if meta.is_dir() {
            let child = descend(dir, Path::new(&leaf), false)?;
            visit(
                ctx,
                &child,
                &format!("{name}/"),
                depth + 1,
                reject_links,
                max_entries,
                out,
            )?;
        }
    }
    Ok(())
}

fn scan(ctx: &Context, path: &str) -> Result<Vec<Entry>> {
    let (root, rel) = ctx.locate(path, Access::Read)?;
    let dir = descend(root, &rel, false).map_err(|e| e.at(path))?;
    snapshot(ctx, &dir, false, MAX_ENTRIES).map_err(|e| e.at(path))
}

pub(super) fn walk(ctx: &Context, arg: PathArg) -> Result<Vec<String>> {
    Ok(scan(ctx, &arg.path)?.into_iter().map(|e| e.name).collect())
}

#[derive(serde::Deserialize, schemars::JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct Glob {
    pattern: String,
    #[serde(default = "current")]
    root: String,
}
fn current() -> String {
    ".".to_owned()
}

/// Use the matcher only. The crate's filesystem iterator would bypass our
/// handles and implicitly follow links. Match slash-separated names on all OSes.
pub(super) fn glob(ctx: &Context, arg: Glob) -> Result<Vec<String>> {
    if arg.pattern.contains(['\\', '\0'])
        || arg.pattern.split('/').any(|p| matches!(p, "" | "." | ".."))
        || arg.pattern.len() > 1024
    {
        return Err(Failure::invalid(
            "Expected a relative /-separated glob up to 1024 bytes",
        ));
    }
    let pattern =
        glob::Pattern::new(&arg.pattern).map_err(|_| Failure::invalid("Invalid glob pattern"))?;
    let options = glob::MatchOptions {
        case_sensitive: true,
        require_literal_separator: true,
        require_literal_leading_dot: false,
    };
    Ok(scan(ctx, &arg.root)?
        .into_iter()
        .filter(|e| !e.directory && pattern.matches_with(&e.name, options))
        .map(|e| e.name)
        .collect())
}

#[derive(serde::Deserialize, schemars::JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct Remove {
    path: String,
    #[serde(default)]
    recursive: bool,
}

/// Check the entire subtree for links and unsupported entries before deleting
/// anything. Reverse lexical order visits children before their parent. Never
/// remove a new entry that appeared after the snapshot by clearing a directory
/// wholesale. An I/O error during the commit phase can still leave partial work.
fn clear(ctx: &Context, dir: &Dir) -> Result<()> {
    for entry in snapshot(ctx, dir, true, MAX_ENTRIES)?.into_iter().rev() {
        ctx.checkpoint()?;
        let path = Path::new(&entry.name);
        let parent = descend(dir, path.parent().unwrap(), false)?;
        let leaf = path.file_name().unwrap();
        if is_link(&parent.symlink_metadata(leaf).map_err(io_error)?) {
            return Err(Failure::denied());
        }
        if entry.directory {
            parent.remove_dir(leaf)
        } else {
            parent.remove_file(leaf)
        }
        .map_err(io_error)?;
    }
    Ok(())
}

pub(super) fn remove(ctx: &Context, arg: Remove) -> Result<bool> {
    let (parent, leaf, dir) = super::changes::source(ctx, &arg.path)?;
    ctx.checkpoint()?;
    if dir {
        if arg.recursive {
            let child = descend(&parent, Path::new(&leaf), false)?;
            clear(ctx, &child).map_err(|e| e.at(&arg.path))?;
            ctx.checkpoint()?;
        }
        parent.remove_dir(leaf)
    } else {
        parent.remove_file(leaf)
    }
    .map_err(|e| io_error(e).at(&arg.path))?;
    Ok(true)
}
