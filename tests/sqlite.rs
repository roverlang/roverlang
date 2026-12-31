//! Launch a fresh process for every operation. This catches accidental
//! in-memory persistence and verifies grants at the real host boundary.
use serde_json::{Value, json};
use std::{
    fs,
    path::Path,
    process::{Command, Output},
};

const READ: &str = "--allow-db-read=tasks.db";
const WRITE: &str = "--allow-db-write=tasks.db";
const BOTH: &[&str] = &[READ, WRITE];

fn run(root: &Path, grants: &[&str], args: &[&str]) -> Output {
    Command::new(env!("CARGO_BIN_EXE_roverlang"))
        .current_dir(root)
        .args(grants)
        .args(args)
        .output()
        .unwrap()
}

fn call(root: &Path, grants: &[&str], name: &str, input: Value) -> Value {
    let out = run(root, grants, &["call", name, "--json", &input.to_string()]);
    assert!(out.stderr.is_empty(), "{out:?}");
    let response: Value = serde_json::from_slice(&out.stdout).unwrap();
    assert_eq!(out.status.success(), response["success"], "{response}");
    response
}

fn execute(root: &Path, sql: &str) -> Value {
    call(
        root,
        BOTH,
        "sqlite.execute",
        json!({"path":"tasks.db","sql":sql}),
    )
}

fn query(root: &Path, sql: &str) -> Value {
    call(
        root,
        &[READ],
        "sqlite.query",
        json!({"path":"tasks.db","sql":sql}),
    )
}

fn initialize(root: &Path) {
    assert_eq!(
        execute(
            root,
            "CREATE TABLE tasks(id INTEGER PRIMARY KEY, name TEXT UNIQUE)"
        )["result"],
        0
    );
}

#[test]
fn adapter_parity_and_persistence() {
    for mode in ["call", "lua", "direct"] {
        let dir = tempfile::tempdir().unwrap();
        let p = dir.path();
        let name = "O'Brien'); -- 雪";
        let statements = json!([{"sql":"CREATE TABLE tasks(id INTEGER PRIMARY KEY, name TEXT UNIQUE)"},{"sql":"INSERT INTO tasks(name) VALUES (?)","params":[name]}]);
        for (method, sql, params, expected) in [
            ("transaction", "", statements, json!([0, 1])),
            (
                "execute",
                "INSERT INTO tasks(name) VALUES (?)",
                json!(["second"]),
                json!(1),
            ),
            (
                "query",
                "SELECT id,name FROM tasks WHERE id >= ? ORDER BY id",
                json!([1]),
                json!([{"id":1,"name":name},{"id":2,"name":"second"}]),
            ),
        ] {
            let op = format!("sqlite.{method}");
            let args = if method == "transaction" {
                json!(["tasks.db", params])
            } else {
                json!(["tasks.db", sql, params])
            };
            let input = if method == "transaction" {
                json!({"path":"tasks.db","statements":params})
            } else {
                json!({"path":"tasks.db","sql":sql,"params":params})
            };
            let script = format!(
                "local args=json.decode([==[{args}]==]) print(json.encode({op}(table.unpack(args))))"
            );
            let payload = input.to_string();
            let list = params.to_string();
            let command = match mode {
                "call" => vec!["call", &op, "--json", &payload],
                "lua" => vec!["eval", &script],
                _ if sql.is_empty() => vec!["sqlite", method, "tasks.db", &list],
                _ => vec!["sqlite", method, "tasks.db", sql, &list],
            };
            for flags in [
                &[WRITE][..],
                &[READ][..],
                &["--allow-read=.", "--allow-write=."][..],
            ] {
                if method == "query" && flags == [READ] {
                    continue;
                }
                let out = run(p, flags, &command);
                assert!(
                    !out.status.success() && format!("{out:?}").contains("PERMISSION_DENIED"),
                    "{mode} {op} {out:?}"
                );
            }
            if method == "transaction" {
                assert!(!p.join("tasks.db").exists());
            }
            let flags = if method == "query" { &[READ][..] } else { BOTH };
            let out = run(p, flags, &command);
            assert!(out.status.success(), "{out:?}");
            let result: Value = serde_json::from_slice(&out.stdout).unwrap();
            assert_eq!(result.get("result").unwrap_or(&result), &expected);
        }
        assert!(
            fs::read(p.join("tasks.db"))
                .unwrap()
                .starts_with(b"SQLite format 3\0")
        );
        assert!(!run(p, BOTH, &["fs", "read", "tasks.db"]).status.success());
    }
}

#[test]
fn rollback_includes_schema_and_does_not_disclose_data() {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    initialize(p);
    for (last, code) in [
        ("INSERT INTO tasks SELECT * FROM tasks", "DB_CONSTRAINT"),
        ("INSERT INTO missing VALUES (1)", "DB_SQL"),
        ("COMMIT", "PERMISSION_DENIED"),
        ("SAVEPOINT manual", "PERMISSION_DENIED"),
        ("INSERT INTO tasks(name) VALUES (?)", "INVALID_ARGUMENT"),
    ] {
        let input = json!({"path":"tasks.db","statements":[
            {"sql":"CREATE TABLE transient(x)"},
            {"sql":"INSERT INTO tasks(name) VALUES (?)","params":["do-not-print"]},
            {"sql":last}
        ]});
        let err = call(p, BOTH, "sqlite.transaction", input);
        assert_eq!(err["error"]["code"], code, "{err}");
        assert!(!err.to_string().contains("do-not-print"));
        assert_eq!(query(p, "SELECT name FROM tasks")["result"], json!([]));
        assert_eq!(
            query(p, "SELECT name FROM sqlite_schema WHERE name='transient'")["result"],
            json!([])
        );
    }
    assert_eq!(
        execute(p, "CREATE TABLE child(parent INTEGER REFERENCES tasks(id))")["result"],
        0
    );
    assert_eq!(
        execute(p, "INSERT INTO child VALUES (7)")["error"]["code"],
        "DB_CONSTRAINT"
    );
}

#[test]
fn scalar_bindings_and_invalid_results() {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    initialize(p);
    let response = call(
        p,
        &[READ],
        "sqlite.query",
        json!({"path":"tasks.db","sql":"SELECT ? AS a, ? AS b, ? AS c, ? AS d, ? AS e","params":[null,i64::MIN,1.25,true,"a\0b"]}),
    );
    assert_eq!(
        response["result"],
        json!([{"a":null,"b":i64::MIN,"c":1.25,"d":1,"e":"a\0b"}])
    );
    for (sql, code) in [
        ("SELECT 1 AS x, 2 AS x", "INVALID_ARGUMENT"),
        ("SELECT ?", "INVALID_ARGUMENT"),
        ("SELECT 1; SELECT 2", "INVALID_ARGUMENT"),
        ("SELECT x'FF'", "UNREPRESENTABLE"),
        ("SELECT CAST(x'FF' AS TEXT)", "UNREPRESENTABLE"),
        ("SELECT 1e999", "UNREPRESENTABLE"),
        (
            "WITH RECURSIVE n(i) AS (VALUES(0) UNION ALL SELECT i+1 FROM n WHERE i<10000) SELECT i FROM n",
            "LIMIT_EXCEEDED",
        ),
        (
            "WITH RECURSIVE n(i) AS (VALUES(0) UNION ALL SELECT i+1 FROM n) SELECT sum(i) FROM n",
            "LIMIT_EXCEEDED",
        ),
    ] {
        let result = query(p, sql);
        assert_eq!(result["error"]["code"], code, "{sql} {result}");
    }
    for (sql, params) in [
        ("SELECT :name", json!([1])),
        ("SELECT ?1", json!([1])),
        ("SELECT ?", json!([{}])),
        ("SELECT 1", json!([1])),
    ] {
        let result = call(
            p,
            &[READ],
            "sqlite.query",
            json!({"path":"tasks.db","sql":sql,"params":params}),
        );
        assert_eq!(result["error"]["code"], "INVALID_ARGUMENT", "{result}");
    }
    assert_eq!(
        execute(p, "INSERT INTO tasks(name) VALUES ('x') RETURNING id")["error"]["code"],
        "INVALID_ARGUMENT"
    );
    assert_eq!(query(p, "SELECT * FROM tasks")["result"], json!([]));
}

#[test]
fn no_implicit_access_or_secondary_databases() {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    assert_eq!(query(p, "SELECT 1")["error"]["code"], "DB_NOT_FOUND");
    assert!(!p.join("tasks.db").exists());
    initialize(p);
    for sql in [
        "ATTACH DATABASE 'other.db' AS other",
        "PRAGMA user_version=1",
        "BEGIN",
        "ROLLBACK",
        "CREATE TEMP TABLE tmp(x)",
    ] {
        let result = execute(p, sql);
        assert_eq!(
            result["error"]["code"], "PERMISSION_DENIED",
            "{sql} {result}"
        );
    }
    for sql in [
        "DELETE FROM tasks",
        "PRAGMA database_list",
        "SELECT load_extension('missing')",
        "VACUUM INTO 'other.db'",
    ] {
        assert_eq!(query(p, sql)["success"], false, "{sql}");
    }
    assert_eq!(execute(p, "VACUUM INTO 'other.db'")["success"], false);
    assert!(!p.join("other.db").exists());
    for name in ["other.db", "tasks.db.copy"] {
        let denied = call(
            p,
            BOTH,
            "sqlite.execute",
            json!({"path":name,"sql":"CREATE TABLE t(x)"}),
        );
        assert_eq!(denied["error"]["code"], "PERMISSION_DENIED");
        assert!(!p.join(name).exists());
    }
    for path in ["file:other.db", "../other.db", ":memory:"] {
        let bad = call(
            p,
            BOTH,
            "sqlite.query",
            json!({"path":path,"sql":"SELECT 1"}),
        );
        assert_eq!(bad["error"]["code"], "INVALID_ARGUMENT");
    }
    fs::write(p.join("tasks.db-wal"), b"marker").unwrap();
    assert_eq!(query(p, "SELECT 1")["error"]["code"], "DB_FORMAT");
    assert_eq!(fs::read(p.join("tasks.db-wal")).unwrap(), b"marker");
}

#[test]
fn links_and_invalid_files_are_refused() {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    fs::write(p.join("tasks.db"), b"ordinary content").unwrap();
    assert_eq!(
        execute(p, "CREATE TABLE t(x)")["error"]["code"],
        "DB_FORMAT"
    );
    assert_eq!(fs::read(p.join("tasks.db")).unwrap(), b"ordinary content");
    fs::rename(p.join("tasks.db"), p.join("original")).unwrap();
    fs::create_dir(p.join("target")).unwrap();
    for leaf in ["tasks.db", "tasks.db-journal"] {
        #[cfg(unix)]
        std::os::unix::fs::symlink(p.join("original"), p.join(leaf)).unwrap();
        #[cfg(windows)]
        assert!(
            Command::new("cmd")
                .current_dir(p)
                .args(["/c", "mklink", "/J", leaf, "target"])
                .status()
                .unwrap()
                .success()
        );
        assert_eq!(
            execute(p, "CREATE TABLE t(x)")["error"]["code"],
            "PERMISSION_DENIED"
        );
        #[cfg(unix)]
        fs::remove_file(p.join(leaf)).unwrap();
        #[cfg(windows)]
        fs::remove_dir(p.join(leaf)).unwrap();
    }
    assert_eq!(fs::read(p.join("original")).unwrap(), b"ordinary content");
}

#[test]
fn commit_failure_and_locked_writes_leave_no_changes() {
    let dir = tempfile::tempdir().unwrap();
    let p = dir.path();
    initialize(p);
    let ddl =
        "CREATE TABLE child(parent INTEGER REFERENCES tasks(id) DEFERRABLE INITIALLY DEFERRED)";
    assert_eq!(execute(p, ddl)["result"], 0);
    // Both statements succeed individually. Only COMMIT checks this reference.
    let response = call(
        p,
        BOTH,
        "sqlite.transaction",
        json!({
            "path":"tasks.db",
            "statements":[
                {"sql":"INSERT INTO tasks(name) VALUES ('temporary')"},
                {"sql":"INSERT INTO child VALUES (99)"}
            ]
        }),
    );
    assert_eq!(response["error"]["code"], "DB_CONSTRAINT");
    assert_eq!(query(p, "SELECT id FROM tasks")["result"], json!([]));
    assert_eq!(query(p, "SELECT parent FROM child")["result"], json!([]));

    // Hold a real writer lock across a second process. A busy failure must
    // release all resources so that the next independent invocation succeeds.
    let writer = rusqlite::Connection::open(p.join("tasks.db")).unwrap();
    writer.execute_batch("BEGIN IMMEDIATE").unwrap();
    let insert = "INSERT INTO tasks(name) VALUES ('once')";
    let blocked = execute(p, insert);
    assert_eq!(blocked["error"]["code"], "DB_BUSY", "{blocked}");
    writer.execute_batch("ROLLBACK").unwrap();
    assert_eq!(execute(p, insert)["result"], 1);
    assert_eq!(
        query(p, "SELECT count(*) AS n FROM tasks")["result"],
        json!([{"n":1}])
    );
}
