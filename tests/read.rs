//! The same fixture and grant must have the same meaning in each adapter.
use serde_json::{Value, json};
use std::{
    fs,
    path::Path,
    process::{Command, Output},
};

fn invoke(root: &Path, grant: bool, args: &[&str]) -> Output {
    let mut cmd = Command::new(env!("CARGO_BIN_EXE_roverlang"));
    if grant {
        cmd.arg("--allow-read=data");
    }
    cmd.current_dir(root).args(args).output().unwrap()
}

fn compare(root: &Path, grant: bool, path: &str, expected: Result<&str, &str>) {
    let arg = json!({"path":path}).to_string();
    let call = invoke(root, grant, &["call", "fs.read", "--json", &arg]);
    assert!(call.stderr.is_empty(), "{call:?}");
    let body: Value = serde_json::from_slice(&call.stdout).unwrap();
    let cli = invoke(root, grant, &["fs", "read", path]);
    let lua = invoke(
        root,
        grant,
        &[
            "eval",
            &format!(
                r#"
        local ok, value = pcall(fs.read, {path:?})
        if not ok then
            assert(value.operation == "fs.read" and value.path == {path:?})
            error(value.code)
        end
        print(value)
    "#
            ),
        ],
    );
    for output in [&call, &cli, &lua] {
        assert_eq!(
            output.status.code(),
            Some(i32::from(expected.is_err())),
            "{path} {output:?}"
        );
    }
    match expected {
        Ok(text) => {
            assert_eq!(body, json!({"success":true,"result":text}));
            assert_eq!(cli.stdout, text.as_bytes());
            // Windows C stdout can translate Lua print's LF to CRLF.
            let expected_lua = format!("{text}\n");
            let actual = String::from_utf8(lua.stdout).unwrap();
            assert!(
                actual == expected_lua
                    || (cfg!(windows) && actual == expected_lua.replace('\n', "\r\n"))
            );
        }
        Err(code) => {
            let err = &body["error"];
            assert_eq!(body["success"], false);
            assert_eq!(err["operation"], "fs.read");
            assert_eq!(err["path"], path);
            assert_eq!(err["code"], code);
            assert_eq!(err["retryable"], false);
            for output in [&lua, &cli] {
                assert!(output.stdout.is_empty());
                assert!(
                    String::from_utf8_lossy(&output.stderr).contains(code),
                    "{output:?}"
                );
            }
            if code == "PERMISSION_DENIED" {
                assert_eq!(err["message"], "Access denied");
            }
        }
    }
}

#[test]
fn utf8_boundaries_and_errors() {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path();
    fs::create_dir(p.join("data")).unwrap();
    for (name, content) in [("data/δ file.txt", " 🦀\r\n"), ("data/empty", "")] {
        fs::write(p.join(name), content).unwrap();
        compare(p, true, name, Ok(content));
        compare(p, false, name, Err("PERMISSION_DENIED"));
    }
    fs::write(p.join("data/bad"), [255]).unwrap();
    compare(p, true, "data/bad", Err("INVALID_UTF8"));
    compare(p, true, "data/absent", Err("FS_NOT_FOUND"));
    fs::File::create(p.join("data/large"))
        .unwrap()
        .set_len(8 * 1024 * 1024 + 1)
        .unwrap();
    compare(p, true, "data/large", Err("LIMIT_EXCEEDED"));
}

#[test]
fn grants_do_not_leak_existence_or_follow_links() {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path();
    fs::create_dir(p.join("data")).unwrap();
    fs::create_dir(p.join("database")).unwrap();
    fs::write(p.join("database/private"), "secret").unwrap();
    for name in [
        "database/private",
        "database/missing",
        "data/../database/private",
    ] {
        compare(p, true, name, Err("PERMISSION_DENIED"));
    }
    #[cfg(unix)]
    {
        std::os::unix::fs::symlink("../database/private", p.join("data/link")).unwrap();
        compare(p, true, "data/link", Err("PERMISSION_DENIED"));
        std::os::unix::fs::symlink("../database", p.join("data/escape")).unwrap();
    }
    // A junction is available to non-administrators on Windows CI.
    #[cfg(windows)]
    assert!(
        Command::new("cmd")
            .current_dir(p)
            .args(["/c", "mklink", "/J", "data\\escape", "database"])
            .status()
            .unwrap()
            .success()
    );
    compare(p, true, "data/escape/private", Err("PERMISSION_DENIED"));
}
