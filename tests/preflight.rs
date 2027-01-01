//! Preflight must remain independent of grants and must never run user code.
use serde_json::Value;
use std::process::Command;

fn invoke(action: &str, source: &str) -> Value {
    let dir = tempfile::tempdir().unwrap();
    std::fs::write(dir.path().join("test.lua"), source).unwrap();
    let output = Command::new(env!("CARGO_BIN_EXE_roverlang"))
        .current_dir(dir.path())
        .args(["--allow-write=.", action, "test.lua", "--json"])
        .output()
        .unwrap();
    assert!(!dir.path().join("unexpected").exists());
    assert!(output.stderr.is_empty());
    let response: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(response["success"], output.status.success());
    response
}

#[test]
fn diagnostic_locations_and_hints() {
    for (source, code) in [
        ("require('fs')", "UNKNOWN_GLOBAL"),
        ("print(missing)", "UNKNOWN_GLOBAL"),
        ("rover.sqlite.query({})", "UNKNOWN_OPERATION"),
        ("fs.raed('x')", "UNKNOWN_OPERATION"),
        ("math.nope()", "UNKNOWN_OPERATION"),
        ("sqlite.query({})", "ARGUMENT_COUNT"),
        ("fs.read('x','y')", "ARGUMENT_COUNT"),
        ("rover.result()", "ARGUMENT_COUNT"),
        ("local = 0", "LUA_SYNTAX"),
    ] {
        let reply = invoke(
            "check",
            &format!("fs.write('unexpected','x')\r\n--[[x]]\n{source}"),
        );
        let err = &reply["error"];
        assert_eq!(err["code"], code, "{reply}");
        assert_eq!(err["line"], 3, "{reply}");
        assert!(err["suggestion"].as_str().is_some_and(|s| !s.is_empty()));
    }
    assert_eq!(invoke("run", "\nerror('bad')")["error"]["line"], 2);
}

#[test]
fn ignores_literals_bindings_and_dynamic_results() {
    let reply = invoke(
        "check",
        r#"
        --[==[require('bad')]==]
        local function custom(fn) fn() end
        local fs={read=function() end}
        fs.read()
        custom(function() error("fake('x')") end)
        local text=[=[rover.sqlite.query({})]=]
        sqlite.query('db','select ?', {text})
        sqlite.query(table.unpack({}))
        fs.write('unexpected','x')
    "#,
    );
    assert_eq!(reply["result"]["valid"], true, "{reply}");
}

#[test]
fn shadowed_path_has_a_static_runtime_hint() {
    // Preflight respects local bindings. Only the VM knows that this call
    // resolved to nil, and valid user tables with a join method still work.
    let response = invoke(
        "run",
        r#"for _, path in ipairs({"private-marker"}) do
        path.join({path})
    end"#,
    );
    let error = &response["error"];
    assert_eq!(error["code"], "LUA_RUNTIME");
    assert_eq!(error["line"], 2);
    let hint = error["suggestion"].as_str().unwrap();
    assert!(hint.contains("relative_path") && !hint.contains("private-marker"));
    let ok = invoke(
        "run",
        "local path = {join=function() return 7 end}; rover.result(path.join())",
    );
    assert_eq!(ok["result"], 7);
}

#[test]
fn advisory_findings_preserve_valid_scripts_and_hide_literals() {
    let source = "local a, path = 1, 2\r\nfor _, fs in ipairs({}) do end\nlocal function f(json) end\nregex.is_match(\n[[private%d]], '12')";
    let reply = invoke("check", source);
    assert_eq!(reply["result"]["valid"], true);
    let warnings = reply["result"]["warnings"].as_array().unwrap();
    assert_eq!(warnings.len(), 4);
    for (index, item) in warnings[..3].iter().enumerate() {
        assert_eq!(item["line"], index + 1);
        assert_eq!(item["code"], "MODULE_SHADOW");
    }
    assert_eq!(warnings[3]["line"], 5);
    assert_eq!(warnings[3]["code"], "LUA_PATTERN_IN_REGEX");
    assert!(!reply.to_string().contains("private"));
    let run = invoke("run", "local path = 1; rover.result(path)");
    assert_eq!(run["result"], 1);
}

#[test]
fn advisory_checks_are_bounded_and_do_not_mask_errors() {
    let clean =
        "-- local path\nlocal s = 'x%d'; regex.is_match('^[0-9]+$',s); regex.is_match(s,'x')";
    assert_eq!(
        invoke("check", clean)["result"],
        serde_json::json!({"valid":true})
    );
    let many = "do local json end\n".repeat(32);
    let reply = invoke("check", &many);
    assert_eq!(reply["result"]["warnings"].as_array().unwrap().len(), 16);
    let fatal = invoke("check", &(many + "fs.raed('x')"));
    assert_eq!(fatal["error"]["code"], "UNKNOWN_OPERATION");
    assert!(fatal.get("result").is_none());
}

#[test]
fn audit_withholds_advisories_and_plain_check_stays_quiet() {
    let dir = tempfile::tempdir().unwrap();
    std::fs::write(dir.path().join("test.lua"), "local path = 1").unwrap();
    let check = |args: &[&str]| {
        Command::new(env!("CARGO_BIN_EXE_roverlang"))
            .current_dir(dir.path())
            .args(args)
            .output()
            .unwrap()
    };
    let plain = check(&["check", "test.lua"]);
    assert!(plain.status.success() && plain.stdout.is_empty() && plain.stderr.is_empty());
    let audit = check(&["--audit", "check", "test.lua", "--json"]);
    assert!(audit.status.success());
    assert_eq!(
        serde_json::from_slice::<Value>(&audit.stdout).unwrap()["result"],
        serde_json::json!({"valid":true})
    );
    assert!(!String::from_utf8_lossy(&audit.stderr).contains("MODULE_SHADOW"));
}

#[test]
fn compact_discovery_tracks_the_filtered_registry() {
    let api = |args: &[&str]| {
        Command::new(env!("CARGO_BIN_EXE_roverlang"))
            .args(args)
            .output()
            .unwrap()
    };
    let full = String::from_utf8(api(&["api"]).stdout).unwrap();
    let compact = String::from_utf8(api(&["api", "--compact"]).stdout).unwrap();
    let signatures: Vec<_> = full
        .lines()
        .filter_map(|line| {
            if line.starts_with(' ') {
                None
            } else {
                Some(line.split_once("  ").unwrap().0)
            }
        })
        .collect();
    assert_eq!(signatures, compact.lines().collect::<Vec<_>>());
    assert_eq!(signatures.len(), 53);
    assert_eq!(
        api(&["--allow-op=fs.glob", "api", "fs", "--compact"]).stdout,
        b"fs.glob(pattern, root?)\n"
    );
    for args in [
        ["api", "missing", "--compact"],
        ["api", "--json", "--compact"],
        ["api", "--compact", "--json"],
    ] {
        assert!(!api(&args).status.success());
    }
}
