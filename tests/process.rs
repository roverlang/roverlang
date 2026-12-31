//! Exercise the real CLI with a portable executable outside the operation registry.
use serde_json::{Value, json};
use std::{
    fs::File,
    io::{BufRead, BufReader},
    process::{Command, Stdio},
    time::{Duration, Instant},
};

#[test]
fn process_contract() {
    let dir = tempfile::tempdir().unwrap();
    let exe = dir
        .path()
        .join(format!("fixture child{}", std::env::consts::EXE_SUFFIX));
    assert!(
        Command::new("rustc")
            .args(["--edition", "2024", "tests/fixtures/process_child.rs", "-o"])
            .arg(&exe)
            .status()
            .unwrap()
            .success()
    );
    let command = |options: Value| {
        let mut cmd = Command::new(env!("CARGO_BIN_EXE_roverlang"));
        cmd.current_dir(dir.path())
            .env("ROVER_PARENT", "private")
            .arg(format!("--allow-exec={}", exe.display()))
            .args([
                "call",
                "process.run",
                "--json",
                &json!({"program":exe,"options":options}).to_string(),
            ]);
        cmd
    };
    let run = |options: Value| -> Value {
        let output = command(options).output().unwrap();
        assert!(output.stderr.is_empty(), "{output:?}");
        serde_json::from_slice(&output.stdout).unwrap()
    };
    std::fs::write(dir.path().join("child-only.txt"), "ambient").unwrap();
    let ambient = run(json!({"args":["ambient"]}));
    assert_eq!(ambient["result"]["stdout"], "ambient\n");
    let args = [
        "echo",
        "",
        "two words",
        "雪",
        "$(echo hi)",
        "*",
        "%PATH%",
        "a\"b",
        "a b\\",
        "&|;",
    ];
    let result = run(json!({"args":args,"env":{"EXPLICIT":"a=b","EMPTY":""}}));
    assert_eq!(result["result"]["exit_code"], 7, "{result}");
    assert_eq!(
        result["result"]["stdout"],
        format!("{}\n", args[1..].join("\n"))
    );
    for options in [
        json!({"args":["a\0b"]}),
        json!({"env":{"X":"\0"}}),
        json!({"env":{"a=b":"x"}}),
        json!({"timeout":0}),
        json!({"timeout":3601}),
    ] {
        assert_eq!(run(options)["error"]["code"], "INVALID_ARGUMENT");
    }

    let full = run(json!({"args":["pressure","1048576"]}));
    assert_eq!(full["result"]["stdout"], "o".repeat(1048576));
    assert_eq!(full["result"]["stderr"], "e".repeat(1048576));
    assert_eq!(
        run(json!({"args":["pressure","1048577"]}))["error"]["code"],
        "LIMIT_EXCEEDED"
    );
    assert_eq!(
        run(json!({"args":["invalid"]}))["error"]["code"],
        "INVALID_UTF8"
    );

    let mut child = command(json!({"args":["live"],"stream":true}))
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .unwrap();
    let mut events = json!({"stdout":"","stderr":""});
    for line in BufReader::new(child.stderr.take().unwrap()).lines() {
        let event: Value = serde_json::from_str(&line.unwrap()).unwrap();
        assert_eq!(event["event"], "process.output");
        let key = event["stream"].as_str().unwrap();
        events[key] =
            json!(events[key].as_str().unwrap().to_owned() + event["text"].as_str().unwrap());
        if events["stdout"] == "ready\n" {
            std::fs::write(dir.path().join("ack"), []).unwrap();
        }
    }
    let output = child.wait_with_output().unwrap();
    let live: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(live["result"]["exit_code"], 0);
    assert_eq!(events, json!({"stdout":"ready\n€","stderr":"done\n"}));
    for key in ["stdout", "stderr"] {
        assert_eq!(events[key], live["result"][key]);
    }

    let start = Instant::now();
    let tree = run(json!({"args":["tree"],"timeout":2}));
    assert_eq!(tree["result"]["timed_out"], true, "{tree}");
    assert!(start.elapsed() < Duration::from_secs(7));
    assert_eq!(tree["result"]["stdout"], "locked\n");
    // EOF alone would not prove the grandchild actually stopped.
    File::options()
        .write(true)
        .open(dir.path().join("leaf.lock"))
        .unwrap()
        .try_lock()
        .unwrap();
}
