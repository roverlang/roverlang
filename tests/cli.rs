use std::process::{Command, Output};

fn cli(args: &[&str]) -> Output {
    Command::new(env!("CARGO_BIN_EXE_roverlang"))
        .args(args)
        .output()
        .unwrap()
}

#[test]
fn runs_hello() {
    let output = cli(&["run", "examples/hello.lua"]);
    assert!(output.status.success(), "{output:?}");
    assert_eq!(
        String::from_utf8_lossy(&output.stdout).trim_end(),
        "Hello from Roverlang!"
    );
    assert!(output.stderr.is_empty());
}

#[test]
fn loads_only_selected_libraries() {
    let output = cli(&["run", "tests/fixtures/restricted.lua"]);
    assert!(output.status.success(), "{output:?}");
}

#[test]
fn check_does_not_execute() {
    let file = "tests/fixtures/error.lua";
    let check = cli(&["check", file]);
    assert!(check.status.success());
    assert!(check.stdout.is_empty() && check.stderr.is_empty());
    let run = cli(&["run", file]);
    assert_eq!(run.status.code(), Some(1));
    assert!(run.stdout.is_empty());
    assert!(String::from_utf8_lossy(&run.stderr).contains("script executed"));
}

#[test]
fn invalid_source_and_missing_files_are_reported_on_stderr() {
    for file in [
        "tests/fixtures/invalid.lua",
        "tests/fixtures/no-such-file.lua",
    ] {
        let output = cli(&["check", file]);
        assert_eq!(output.status.code(), Some(1));
        assert!(output.stdout.is_empty());
        assert!(String::from_utf8_lossy(&output.stderr).contains(file));
    }
}

#[test]
fn bad_usage_is_distinct_from_script_failure() {
    assert_eq!(cli(&["run"]).status.code(), Some(2));
    assert_eq!(cli(&["unknown"]).status.code(), Some(2));
    assert!(cli(&["--help"]).status.success());
    let output = cli(&["--version"]);
    assert_eq!(
        String::from_utf8_lossy(&output.stdout).trim_end(),
        concat!("roverlang ", env!("CARGO_PKG_VERSION"))
    );
}

#[test]
fn machine_diagnostics_and_stdin_are_single_json_documents() {
    use std::{io::Write, process::Stdio};
    for args in [
        ["check", "tests/fixtures/invalid.lua", "--json"],
        ["api", "missing", "--json"],
    ] {
        let out = cli(&args);
        assert_eq!(out.status.code(), Some(1));
        assert!(out.stderr.is_empty());
        let reply: serde_json::Value = serde_json::from_slice(&out.stdout).unwrap();
        assert_eq!(reply["success"], false);
        assert!(reply["error"]["code"].is_string());
    }
    let mut child = Command::new(env!("CARGO_BIN_EXE_roverlang"))
        .args(["call", "json.encode", "--json", "-"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    child
        .stdin
        .take()
        .unwrap()
        .write_all(br#"{"value":{"ok":true}}"#)
        .unwrap();
    let output = child.wait_with_output().unwrap();
    assert!(output.status.success());
    let reply: serde_json::Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(reply["result"], r#"{"ok":true}"#);
}
