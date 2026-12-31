//! All mutations are confined to per-test directories, including link targets.
use serde_json::{Value, json};
use std::{fs, path::Path, process::Command};

fn call(root: &Path, grants: &[&str], name: &str, input: Value) -> Value {
    let out = Command::new(env!("CARGO_BIN_EXE_roverlang"))
        .current_dir(root)
        .args(grants)
        .args(["call", name, "--json", &input.to_string()])
        .output()
        .unwrap();
    assert!(out.stderr.is_empty(), "{out:?}");
    let body: Value = serde_json::from_slice(&out.stdout).unwrap();
    assert_eq!(out.status.success(), body["success"], "{body}");
    body
}

fn link(parent: &Path, name: &str, target: &Path) {
    #[cfg(unix)]
    std::os::unix::fs::symlink(target, parent.join(name)).unwrap();
    #[cfg(windows)]
    assert!(
        Command::new("cmd")
            .current_dir(parent)
            .args(["/c", "mklink", "/J", name])
            .arg(target)
            .status()
            .unwrap()
            .success()
    );
}
const READ: &[&str] = &["--allow-read=data"];

#[test]
fn traversal_is_sorted_bounded_by_grants_and_skips_cycles() {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path();
    let data = p.join("data");
    fs::create_dir_all(data.join("a/deep")).unwrap();
    for file in ["a.txt", "a/deep/δ.txt", ".hidden", "a/z", "Ω"] {
        fs::write(data.join(file), "x").unwrap();
    }
    fs::create_dir(p.join("other")).unwrap();
    fs::write(p.join("other/private"), "secret").unwrap();
    link(&data.join("a"), "cycle", &data);
    link(&data, "escape", &p.join("other"));
    assert_eq!(
        call(p, READ, "fs.walk", json!({"path":"data"}))["result"],
        json!([
            ".hidden",
            "a",
            "a.txt",
            "a/deep",
            "a/deep/δ.txt",
            "a/z",
            "Ω"
        ])
    );
    for path in ["other", "data/escape", "data/../other", "data/a/cycle"] {
        assert_eq!(
            call(p, READ, "fs.walk", json!({"path":path}))["error"]["code"],
            "PERMISSION_DENIED"
        );
    }
}

const ALL: &[&str] = &[
    "--allow-read=data",
    "--allow-write=data",
    "--allow-delete=data",
];

#[test]
fn glob_is_relative_and_segment_aware() {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path();
    fs::create_dir_all(p.join("data/d")).unwrap();
    for file in ["f.rs", ".h.rs", "d/δ.rs", "d/test.RS"] {
        fs::write(p.join("data").join(file), "").unwrap();
    }
    let glob = |pattern: &str| call(p, READ, "fs.glob", json!({"pattern":pattern,"root":"data"}));
    assert_eq!(glob("*.rs")["result"], json!([".h.rs", "f.rs"]));
    assert_eq!(
        glob("**/*.rs")["result"],
        json!([".h.rs", "d/δ.rs", "f.rs"])
    );
    assert_eq!(glob("d/?.rs")["result"], json!(["d/δ.rs"]));
    assert_eq!(glob("*.txt")["result"], json!([]));
    for pat in ["/absolute", "../other", "["] {
        assert_eq!(glob(pat)["error"]["code"], "INVALID_ARGUMENT");
    }
}

#[test]
fn move_never_clobbers_or_reports_a_missing_source_as_success() {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path();
    fs::create_dir_all(p.join("data/sub")).unwrap();
    fs::write(p.join("data/sub/x"), "old").unwrap();
    fs::write(p.join("data/y"), "new").unwrap();
    let mv = |from: &str, to: &str, grants: &[&str]| {
        call(
            p,
            grants,
            "fs.move",
            json!({"source":from,"destination":to}),
        )
    };
    for grants in [
        &ALL[1..],
        &ALL[..2],
        &["--allow-read=data", "--allow-delete=data"],
    ] {
        assert_eq!(
            mv("data/y", "data/z", grants)["error"]["code"],
            "PERMISSION_DENIED"
        );
    }
    assert_eq!(
        mv("data/y", "other", ALL)["error"]["code"],
        "PERMISSION_DENIED"
    );
    assert_eq!(
        mv("data/missing", "data/z", ALL)["error"]["code"],
        "FS_NOT_FOUND"
    );
    assert!(!p.join("data/z").exists());
    assert_eq!(
        mv("data/y", "data/sub/x", ALL)["error"]["code"],
        "FS_EXISTS"
    );
    assert_eq!(fs::read(p.join("data/y")).unwrap(), b"new");
    assert_eq!(mv("data/sub", "data/δ folder", ALL)["result"], true);
    assert_eq!(fs::read(p.join("data/δ folder/x")).unwrap(), b"old");
}

#[test]
fn removal_is_explicit_and_preflights_links_before_deleting() {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path();
    let data = p.join("data");
    fs::create_dir_all(data.join("inner/sub")).unwrap();
    fs::write(data.join("inner/sub/keep"), "contents").unwrap();
    let remove = |path: &str| call(p, ALL, "fs.remove", json!({"path":path,"recursive":true}));
    assert_eq!(remove("data")["error"]["code"], "PERMISSION_DENIED");
    assert_eq!(remove("data/missing")["error"]["code"], "FS_NOT_FOUND");
    assert_eq!(
        call(p, ALL, "fs.remove", json!({"path":"data/inner"}))["success"],
        false
    );
    assert_eq!(
        call(
            p,
            &["--allow-write=data"],
            "fs.remove",
            json!({"path":"data/inner/sub/keep"})
        )["error"]["code"],
        "PERMISSION_DENIED"
    );
    fs::create_dir(p.join("outside")).unwrap();
    fs::write(p.join("outside/private"), "private").unwrap();
    link(&data.join("inner"), "escape", &p.join("outside"));
    for name in [
        "data/inner",
        "data/inner/escape",
        "data/inner/escape/private",
    ] {
        assert_eq!(remove(name)["error"]["code"], "PERMISSION_DENIED");
    }
    assert!(data.join("inner/sub/keep").exists());
    assert!(p.join("outside/private").exists());
    assert_eq!(remove("data/inner/sub")["result"], true);
    assert!(!data.join("inner/sub").exists());
}

#[test]
fn temps_are_distinct_and_bound_to_the_selected_directory() {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path();
    fs::create_dir(p.join("data")).unwrap();
    for op in ["fs.temp_file", "fs.temp_dir"] {
        let create = |path: &str| call(p, ALL, op, json!({"path":path}));
        assert_eq!(create(".")["error"]["code"], "PERMISSION_DENIED");
        assert_eq!(create("data/missing")["error"]["code"], "FS_NOT_FOUND");
        let a = create("data");
        let b = create("data");
        assert_ne!(a["result"], b["result"]);
        for name in [a, b] {
            let path = p.join(name["result"].as_str().unwrap());
            assert_eq!(path.parent(), Some(p.join("data").as_path()));
            assert!(path.exists());
        }
    }
}

#[test]
fn overdeep_tree_refuses_read_and_removal_without_partial_results() {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path();
    let root = p.join("data/tree");
    let deep = root.join("d/".repeat(65));
    fs::create_dir_all(&deep).unwrap();
    fs::write(root.join("first"), "keep").unwrap();
    for (name, input) in [
        ("fs.walk", json!({"path":"data/tree"})),
        ("fs.remove", json!({"path":"data/tree","recursive":true})),
    ] {
        let reply = call(p, ALL, name, input);
        assert_eq!(reply["error"]["code"], "LIMIT_EXCEEDED");
        assert!(reply.get("result").is_none());
    }
    assert!(root.join("first").is_file() && deep.is_dir());
}
