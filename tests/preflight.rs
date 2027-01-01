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
