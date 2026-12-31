//! SQLite manages locks and rollback journals by filename. The host grants
//! one database in a trusted directory, separately from general file access.
use super::{Context, Failure, Result, db_error};
use rusqlite::{
    Connection, OpenFlags,
    config::DbConfig,
    hooks::{AuthAction, AuthContext, Authorization},
    limits::Limit,
};
use std::{
    fs,
    io::{ErrorKind, Read},
    path::Path,
    time::Duration,
};

fn io_failure() -> Failure {
    Failure::new("DB_IO", "Cannot access database or journal")
}

/// Reject links, including Windows junctions. Resolve the host-selected parent
/// once, then let SQLite open the final component with NOFOLLOW as well.
fn regular(path: &Path) -> Result<bool> {
    let meta = match fs::symlink_metadata(path) {
        Ok(meta) => meta,
        Err(e) if e.kind() == ErrorKind::NotFound => return Ok(false),
        Err(_) => return Err(io_failure()),
    };
    #[cfg(windows)]
    {
        use std::os::windows::fs::MetadataExt;
        if meta.file_attributes() & 0x400 != 0 {
            return Err(Failure::denied());
        }
    }
    if !meta.is_file() || meta.is_symlink() {
        return Err(Failure::denied());
    }
    Ok(true)
}

/// Limit this alpha to ordinary rollback-journal databases. Opening a WAL
/// database for a query can otherwise create shared-memory sidecars.
fn check_files(path: &Path, write: bool) -> Result<()> {
    for suffix in ["-journal", "-wal", "-shm"] {
        let mut name = path.as_os_str().to_owned();
        name.push(suffix);
        if regular(Path::new(&name))? && suffix != "-journal" {
            return Err(Failure::new("DB_FORMAT", "WAL databases are unsupported"));
        }
    }
    if regular(path)? {
        let mut header = Vec::new();
        fs::File::open(path)
            .and_then(|f| f.take(20).read_to_end(&mut header))
            .map_err(|_| io_failure())?;
        if !header.is_empty()
            && (header.len() != 20
                || !header.starts_with(b"SQLite format 3\0")
                || header[18..] != [1, 1])
        {
            return Err(Failure::new(
                "DB_FORMAT",
                "Expected a rollback-journal SQLite database",
            ));
        }
    } else if !write {
        return Err(Failure::new("DB_NOT_FOUND", "Database does not exist"));
    }
    Ok(())
}

pub(super) fn open(ctx: &Context, raw: &str, write: bool) -> Result<Connection> {
    let requested = ctx.database(raw, write)?;
    let parent =
        fs::canonicalize(requested.parent().ok_or_else(io_failure)?).map_err(|_| io_failure())?;
    let path = parent.join(requested.file_name().ok_or_else(io_failure)?);
    check_files(&path, write)?;
    let access = if write {
        OpenFlags::SQLITE_OPEN_READ_WRITE | OpenFlags::SQLITE_OPEN_CREATE
    } else {
        OpenFlags::SQLITE_OPEN_READ_ONLY
    };
    let mut conn = Connection::open_with_flags(
        path,
        access | OpenFlags::SQLITE_OPEN_NOFOLLOW | OpenFlags::SQLITE_OPEN_NO_MUTEX,
    )
    .map_err(db_error)?;
    conn.busy_timeout(Duration::from_secs(2))
        .map_err(db_error)?;
    for (setting, value) in [
        (DbConfig::SQLITE_DBCONFIG_DEFENSIVE, true),
        (DbConfig::SQLITE_DBCONFIG_TRUSTED_SCHEMA, false),
        (DbConfig::SQLITE_DBCONFIG_ENABLE_FKEY, true),
        (DbConfig::SQLITE_DBCONFIG_DQS_DML, false),
        (DbConfig::SQLITE_DBCONFIG_DQS_DDL, false),
    ] {
        conn.set_db_config(setting, value).map_err(db_error)?;
    }
    for (setting, value) in [
        (Limit::SQLITE_LIMIT_ATTACHED, 0),
        (Limit::SQLITE_LIMIT_VARIABLE_NUMBER, 256),
        (Limit::SQLITE_LIMIT_COLUMN, 128),
        (Limit::SQLITE_LIMIT_LENGTH, crate::limits::DATA as i32),
        (Limit::SQLITE_LIMIT_SQL_LENGTH, 65536),
    ] {
        conn.set_limit(setting, value).map_err(db_error)?;
    }
    // Count work across the whole operation, including queries returning few
    // rows after a costly recursive CTE. This is not a wall-clock deadline.
    let cancelled = ctx.call.cancellation.clone();
    let mut ticks = 0;
    conn.progress_handler(
        1000,
        Some(move || {
            ticks += 1;
            ticks > 10_000 || cancelled.load(std::sync::atomic::Ordering::Acquire)
        }),
    )
    .map_err(db_error)?;
    conn.execute_batch("PRAGMA temp_store=MEMORY")
        .map_err(db_error)?;
    if write {
        // Transaction control is private. Install the user policy only after
        // BEGIN, then remove it solely for the host's final COMMIT.
        conn.execute_batch("BEGIN IMMEDIATE").map_err(db_error)?;
    } else {
        conn.execute_batch("PRAGMA query_only=ON")
            .map_err(db_error)?;
    }
    conn.authorizer(Some(move |auth: AuthContext<'_>| authorize(auth, write)))
        .map_err(db_error)?;
    Ok(conn)
}

/// Authorize SQLite's parsed actions instead of inspecting SQL prefixes.
/// Unknown actions, explicit transaction boundaries, PRAGMA, ATTACH, extension
/// loading and virtual tables stay outside the caller's authority.
fn authorize(auth: AuthContext<'_>, write: bool) -> Authorization {
    use AuthAction::*;
    let allowed = match auth.action {
        Select | Read { .. } | Recursive => true,
        Function { function_name } => !function_name.eq_ignore_ascii_case("load_extension"),
        Insert { .. }
        | Update { .. }
        | Delete { .. }
        | CreateTable { .. }
        | CreateIndex { .. }
        | DropTable { .. }
        | DropIndex { .. }
        | AlterTable { .. }
        | Reindex { .. } => write,
        _ => false,
    };
    if allowed {
        Authorization::Allow
    } else {
        Authorization::Deny
    }
}

/// A failed statement returns before this point. Dropping that call's private
/// connection rolls back the transaction, including transactional DDL.
pub(super) fn commit(mut conn: Connection) -> Result<()> {
    conn.authorizer(None::<fn(AuthContext<'_>) -> Authorization>)
        .map_err(db_error)?;
    conn.execute_batch("COMMIT").map_err(db_error)
}
