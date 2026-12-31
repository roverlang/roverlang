//! One connection per operation. SQL text and bound data cross the registry
//! separately. Raw SQLite errors can contain SQL, paths or values, so expose
//! only stable diagnostic categories to scripts and machine callers.
mod policy;

use crate::{Context, Failure, Operation, Result, registry::define};
use rusqlite::{Connection, ErrorCode, PrepFlags, Statement, types::ValueRef};
use schemars::JsonSchema;
use serde::Deserialize;
use serde_json::{Value, json};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Deserialize, JsonSchema)]
#[serde(untagged)]
enum Parameter {
    Null,
    Integer(i64),
    Real(f64),
    Boolean(bool),
    Text(String),
}

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
struct Command {
    /// Exactly one statement. Use an anonymous ? for each parameter.
    sql: String,
    #[serde(default)]
    params: Vec<Parameter>,
}

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
struct Request {
    path: String,
    sql: String,
    #[serde(default)]
    params: Vec<Parameter>,
}

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
struct Batch {
    path: String,
    /// Ordered mutations. An error rolls back every earlier statement.
    statements: Vec<Command>,
}

fn limit() -> Failure {
    Failure::new("LIMIT_EXCEEDED", "SQLite operation exceeded its budget")
}

fn db_error(error: rusqlite::Error) -> Failure {
    use ErrorCode::*;
    match error.sqlite_error_code() {
        Some(AuthorizationForStatementDenied | ReadOnly | PermissionDenied) => Failure::denied(),
        Some(ConstraintViolation) => Failure::new("DB_CONSTRAINT", "Database constraint failed"),
        Some(DatabaseBusy | DatabaseLocked) => Failure::new("DB_BUSY", "Database is locked"),
        Some(NotADatabase | DatabaseCorrupt) => {
            Failure::new("DB_FORMAT", "Invalid SQLite database")
        }
        Some(CannotOpen | SystemIoFailure | DiskFull) => {
            Failure::new("DB_IO", "Database I/O failed")
        }
        Some(TooBig | OperationInterrupted) => limit(),
        _ if matches!(
            error,
            rusqlite::Error::MultipleStatement | rusqlite::Error::Empty
        ) =>
        {
            Failure::invalid("Expected one SQL statement")
        }
        _ => Failure::new("DB_SQL", "Invalid or unsupported SQL statement"),
    }
}

impl Command {
    fn validate(&self) -> Result<()> {
        if self.sql.trim().is_empty() || self.sql.contains('\0') {
            return Err(Failure::invalid("Expected nonempty SQL without NUL"));
        }
        // The driver recursively prepares trailing statements to reject
        // batches. Bound potential tail checks before entering the parser.
        if self.sql.len() > 65536 || self.params.len() > 256 || self.sql.matches(';').count() > 128
        {
            return Err(limit());
        }
        Ok(())
    }

    fn prepare<'a>(&self, conn: &'a Connection) -> Result<Statement<'a>> {
        let mut stmt = conn
            .prepare_with_flags(&self.sql, PrepFlags::SQLITE_PREPARE_NO_VTAB)
            .map_err(db_error)?;
        if stmt.parameter_count() != self.params.len() {
            return Err(Failure::invalid("SQL parameter count mismatch"));
        }
        for (i, p) in self.params.iter().enumerate() {
            // Reject sparse ?NNN and named slots. Binding by contiguous index
            // keeps the JSON list, Lua array and SQLite parameters aligned.
            let index = i + 1;
            if stmt.parameter_name(index).is_some() {
                return Err(Failure::invalid("Use anonymous ? parameters"));
            }
            match p {
                Parameter::Null => stmt.raw_bind_parameter(index, rusqlite::types::Null),
                Parameter::Integer(n) => stmt.raw_bind_parameter(index, *n),
                Parameter::Real(n) => stmt.raw_bind_parameter(index, *n),
                Parameter::Boolean(b) => stmt.raw_bind_parameter(index, *b),
                Parameter::Text(s) => stmt.raw_bind_parameter(index, s),
            }
            .map_err(db_error)?;
        }
        Ok(stmt)
    }
}

fn mutation(conn: &Connection, cmd: &Command) -> Result<u64> {
    let mut stmt = cmd.prepare(conn)?;
    if stmt.readonly() || stmt.column_count() != 0 {
        return Err(Failure::invalid(
            "Expected a mutation without returned rows",
        ));
    }
    // changes() retains the previous DML count across DDL. A per-command
    // total delta reports zero for CREATE and includes foreign-key cascades.
    let before = conn.total_changes();
    stmt.raw_execute().map_err(db_error)?;
    Ok(conn.total_changes() - before)
}

fn transaction(ctx: &Context, batch: Batch) -> Result<Vec<u64>> {
    if batch.statements.is_empty() {
        return Err(Failure::invalid("Expected at least one statement"));
    }
    if batch.statements.len() > 128 {
        return Err(limit());
    }
    for cmd in &batch.statements {
        cmd.validate()?;
    }
    let conn = policy::open(ctx, &batch.path, true)?;
    let changes = batch
        .statements
        .iter()
        .map(|cmd| mutation(&conn, cmd))
        .collect::<Result<Vec<_>>>()?;
    ctx.checkpoint()?;
    policy::commit(conn)?;
    Ok(changes)
}

fn execute(ctx: &Context, arg: Request) -> Result<u64> {
    let cmd = Command {
        sql: arg.sql,
        params: arg.params,
    };
    let changes = transaction(
        ctx,
        Batch {
            path: arg.path,
            statements: vec![cmd],
        },
    )?;
    Ok(changes[0])
}

fn cell(value: ValueRef<'_>) -> Result<Value> {
    let unsupported = || {
        Failure::new(
            "UNREPRESENTABLE",
            "Expected finite numbers, UTF-8 text or NULL. Use hex() for BLOBs",
        )
    };
    Ok(match value {
        ValueRef::Null => Value::Null,
        ValueRef::Integer(i) => i.into(),
        ValueRef::Real(f) if f.is_finite() => f.into(),
        ValueRef::Text(s) => std::str::from_utf8(s).map_err(|_| unsupported())?.into(),
        _ => return Err(unsupported()),
    })
}

type Record = BTreeMap<String, Value>;

fn query(ctx: &Context, arg: Request) -> Result<Vec<Record>> {
    let cmd = Command {
        sql: arg.sql,
        params: arg.params,
    };
    cmd.validate()?;
    let conn = policy::open(ctx, &arg.path, false)?;
    let mut stmt = cmd.prepare(&conn)?;
    if !stmt.readonly() || stmt.column_count() == 0 {
        return Err(Failure::invalid("Expected a read-only query"));
    }
    let names: Vec<_> = stmt.column_names().map(str::to_owned).collect();
    if names.iter().collect::<BTreeSet<_>>().len() != names.len() {
        return Err(Failure::invalid("Use unique result column names"));
    }
    let mut rows = stmt.raw_query();
    let mut records = Vec::new();
    let mut remaining = crate::limits::DATA - 2usize;
    while let Some(row) = rows.next().map_err(db_error)? {
        if records.len() >= 10_000 {
            return Err(limit());
        }
        let mut record = Record::new();
        // Charge escaped keys and values before retaining another row. Never
        // return a prefix as though it were a complete query result.
        remaining = remaining
            .checked_sub(2 + usize::from(!records.is_empty()))
            .ok_or_else(limit)?;
        for (i, name) in names.iter().enumerate() {
            let v = cell(row.get_ref(i).map_err(db_error)?)?;
            let cost = json!(name).to_string().len() + 1 + v.to_string().len() + usize::from(i > 0);
            remaining = remaining.checked_sub(cost).ok_or_else(limit)?;
            record.insert(name.clone(), v);
        }
        records.push(record);
    }
    Ok(records)
}

const ERRORS: &[&str] = &[
    "DB_IO",
    "DB_BUSY",
    "DB_FORMAT",
    "DB_SQL",
    "DB_CONSTRAINT",
    "LIMIT_EXCEEDED",
];
const WRITE: &[&str] = &["database.read", "database.write"];

pub(super) fn operations() -> Vec<Operation> {
    vec![
        define(
            "sqlite.query",
            "Read rows as objects using positional ? parameters",
            &["path", "sql", "params"],
            (&["database.read"], "read database"),
            &[
                "DB_NOT_FOUND",
                "DB_IO",
                "DB_BUSY",
                "DB_FORMAT",
                "DB_SQL",
                "DB_CONSTRAINT",
                "LIMIT_EXCEEDED",
                "UNREPRESENTABLE",
            ],
            json!({"path":"tasks.db","sql":"SELECT id, name FROM tasks WHERE id = ?","params":[1]}),
            query,
        ),
        define(
            "sqlite.execute",
            "Commit one mutation and return the change count",
            &["path", "sql", "params"],
            (WRITE, "create or modify database"),
            ERRORS,
            json!({"path":"tasks.db","sql":"INSERT INTO tasks(name) VALUES (?)","params":["build"]}),
            execute,
        ),
        define(
            "sqlite.transaction",
            "Commit ordered mutations together and return change counts",
            &["path", "statements"],
            (WRITE, "create or modify database atomically"),
            ERRORS,
            json!({"path":"tasks.db","statements":[{"sql":"CREATE TABLE tasks(id INTEGER PRIMARY KEY, name TEXT UNIQUE)"},{"sql":"INSERT INTO tasks(name) VALUES (?)","params":["test"]}]}),
            transaction,
        ),
    ]
}
