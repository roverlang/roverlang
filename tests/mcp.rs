//! Drive the real stdio endpoint as a client. Timeouts catch a server that
//! reads notifications only after the current tool returns.
use serde_json::{Value, json};
use std::{
    fs::{self, File},
    io::{BufRead, BufReader, Write},
    path::Path,
    process::{Child, Command, Stdio},
    sync::mpsc,
    thread,
    time::{Duration, Instant},
};

const BIN: &str = env!("CARGO_BIN_EXE_roverlang");
struct Client {
    child: Child,
    responses: mpsc::Receiver<Value>,
}

impl Client {
    fn new(root: &Path, flags: &[&str]) -> Self {
        let mut child = Command::new(BIN)
            .current_dir(root)
            .args(flags)
            .arg("mcp")
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .unwrap();
        let stdout = child.stdout.take().unwrap();
        let (tx, responses) = mpsc::channel();
        thread::spawn(move || {
            for line in BufReader::new(stdout).lines() {
                let v: Value = serde_json::from_str(&line.unwrap()).unwrap();
                assert_eq!(v["jsonrpc"], "2.0");
                tx.send(v).unwrap();
            }
        });
        Self { child, responses }
    }
    fn send(&mut self, v: Value) {
        writeln!(self.child.stdin.as_mut().unwrap(), "{v}").unwrap();
    }
    fn recv(&self, id: Value) -> Value {
        let reply = self.responses.recv_timeout(Duration::from_secs(5)).unwrap();
        assert_eq!(reply["id"], id, "{reply}");
        reply
    }
    fn start(&mut self, version: &str) -> Value {
        self.send(json!({"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":version,"capabilities":{},"clientInfo":{"name":"fixture","version":"1"}}}));
        let greeting = self.recv(json!(0));
        assert_eq!(
            greeting["result"]["capabilities"]["tools"]["listChanged"],
            false
        );
        self.send(json!({"jsonrpc":"2.0","method":"notifications/initialized"}));
        greeting["result"]["protocolVersion"].clone()
    }
    fn call(&mut self, id: Value, name: &str, args: Value) {
        self.send(json!({"jsonrpc":"2.0","id":id,"method":"tools/call","params":{"name":name,"arguments":args}}));
    }
    fn finish(mut self) {
        drop(self.child.stdin.take());
        let output = self.child.wait_with_output().unwrap();
        assert!(
            output.status.success() && output.stderr.is_empty(),
            "{output:?}"
        );
        assert!(matches!(
            self.responses.recv_timeout(Duration::from_secs(2)),
            Err(mpsc::RecvTimeoutError::Disconnected)
        ));
    }
}

#[test]
fn discovery_and_calls_match_registry() {
    let tmp = tempfile::tempdir().unwrap();
    fs::write(tmp.path().join("雪 a"), "hi\nthere\n").unwrap();
    let mut c = Client::new(tmp.path(), &["--allow-read=."]);
    c.send(json!({"jsonrpc":"2.0","id":"early","method":"tools/list"}));
    assert_eq!(c.recv(json!("early"))["error"]["code"], -32002);
    assert_eq!(c.start("unsupported"), "2025-11-25");
    c.send(json!({"jsonrpc":"2.0","id":1,"method":"tools/list"}));
    let discovery = c.recv(json!(1));
    let tools = discovery["result"]["tools"].as_array().unwrap();
    let registry = roverlang::registry();
    assert_eq!(tools.len(), registry.len());
    for (tool, op) in tools.iter().zip(registry) {
        assert_eq!(tool["name"], op.name);
        assert_eq!(tool["inputSchema"], op.input_schema);
        assert_eq!(
            tool["outputSchema"]["properties"]["result"],
            op.output_schema
        );
        assert_eq!(
            tool["_meta"]["roverlang/permissions"],
            json!(op.permissions)
        );
    }
    c.call(json!("read"), "fs.read", json!({"path":"雪 a"}));
    let r = c.recv(json!("read"));
    let data = &r["result"];
    assert_eq!(data["isError"], false);
    assert_eq!(
        data["structuredContent"],
        json!({"success":true,"result":"hi\nthere\n"})
    );
    assert_eq!(
        serde_json::from_str::<Value>(data["content"][0]["text"].as_str().unwrap()).unwrap(),
        data["structuredContent"]
    );
    for (i, (name, args, code)) in [
        ("fs.read", json!({"path":"missing"}), "FS_NOT_FOUND"),
        ("fs.read", json!({"path":3}), "INVALID_ARGUMENT"),
        ("fs.read", json!({"path":"../outside"}), "PERMISSION_DENIED"),
        (
            "fs.write",
            json!({"path":"out","text":"x","grants":["--allow-write=."]}),
            "INVALID_ARGUMENT",
        ),
        (
            "fs.write",
            json!({"path":"out","text":"x"}),
            "PERMISSION_DENIED",
        ),
        ("env.get", json!({"name":"HOME"}), "PERMISSION_DENIED"),
        (
            "sqlite.query",
            json!({"path":"missing.db","sql":"SELECT 1"}),
            "PERMISSION_DENIED",
        ),
        (
            "http.request",
            json!({"url":"https://example.org/"}),
            "PERMISSION_DENIED",
        ),
        (
            "process.run",
            json!({"program":BIN,"options":{}}),
            "PERMISSION_DENIED",
        ),
    ]
    .into_iter()
    .enumerate()
    {
        let id = json!(i + 2);
        c.call(id.clone(), name, args);
        let result = c.recv(id);
        assert_eq!(result["result"]["isError"], true, "{result}");
        let e = &result["result"]["structuredContent"]["error"];
        assert_eq!(e["code"], code);
        assert_eq!(e["operation"], name);
    }
    assert!(!tmp.path().join("out").exists());
    c.finish();
}

#[test]
fn protocol_errors_do_not_end_the_session() {
    let tmp = tempfile::tempdir().unwrap();
    let mut c = Client::new(tmp.path(), &[]);
    assert_eq!(c.start("2025-06-18"), "2025-06-18");
    writeln!(c.child.stdin.as_mut().unwrap(), "bad json").unwrap();
    assert_eq!(c.recv(Value::Null)["error"]["code"], -32700);
    c.send(json!([]));
    assert_eq!(c.recv(Value::Null)["error"]["code"], -32600);
    c.send(json!({"jsonrpc":"2.0","id":1,"method":"other"}));
    assert_eq!(c.recv(json!(1))["error"]["code"], -32601);
    c.call(json!(2), "unknown", json!({}));
    assert_eq!(c.recv(json!(2))["error"]["code"], -32602);
    c.call(json!(3), "fs.read", json!([]));
    assert_eq!(c.recv(json!(3))["error"]["code"], -32602);
    c.send(json!({"jsonrpc":"2.0","method":"notifications/unknown"}));
    c.send(json!({"jsonrpc":"2.0","id":4,"method":"ping"}));
    assert_eq!(c.recv(json!(4))["result"], json!({}));
    c.finish();
}

#[test]
fn cancellation_releases_a_live_process_and_skips_a_queued_write() {
    let tmp = tempfile::tempdir().unwrap();
    let root = tmp.path();
    let exe = root.join(format!("child{}", std::env::consts::EXE_SUFFIX));
    assert!(
        Command::new("rustc")
            .args(["--edition", "2024", "tests/fixtures/process_child.rs", "-o"])
            .arg(&exe)
            .status()
            .unwrap()
            .success()
    );
    let mut c = Client::new(
        root,
        &[
            &format!("--allow-exec={}", exe.display()),
            "--allow-write=.",
        ],
    );
    c.start("2025-11-25");
    c.call(
        json!("live"),
        "process.run",
        json!({"program":exe,"options":{"args":["tree"]}}),
    );
    let deadline = Instant::now() + Duration::from_secs(5);
    let lock = root.join("leaf.lock");
    while !lock.exists() {
        assert!(Instant::now() < deadline);
        thread::sleep(Duration::from_millis(10));
    }
    c.call(json!(2), "fs.write", json!({"path":"skipped","text":"bad"}));
    // Fill the 16 slots while the first call is blocked. Excess work
    // must be rejected before dispatch and pings must remain responsive.
    for id in 10..24 {
        c.call(json!(id), "system.os", json!({}));
    }
    c.call(
        json!(24),
        "fs.write",
        json!({"path":"overflow","text":"bad"}),
    );
    assert_eq!(c.recv(json!(24))["error"]["code"], -32000);
    c.send(json!({"jsonrpc":"2.0","id":3,"method":"ping"}));
    assert_eq!(c.recv(json!(3))["result"], json!({}));
    for id in (10..24)
        .map(|id| json!(id))
        .chain([json!(2), json!("live")])
    {
        c.send(
            json!({"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":id}}),
        );
    }
    // Cancellations retain their slots until the worker retires the IDs.
    // Retry a pure call only on the explicit queue-full response.
    let deadline = Instant::now() + Duration::from_secs(5);
    let mut id = 25;
    let reply = loop {
        c.call(json!(id), "time.format", json!({"milliseconds":0}));
        let reply = c.recv(json!(id));
        if reply["error"]["code"] != -32000 {
            break reply;
        }
        assert!(Instant::now() < deadline);
        thread::sleep(Duration::from_millis(10));
        id += 1;
    };
    assert_eq!(
        reply["result"]["structuredContent"]["result"],
        "1970-01-01T00:00:00Z"
    );
    File::options()
        .write(true)
        .open(lock)
        .unwrap()
        .try_lock()
        .unwrap();
    assert!(!root.join("overflow").exists());
    assert!(!root.join("skipped").exists());
    c.finish();
}

#[test]
fn oversized_record_cannot_smuggle_a_second_request() {
    let tmp = tempfile::tempdir().unwrap();
    let mut c = Client::new(tmp.path(), &[]);
    c.start("2025-11-25");
    // Make the discarded suffix a complete, otherwise executable ping.
    let input = c.child.stdin.as_mut().unwrap();
    input.write_all(&vec![b' '; 16 * 1024 * 1024 + 1]).unwrap();
    c.send(json!({"jsonrpc":"2.0","id":1,"method":"ping"}));
    assert_eq!(c.recv(Value::Null)["error"]["code"], -32600);
    c.send(json!({"jsonrpc":"2.0","id":2,"method":"ping"}));
    assert_eq!(c.recv(json!(2))["result"], json!({}));
    c.finish();
}

#[test]
fn over_budget_tree_does_not_poison_next_message() {
    let tmp = tempfile::tempdir().unwrap();
    let mut c = Client::new(tmp.path(), &[]);
    c.start("2025-11-25");
    // This valid JSON fits comfortably inside the byte budget.
    writeln!(
        c.child.stdin.as_mut().unwrap(),
        "[{}0]",
        "0,".repeat(199999)
    )
    .unwrap();
    assert_eq!(c.recv(Value::Null)["error"]["code"], -32600);
    c.send(json!({"jsonrpc":"2.0","id":9,"method":"ping"}));
    assert_eq!(c.recv(json!(9))["result"], json!({}));
    c.finish();
}

#[test]
fn host_ceiling_filters_discovery_and_survives_worker_reset() {
    let dir = tempfile::tempdir().unwrap();
    let mut c = Client::new(dir.path(), &["--allow-write=.", "--allow-op=system.os"]);
    c.start("2025-11-25");
    c.send(json!({"jsonrpc":"2.0","id":1,"method":"tools/list"}));
    let listing = c.recv(json!(1));
    let tools = listing["result"]["tools"].as_array().unwrap();
    assert_eq!(tools.len(), 1);
    assert_eq!(tools[0]["name"], "system.os");
    c.call(json!(2), "system.os", json!({}));
    assert_eq!(c.recv(json!(2))["result"]["isError"], false);
    c.call(json!(3), "fs.write", json!({"path":"out","text":"x"}));
    assert_eq!(c.recv(json!(3))["error"]["code"], -32602);
    assert!(!dir.path().join("out").exists());
    c.finish();
}
