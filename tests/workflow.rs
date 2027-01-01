//! Exercise the real transport. A staged result is never a commit signal.
use serde_json::{Value, json};
use std::{
    io::Write,
    process::{Command, Stdio},
};

#[test]
fn literal_arguments_and_structured_input() {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path().join("job.lua");
    std::fs::write(
        &p,
        r#"
 assert(arg[1]=='--allow-write=.' and arg[2]=='two words')
 assert(not pcall(fs.write,'bad','text'))
 if rover then
    print('progress')
    local x=rover.input()
    rover.result(x)
    x.n=0
 else print(arg[2]) end
 "#,
    )
    .unwrap();
    for mode in [0, 1, 2] {
        let mut cmd = Command::new(env!("CARGO_BIN_EXE_roverlang"));
        cmd.current_dir(tmp.path());
        if mode == 2 {
            cmd.arg("--audit");
        }
        cmd.args(["run", "job.lua"]);
        if mode > 0 {
            cmd.args(["--input-json", "-"]);
        }
        let mut child = cmd
            .args(["--", "--allow-write=.", "two words"])
            .stdin(Stdio::piped())
            .stderr(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()
            .unwrap();
        if mode > 0 {
            child
                .stdin
                .take()
                .unwrap()
                .write_all(br#"{"n":1,"values":[null,[]]}"#)
                .unwrap();
        }
        let out = child.wait_with_output().unwrap();
        assert!(out.status.success(), "{out:?}");
        assert!(!tmp.path().join("bad").exists());
        if mode == 0 {
            assert_eq!(out.stdout, b"two words\n");
            continue;
        }
        assert_eq!(
            serde_json::from_slice::<Value>(&out.stdout).unwrap(),
            json!({"success":true,"result":{"n":1,"values":[null,[]]}})
        );
        assert_eq!(
            String::from_utf8_lossy(&out.stderr).contains("progress"),
            mode == 1
        );
    }
}

#[test]
fn results_are_published_only_after_success() {
    let tmp = tempfile::tempdir().unwrap();
    for source in [
        "",
        "rover.result(1);error('late')",
        "rover.result(1);rover.result(2)",
        "rover.result(0/0)",
    ] {
        std::fs::write(tmp.path().join("job.lua"), source).unwrap();
        let out = Command::new(env!("CARGO_BIN_EXE_roverlang"))
            .current_dir(tmp.path())
            .args(["run", "job.lua", "--json"])
            .output()
            .unwrap();
        assert_eq!(out.status.code(), Some(1));
        let response: Value = serde_json::from_slice(&out.stdout).unwrap();
        assert_eq!(response["success"], false);
        assert!(response.get("result").is_none());
    }
}

#[test]
fn shared_json_budget_counts_values_not_keys_or_quoted_tokens() {
    // One array and 33,333 groups of six values, including an object and its child.
    let group = r#"true,false,null,"[1,2]",{"key":-1.5e2},"#;
    let prefix = format!("[{}", group.repeat(33333));
    assert!(roverlang::parse_json(&format!("{prefix}0]")).is_ok());
    let failure = roverlang::parse_json(&format!("{prefix}0,1]")).unwrap_err();
    assert_eq!(failure.code, "LIMIT_EXCEEDED");
    assert_eq!(
        roverlang::parse_json(r#"{"x":true,"\u0078":false}"#)
            .unwrap_err()
            .code,
        "INVALID_JSON"
    );
}

#[test]
fn empty_list_results_keep_their_json_shape() {
    // Successful execution alone cannot distinguish an empty object from
    // an empty report. Preserve the list tag even when sorting zero items.
    let tmp = tempfile::tempdir().unwrap();
    std::fs::write(
        tmp.path().join("report.lua"),
        r#"
        local candidates = json.array()
        for _, name in ipairs(rover.input()) do
            table.insert(candidates, name)
        end
        table.sort(candidates)
        rover.result({candidates=candidates, metadata={}})
        "#,
    )
    .unwrap();
    for (input, expected) in [("[]", json!([])), (r#"["b","a"]"#, json!(["a", "b"]))] {
        let out = Command::new(env!("CARGO_BIN_EXE_roverlang"))
            .current_dir(tmp.path())
            .args(["run", "report.lua", "--input-json", input])
            .output()
            .unwrap();
        assert!(out.status.success());
        assert_eq!(
            serde_json::from_slice::<Value>(&out.stdout).unwrap(),
            json!({"success":true,"result":{"candidates":expected,"metadata":{}}})
        );
    }
}
