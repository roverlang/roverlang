//! Grants are supplied by the invoking host. Scripts and structured argument
//! objects never get access to a grant constructor or an ambient directory.
use crate::{Failure, Result};
use cap_fs_ext::DirExt;
use cap_std::{ambient_authority, fs::Dir};
use std::path::{Component, Path, PathBuf};
use std::sync::{
    Arc,
    atomic::{AtomicBool, Ordering},
};

struct Root {
    path: PathBuf,
    dir: Dir,
}

/// Directory handles pin the selected roots for the lifetime of an invocation.
pub struct Context {
    pub(crate) call: CallState,
    pub(crate) grants: Grants,
}

/// A fresh call state never replaces pinned host handles.
#[derive(Default)]
pub(crate) struct CallState {
    pub(crate) preview: bool,
    pub(crate) audit: bool,
    pub(crate) deadline: Option<std::time::Instant>,
    // A worker replaces only this token between calls. Grants remain pinned.
    pub(crate) cancellation: Arc<AtomicBool>,
}
pub(crate) struct Grants {
    pub(crate) cwd: PathBuf,
    db_reads: Vec<PathBuf>,
    db_writes: Vec<PathBuf>,
    reads: Vec<Root>,
    writes: Vec<Root>,
    deletes: Vec<Root>,
    pub(crate) variables: Vec<String>,
    operations: std::collections::BTreeSet<String>,
    pub(crate) read_origins: Vec<url::Origin>,
    pub(crate) origins: Vec<url::Origin>,
    pub(crate) programs: Vec<PathBuf>,
}

pub(crate) enum Access {
    Read,
    Write,
    Delete,
}

impl Context {
    pub fn new() -> Result<Self> {
        let cwd = std::env::current_dir()
            .map_err(|_| Failure::new("FS_IO", "Cannot determine working directory"))?;
        Ok(Self {
            call: CallState::default(),
            grants: Grants {
                cwd,
                db_reads: vec![],
                db_writes: vec![],
                reads: vec![],
                writes: vec![],
                deletes: vec![],
                variables: vec![],
                programs: vec![],
                origins: vec![],
                read_origins: vec![],
                operations: Default::default(),
            },
        })
    }

    /// Only the launching host selects these modes. A call cannot change
    /// either choice through its arguments or MCP metadata.
    pub fn modes(&mut self, audit: bool, preview: bool) {
        self.call.audit = audit;
        self.call.preview = preview;
    }

    /// Nested blocking calls share the remaining script time. Standalone
    /// operations and long-lived MCP sessions retain their own timeouts.
    pub(crate) fn until(&self, local: std::time::Instant) -> std::time::Instant {
        self.call.deadline.map_or(local, |end| end.min(local))
    }

    pub(crate) fn cancelled(&self) -> bool {
        self.call.cancellation.load(Ordering::Acquire)
    }

    pub(crate) fn checkpoint(&self) -> Result<()> {
        if self
            .call
            .deadline
            .is_some_and(|end| std::time::Instant::now() >= end)
        {
            return Err(Failure::new("LIMIT_EXCEEDED", "Script deadline reached"));
        }
        if self.cancelled() {
            return Err(Failure::new("CANCELLED", "Operation cancelled"));
        }
        Ok(())
    }

    /// Hosts that omit the optional operation list retain normal discovery.
    /// A named operation still needs its own resource grants.
    pub fn permits_operation(&self, name: &str) -> bool {
        self.grants.operations.is_empty() || self.grants.operations.contains(name)
    }

    /// Parse one trusted host grant. Repeating a flag accumulates authority
    /// for this invocation only. File operations never consult the environment.
    pub fn grant(&mut self, flag: &str, value: &str) -> Result<()> {
        if value.is_empty() {
            return Err(Failure::invalid("Empty grant"));
        }
        match flag {
            "--allow-db-read" | "--allow-db-write" => {
                let file = self.database_name(value)?;
                if flag == "--allow-db-read" {
                    self.grants.db_reads.push(file);
                } else {
                    self.grants.db_writes.push(file);
                }
            }
            "--allow-op" => {
                if !crate::registry::known(value) {
                    return Err(Failure::invalid(
                        "Expected an exact registered operation name",
                    ));
                }
                self.grants.operations.insert(value.to_owned());
            }
            "--allow-net" | "--allow-net-read" => {
                let url = network_url(value)?;
                // A path on a grant could imply narrower authority than we enforce.
                let authority = value.split_once("://").unwrap().1;
                if authority
                    .strip_suffix('/')
                    .unwrap_or(authority)
                    .contains('/')
                    || url.query().is_some()
                {
                    return Err(Failure::invalid(
                        "Expected an HTTP(S) origin without a path",
                    ));
                }
                if flag == "--allow-net-read" {
                    self.grants.read_origins.push(url.origin());
                } else {
                    self.grants.origins.push(url.origin());
                }
            }
            "--allow-env" if !value.contains('=') => self.grants.variables.push(value.to_owned()),
            "--allow-exec" => {
                let path = self.grants.cwd.join(value);
                if !path.is_file() {
                    return Err(Failure::invalid("Expected an executable file").at(value));
                }
                self.grants.programs.push(path);
            }
            "--allow-read" | "--allow-write" | "--allow-delete" => {
                let path = self.grants.cwd.join(value);
                let dir = Dir::open_ambient_dir(&path, ambient_authority()).map_err(|_| {
                    Failure::invalid("Expected an accessible directory root").at(value)
                })?;
                let roots = match flag {
                    "--allow-read" => &mut self.grants.reads,
                    "--allow-write" => &mut self.grants.writes,
                    _ => &mut self.grants.deletes,
                };
                roots.push(Root { path, dir });
            }
            _ => return Err(Failure::invalid("Unknown grant or invalid name")),
        }
        Ok(())
    }

    /// Database grants select a literal file. Never interpret a database URI
    /// or let a payload redirect the host's grant through parent components.
    fn database_name(&self, raw: &str) -> Result<PathBuf> {
        let path = self.grants.cwd.join(raw);
        if raw.is_empty()
            || raw.contains('\0')
            || raw == ":memory:"
            || raw.starts_with("file:")
            || path.file_name().is_none()
            || path.components().any(|c| c == Component::ParentDir)
        {
            return Err(Failure::invalid("Expected a literal database file path"));
        }
        Ok(path)
    }

    pub(crate) fn database(&self, raw: &str, write: bool) -> Result<PathBuf> {
        let path = self.database_name(raw)?;
        if !self.grants.db_reads.contains(&path)
            || (write && !self.grants.db_writes.contains(&path))
        {
            return Err(Failure::denied());
        }
        Ok(path)
    }

    /// Select a root by component prefix *before* probing the filesystem.
    /// Existing and missing names outside the grants yield identical errors.
    pub(crate) fn locate(&self, raw: &str, access: Access) -> Result<(&Dir, PathBuf)> {
        if raw.is_empty() || raw.contains('\0') {
            return Err(Failure::invalid("Invalid path").at(raw));
        }
        let absolute = self.grants.cwd.join(raw);
        let roots = match access {
            Access::Read => &self.grants.reads,
            Access::Write => &self.grants.writes,
            Access::Delete => &self.grants.deletes,
        };
        let root = roots
            .iter()
            .filter(|r| absolute.starts_with(&r.path))
            .max_by_key(|r| r.path.components().count())
            .ok_or_else(|| Failure::denied().at(raw))?;
        let relative = absolute.strip_prefix(&root.path).unwrap();
        if relative
            .components()
            .any(|c| !matches!(c, Component::Normal(_)))
        {
            return Err(Failure::denied().at(raw));
        }
        Ok((&root.dir, relative.to_owned()))
    }
}

/// Descend one component at a time. Never use an approved string to reopen
/// an ambient path. Reject even in-root links to keep the policy predictable.
pub(crate) fn descend(root: &Dir, path: &Path, create: bool) -> Result<Dir> {
    let mut dir = root.try_clone().map_err(io_error)?;
    for segment in path.iter() {
        if create
            && let Err(e) = dir.create_dir(segment)
            && e.kind() != std::io::ErrorKind::AlreadyExists
        {
            return Err(io_error(e));
        }
        if is_link(&dir.symlink_metadata(segment).map_err(io_error)?) {
            return Err(Failure::denied());
        }
        dir = dir.open_dir_nofollow(segment).map_err(io_error)?;
    }
    Ok(dir)
}

pub(crate) fn io_error(e: std::io::Error) -> Failure {
    use std::io::ErrorKind::*;
    match e.kind() {
        NotFound => Failure::new("FS_NOT_FOUND", "File does not exist"),
        PermissionDenied => Failure::denied(),
        AlreadyExists => Failure::new("FS_EXISTS", "Destination exists"),
        _ => Failure::new("FS_IO", "Filesystem operation failed"),
    }
}

/// Windows junctions are reparse points but are not always reported as symlinks.
pub(crate) fn is_link(meta: &cap_std::fs::Metadata) -> bool {
    #[cfg(windows)]
    {
        cap_fs_ext::OsMetadataExt::file_attributes(meta) & 0x400 != 0
    }
    #[cfg(not(windows))]
    {
        meta.is_symlink()
    }
}

/// Use the same parser for grants and requests. Compare origins after port,
/// host and IDNA normalization and send only the normalized URL to transport.
pub(crate) fn network_url(raw: &str) -> Result<url::Url> {
    let invalid =
        || Failure::invalid("Expected an absolute HTTP(S) URL without credentials or fragment");
    let (scheme, rest) = raw.split_once("://").ok_or_else(invalid)?;
    if !(scheme.eq_ignore_ascii_case("http") || scheme.eq_ignore_ascii_case("https"))
        || rest.starts_with('/')
        || raw.contains('\\')
        || raw.chars().any(|c| c.is_control() || c.is_whitespace())
    {
        return Err(invalid());
    }
    let url = url::Url::parse(raw).map_err(|_| invalid())?;
    if !matches!(url.scheme(), "http" | "https")
        || !url.username().is_empty()
        || url.password().is_some()
        || url.fragment().is_some()
        || url.port() == Some(0)
    {
        return Err(invalid());
    }
    Ok(url)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{Duration, Instant};

    #[test]
    fn deadlines_only_shorten_local_timeouts() {
        let mut ctx = Context::new().unwrap();
        let now = Instant::now();
        let later = now + Duration::from_secs(30);
        assert_eq!(ctx.until(later), later);
        ctx.call.deadline = Some(now + Duration::from_secs(10));
        assert_eq!(ctx.until(later), ctx.call.deadline.unwrap());
        assert_eq!(ctx.until(now), now);
        ctx.call.deadline = Some(now);
        assert_eq!(ctx.checkpoint().unwrap_err().code, "LIMIT_EXCEEDED");
    }
}
