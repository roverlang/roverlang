//! Check the public executable against an independent oracle. Exercise the
//! script, direct command and JSON adapter with separate filesystem fixtures.
use serde_json::{Value, json};
use std::{
    fs,
    path::Path,
    process::{Command, Output},
};

const BIN: &str = env!("CARGO_BIN_EXE_roverlang");

fn invoke(dir: &Path, grants: bool, args: &[&str]) -> Output {
    let mut cmd = Command::new(BIN);
    cmd.current_dir(dir).env("ROVER_TEST", "ok");
    if grants {
        cmd.args([
            "--allow-read=.",
            "--allow-write=.",
            "--allow-delete=.",
            "--allow-env=ROVER_TEST",
        ])
        .arg(format!("--allow-exec={BIN}"));
    }
    cmd.args(args).output().unwrap()
}

fn parse(output: &Output) -> Value {
    assert!(output.stderr.is_empty(), "{output:?}");
    serde_json::from_slice(&output.stdout).unwrap_or_else(|_| panic!("{output:?}"))
}

/// Discover argument order from the schema like an agent would, then verify
/// both returned values and effects against hand-written expectations.
#[test]
fn all_operations_agree() {
    let tmp = tempfile::tempdir().unwrap();
    let dir = tmp.path();
    // macOS may resolve /var as /private/var and Windows canonicalize
    // returns a verbatim prefix. Ask the child for its native spelling.
    let cwd = String::from_utf8(invoke(dir, true, &["system", "cwd"]).stdout).unwrap();
    assert_eq!(
        fs::canonicalize(&cwd).unwrap(),
        fs::canonicalize(dir).unwrap()
    );
    let api = parse(&invoke(dir, false, &["api", "--json"]));
    let schemas = api.as_array().unwrap();
    assert_eq!(schemas.len(), 53);
    let version = String::from_utf8(invoke(dir, false, &["--version"]).stdout).unwrap();
    let cases = [
        (
            "csv.encode",
            json!({"rows":[["雪","a,b"]]}),
            json!("雪,\"a,b\"\n"),
        ),
        (
            "csv.decode",
            json!({"text":"雪,\"a,b\"\r\n"}),
            json!([["雪", "a,b"]]),
        ),
        (
            "yaml.encode",
            json!({"value":{"on":"true"}}),
            json!("{\"on\":\"true\"}"),
        ),
        (
            "yaml.decode",
            json!({"text":"name: Rover\nactive: true"}),
            json!({"name":"Rover","active":true}),
        ),
        (
            "toml.encode",
            json!({"value":{"a":true}}),
            json!("a = true\n"),
        ),
        (
            "toml.decode",
            json!({"text":"[a]\nx = 2"}),
            json!({"a":{"x":2}}),
        ),
        (
            "regex.is_match",
            json!({"pattern":"^a","text":"abc"}),
            json!(true),
        ),
        (
            "regex.find_all",
            json!({"pattern":"[0-9]+","text":"v1.23"}),
            json!(["1", "23"]),
        ),
        (
            "regex.replace",
            json!({"pattern":"[0-9]+","text":"v1.23","replacement":"$1"}),
            json!("v$1.$1"),
        ),
        (
            "encoding.encode",
            json!({"text":"abc","format":"base64"}),
            json!("YWJj"),
        ),
        (
            "encoding.decode",
            json!({"text":"4142","format":"hex"}),
            json!("AB"),
        ),
        (
            "time.parse",
            json!({"text":"1970-01-01T01:00:00+01:00"}),
            json!(0),
        ),
        (
            "time.format",
            json!({"milliseconds":-1}),
            json!("1969-12-31T23:59:59.999Z"),
        ),
        ("time.now", json!({}), Value::Null),
        (
            "fs.walk",
            json!({"path":"."}),
            json!([".hidden", "input.json", "src"]),
        ),
        (
            "fs.glob",
            json!({"pattern":"**/*.json"}),
            json!(["input.json"]),
        ),
        ("fs.temp_file", json!({"path":"."}), Value::Null),
        ("fs.temp_dir", json!({"path":"."}), Value::Null),
        (
            "fs.move",
            json!({"source":"src","destination":"out"}),
            json!(true),
        ),
        ("fs.remove", json!({"path":"src"}), json!(true)),
        ("fs.read", json!({"path":"src"}), json!("abc")),
        ("fs.write", json!({"path":"out","text":"xyz"}), json!(3)),
        (
            "fs.copy",
            json!({"source":"src","destination":"out"}),
            json!(3),
        ),
        ("fs.exists", json!({"path":"src"}), json!(true)),
        (
            "fs.list",
            json!({"path":"."}),
            json!([".hidden", "input.json", "src"]),
        ),
        (
            "fs.stat",
            json!({"path":"src"}),
            json!({"kind":"file","size":3}),
        ),
        ("fs.mkdirs", json!({"path":"out/sub"}), json!(true)),
        (
            "path.join",
            json!({"parts":["a","b"]}),
            json!(Path::new("a").join("b")),
        ),
        (
            "path.resolve",
            json!({"path":"temp/../a"}),
            json!(Path::new(&cwd).join("a")),
        ),
        (
            "path.basename",
            json!({"path":"a/item.txt"}),
            json!("item.txt"),
        ),
        ("path.extension", json!({"path":"a/item.txt"}), json!("txt")),
        (
            "json.encode",
            json!({"value":{"b":[],"a":null}}),
            json!(r#"{"a":null,"b":[]}"#),
        ),
        (
            "json.decode",
            json!({"text":"[{},null,[]]"}),
            json!([{}, null, []]),
        ),
        ("json.read", json!({"path":"input.json"}), json!([true])),
        ("json.write", json!({"path":"out","value":[true]}), json!(6)),
        ("system.os", json!({}), json!(std::env::consts::OS)),
        (
            "system.arch",
            json!({}),
            json!(if cfg!(target_arch = "aarch64") {
                "arm64"
            } else {
                std::env::consts::ARCH
            }),
        ),
        ("system.cwd", json!({}), json!(cwd)),
        ("env.get", json!({"name":"ROVER_TEST"}), json!("ok")),
        (
            "process.run",
            json!({"program":BIN,"options":{"args":["--version"]}}),
            json!({"stdout":version,"stderr":"","exit_code":0,"signal":null,"timed_out":false}),
        ),
    ];
    for (name, input, expected) in cases {
        let schema = schemas.iter().find(|s| s["name"] == name).unwrap();
        assert!(schema["example"].is_object() && schema["output_schema"].is_object());
        let keys = schema["parameters"].as_array().unwrap();
        let mut cli = name.split('.').map(str::to_owned).collect::<Vec<_>>();
        let mut params = vec![];
        for key in keys.iter().map(|k| k.as_str().unwrap()) {
            let Some(v) = input.get(key) else { continue };
            cli.push(
                v.as_str()
                    .map(str::to_owned)
                    .unwrap_or_else(|| v.to_string()),
            );
            params.push(v);
        }
        let cli = cli.iter().map(String::as_str).collect::<Vec<_>>();
        let lua = format!(
            "local args=json.decode([==[{}]==]) print(json.encode({name}(table.unpack(args))))",
            json!(params)
        );
        let arg = input.to_string();
        let call = ["call", name, "--json", &arg];
        let protected = !schema["permissions"].as_array().unwrap().is_empty();
        for (i, args) in [call.as_slice(), &cli, &["eval", &lua]].iter().enumerate() {
            let root = tempfile::tempdir().unwrap();
            let p = if matches!(name, "system.cwd" | "path.resolve") {
                dir
            } else {
                root.path()
            };
            fs::write(p.join("src"), "abc").unwrap();
            fs::write(p.join(".hidden"), "").unwrap();
            fs::write(p.join("input.json"), "[true]").unwrap();
            if protected {
                let denied = invoke(p, false, args);
                assert_eq!(denied.status.code(), Some(1), "{name} {denied:?}");
                if i == 0 {
                    assert_eq!(parse(&denied)["error"]["code"], "PERMISSION_DENIED");
                } else {
                    assert!(
                        String::from_utf8_lossy(&denied.stderr).contains("PERMISSION_DENIED"),
                        "{denied:?}"
                    );
                }
                assert!(!p.join("out").exists());
                assert!(p.join("src").exists());
            }
            let out = invoke(p, true, args);
            assert!(out.status.success(), "{name} {out:?}");
            let actual = match i {
                0 => parse(&out)["result"].clone(),
                1 if expected.is_string() || name.starts_with("fs.temp_") => {
                    json!(String::from_utf8(out.stdout).unwrap())
                }
                _ => parse(&out),
            };
            if name == "time.now" {
                // Three separate launches cannot be expected to read the same tick.
                let now = std::time::SystemTime::now()
                    .duration_since(std::time::UNIX_EPOCH)
                    .unwrap()
                    .as_millis() as i64;
                assert!(actual.as_i64().unwrap().abs_diff(now) < 60_000);
            } else if name.starts_with("fs.temp_") {
                let created = p.join(actual.as_str().unwrap());
                assert_eq!(created.parent(), Some(p));
                assert!(if name == "fs.temp_file" {
                    created.is_file()
                } else {
                    created.is_dir()
                });
            } else {
                assert_eq!(actual, expected, "{name} adapter {i}");
            }
            match name {
                "fs.move" => {
                    assert!(!p.join("src").exists());
                    assert_eq!(fs::read(p.join("out")).unwrap(), b"abc");
                }
                "fs.remove" => assert!(!p.join("src").exists()),
                "fs.write" => assert_eq!(fs::read(p.join("out")).unwrap(), b"xyz"),
                "fs.copy" => assert_eq!(fs::read(p.join("out")).unwrap(), b"abc"),
                "json.write" => assert_eq!(fs::read(p.join("out")).unwrap(), b"[true]"),
                "fs.mkdirs" => assert!(p.join("out/sub").is_dir()),
                _ => (),
            }
        }
        // Try too many positional arguments, including on zero-argument
        // functions, and an unknown JSON field. None may reach a handler.
        let mut extra = name.split('.').collect::<Vec<_>>();
        extra.extend(std::iter::repeat_n("null", keys.len() + 1));
        assert_eq!(invoke(dir, true, &extra).status.code(), Some(2), "{name}");
        let extra_lua = format!("{}({})", name, vec!["json.null"; keys.len() + 1].join(","));
        let err = invoke(dir, true, &["eval", &extra_lua]);
        assert_eq!(err.status.code(), Some(1), "{name}");
        assert!(String::from_utf8_lossy(&err.stderr).contains("INVALID_ARGUMENT"));
        let invalid = invoke(dir, true, &["call", name, "--json", r#"{"unknown":true}"#]);
        assert_eq!(invalid.status.code(), Some(1));
        assert_eq!(
            parse(&invalid)["error"]["code"],
            "INVALID_ARGUMENT",
            "{name}"
        );
    }
}

#[test]
fn failed_copies_leave_existing_files_intact() {
    let root = tempfile::tempdir().unwrap();
    let dir = root.path();
    fs::write(dir.join("dst"), "old").unwrap();
    fs::write(dir.join("src"), "new").unwrap();
    fs::hard_link(dir.join("dst"), dir.join("alias")).unwrap();
    for args in [
        ["fs", "copy", "missing", "dst", "true"],
        ["fs", "copy", "src", "dst", "false"],
        ["fs", "copy", "dst", "dst", "true"],
        ["fs", "copy", "alias", "dst", "true"],
    ] {
        assert!(!invoke(dir, true, &args).status.success());
        assert_eq!(fs::read(dir.join("dst")).unwrap(), b"old");
    }
    let out = invoke(dir, true, &["fs", "copy", "src", "dst", "true"]);
    assert!(out.status.success(), "{out:?}");
    assert_eq!(fs::read(dir.join("dst")).unwrap(), b"new");
    assert_eq!(fs::read(dir.join("alias")).unwrap(), b"old");
}

#[test]
fn invalid_values_fail_before_side_effects() {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path();
    for source in [
        "json.write('out',{[3]=3})",
        "json.write('out',{1,x=2})",
        "local t={} t.x=t json.write('out',t)",
        "json.write('out',0/0)",
        "json.write('out',1/0)",
        "fs.write('out',123)",
        "fs.write('out','hi',1)",
        "path.join({'a','/b'})",
        "json.decode('9223372036854775808')",
    ] {
        let out = invoke(p, true, &["eval", source]);
        assert_eq!(out.status.code(), Some(1), "{source} {out:?}");
        assert!(!p.join("out").exists());
    }
}

#[test]
fn deterministic_child_output_and_fuel_exhaustion() {
    let tmp = tempfile::tempdir().unwrap();
    let child = |source: &str, timeout: u32| {
        let payload =
            json!({"program":BIN,"options":{"timeout":timeout,"args":["eval",source]}}).to_string();
        parse(&invoke(
            tmp.path(),
            true,
            &["call", "process.run", "--json", &payload],
        ))
    };
    let failed = child("print(string.rep('x',100000)) error('child error')", 20);
    assert_eq!(failed["result"]["exit_code"], 1);
    assert_eq!(
        failed["result"]["stdout"]
            .as_str()
            .unwrap()
            .trim_end()
            .len(),
        100000
    );
    assert!(
        failed["result"]["stderr"]
            .as_str()
            .unwrap()
            .contains("child error")
    );
    // The child now exhausts Lua fuel before the parent timer fires.
    // tests/process.rs exercises the independent OS process tree timeout.
    let stopped = child("while true do end", 20);
    assert_eq!(stopped["result"]["timed_out"], false);
    assert_eq!(stopped["result"]["exit_code"], 1);
    assert!(
        stopped["result"]["stderr"]
            .as_str()
            .unwrap()
            .contains("LIMIT_EXCEEDED")
    );
    assert_eq!(
        child("print(string.rep('x',1100000))", 20)["error"]["code"],
        "LIMIT_EXCEEDED"
    );
}

#[test]
fn grants_are_independent_and_do_not_come_from_json() {
    let root = tempfile::tempdir().unwrap();
    let dir = root.path();
    fs::write(dir.join("src"), b"abc").unwrap();
    // A copy must have both grants. Payload fields cannot add authority.
    for flag in ["--allow-read=.", "--allow-write=."] {
        let out = invoke(dir, false, &[flag, "fs", "copy", "src", "dst"]);
        assert_eq!(out.status.code(), Some(1));
        assert!(String::from_utf8_lossy(&out.stderr).contains("PERMISSION_DENIED"));
        assert!(!dir.join("dst").exists());
    }
    let out = invoke(
        dir,
        false,
        &[
            "call",
            "fs.read",
            "--json",
            r#"{"path":"src","allow_read":"."}"#,
        ],
    );
    assert_eq!(parse(&out)["error"]["code"], "INVALID_ARGUMENT");
    let out = invoke(
        dir,
        false,
        &["--allow-env=OTHER", "env", "get", "ROVER_TEST"],
    );
    assert_eq!(out.status.code(), Some(1));
    let out = invoke(
        dir,
        false,
        &[
            "--allow-read=.",
            "call",
            "fs.exists",
            "--json",
            r#"{"path":"missing"}"#,
        ],
    );
    assert_eq!(parse(&out), json!({"success":true,"result":false}));
}

#[test]
fn discovery_and_errors_use_public_fields_only() {
    let ops = roverlang::registry();
    let mut previews: Vec<_> = ops.iter().filter(|o| o.dry_run).map(|o| o.name).collect();
    previews.sort();
    assert_eq!(previews, ["fs.copy", "fs.move", "fs.write", "json.write"]);
    let op = ops.iter().find(|o| o.name == "process.run").unwrap();
    let ctx = roverlang::Context::new().unwrap();
    for timeout in [json!(0), json!(3601), json!("private")] {
        let err = op
            .invoke(
                &ctx,
                json!({"program":"unused","options":{"timeout":timeout}}),
            )
            .unwrap_err();
        assert_eq!(err.field.as_deref(), Some("options.timeout"));
        assert!(!err.message.contains("private"));
    }
}
