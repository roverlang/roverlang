//! The host can narrow the available registry independently of resource grants.
//! Test the shipped binary so argument parsing and output policy are in scope.
use serde_json::Value;
use std::process::Command;

#[test]
fn operation_ceiling_applies_before_effects() {
    let dir = tempfile::tempdir().unwrap();
    let invoke = |args: &[&str]| {
        Command::new(env!("CARGO_BIN_EXE_roverlang"))
            .current_dir(dir.path())
            .args([
                "--allow-op=fs.read",
                "--allow-op=system.os",
                "--allow-write=.",
            ])
            .args(args)
            .output()
            .unwrap()
    };
    for args in [
        vec!["fs", "write", "out", "test"],
        vec![
            "call",
            "fs.write",
            "--json",
            r#"{"path":"out","text":"test"}"#,
        ],
        vec!["eval", "fs.write('out','test')"],
        vec![
            "--dry-run",
            "call",
            "fs.write",
            "--json",
            r#"{"path":"out","text":"test"}"#,
        ],
        vec!["fs", "read", "Cargo.toml"],
    ] {
        let out = invoke(&args);
        assert_eq!(out.status.code(), Some(1), "{args:?}");
        assert!(
            String::from_utf8_lossy(&[out.stdout, out.stderr].concat())
                .contains("PERMISSION_DENIED")
        );
        assert!(!dir.path().join("out").exists());
    }
    assert!(invoke(&["system", "os"]).status.success());
    assert!(
        !invoke(&["--allow-op=fs.*", "system", "os"])
            .status
            .success()
    );
    assert!(!invoke(&["--allow-op=", "system", "os"]).status.success());
    let listing: Value = serde_json::from_slice(&invoke(&["api", "--json"]).stdout).unwrap();
    assert_eq!(listing.as_array().unwrap().len(), 2);
    assert!(
        invoke(&[
            "eval",
            "local ok,e=pcall(fs.write,'out','x'); assert(not ok and e.code=='PERMISSION_DENIED')"
        ])
        .status
        .success()
    );
    assert!(!dir.path().join("out").exists());
}

#[test]
fn audited_errors_retain_status_without_caller_data() {
    let dir = tempfile::tempdir().unwrap();
    std::fs::write(dir.path().join("secret.lua"), "error('private-marker')").unwrap();
    for (args, code) in [
        (vec!["run", "secret.lua", "--json"], "LUA_RUNTIME"),
        (vec!["check", "private-marker", "--json"], "SCRIPT_IO"),
        (
            vec!["call", "private-marker", "--json", "{}"],
            "UNKNOWN_OPERATION",
        ),
        (
            vec!["call", "fs.read", "--json", r#"{"path":"private-marker"}"#],
            "PERMISSION_DENIED",
        ),
    ] {
        let out = Command::new(env!("CARGO_BIN_EXE_roverlang"))
            .current_dir(dir.path())
            .arg("--audit")
            .args(args)
            .output()
            .unwrap();
        assert_eq!(out.status.code(), Some(1));
        let reply: Value = serde_json::from_slice(&out.stdout).unwrap();
        assert_eq!(reply["error"]["code"], code);
        assert!(reply["error"].get("path").is_none());
        for data in [out.stdout, out.stderr] {
            assert!(!String::from_utf8_lossy(&data).contains("private-marker"));
        }
    }
}
