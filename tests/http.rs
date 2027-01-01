//! Loopback fixtures speak raw HTTP so they can end a message mid-transfer.
//! Never depend on a public service or a configured proxy for acceptance.
use serde_json::{Value, json};
use std::{
    fs,
    io::{BufRead, BufReader, Read, Write},
    net::TcpListener,
    process::Command,
    thread,
    time::Duration,
};

struct Fixture {
    origin: String,
    dir: tempfile::TempDir,
}

impl Fixture {
    fn new() -> Self {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let origin = format!("http://{}", listener.local_addr().unwrap());
        // Each fixture exits when its test drops the temporary directory.
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().to_owned();
        listener.set_nonblocking(true).unwrap();
        thread::spawn(move || {
            while path.exists() {
                let Ok((mut stream, _)) = listener.accept() else {
                    thread::sleep(Duration::from_millis(5));
                    continue;
                };
                stream.set_nonblocking(false).unwrap();
                stream
                    .set_read_timeout(Some(Duration::from_secs(5)))
                    .unwrap();
                let mut reader = BufReader::new(&stream);
                let mut first = String::new();
                reader.read_line(&mut first).unwrap();
                let mut len = 0;
                let mut custom = false;
                loop {
                    let mut line = String::new();
                    reader.read_line(&mut line).unwrap();
                    if line.is_empty() || line == "\r\n" {
                        break;
                    }
                    let lower = line.to_ascii_lowercase();
                    if let Some(value) = lower.strip_prefix("content-length:") {
                        len = value.trim().parse().unwrap();
                    }
                    custom |= lower == "x-check: yes\r\n";
                }
                let mut body = vec![0; len];
                reader.read_exact(&mut body).unwrap();
                let endpoint = first.split_whitespace().nth(1).unwrap();
                let reply = match endpoint {
                    "/start" => b"302 Found\r\nLocation: end\r\nContent-Length: 0\r\n\r\n".to_vec(),
                    "/loop" => {
                        b"307 Redirect\r\nLocation: /loop\r\nContent-Length: 0\r\n\r\n".to_vec()
                    }
                    "/away" => format!(
                        "302 Found\r\nLocation: {}\r\nContent-Length: 0\r\n\r\n",
                        fs::read_to_string(path.join("target")).unwrap()
                    )
                    .into_bytes(),
                    "/end" => {
                        b"200 OK\r\nX-Item: a\r\nX-Item: b\r\nContent-Length: 2\r\n\r\nok".to_vec()
                    }
                    "/bin" => b"200 OK\r\nContent-Length: 3\r\n\r\n\0\xffx".to_vec(),
                    "/partial" => b"206 Partial Content\r\nContent-Length: 1\r\n\r\nx".to_vec(),
                    "/broken-chunk" => {
                        b"200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nabc".to_vec()
                    }
                    "/cut" => b"200 OK\r\nContent-Length: 6\r\n\r\nabc".to_vec(),
                    "/chunks" => {
                        b"200 OK\r\nTransfer-Encoding: chunked\r\n\r\n3\r\nabc\r\n0\r\n\r\n"
                            .to_vec()
                    }
                    "/slow" => {
                        thread::sleep(Duration::from_secs(2));
                        continue;
                    }
                    "/rest" if custom => {
                        let method = first.split_whitespace().next().unwrap();
                        let mut response = format!(
                            "201 Created\r\nX-Method: {method}\r\nContent-Length: {len}\r\n\r\n"
                        )
                        .into_bytes();
                        response.extend(body);
                        response
                    }
                    _ => b"404 Missing\r\nContent-Length: 0\r\n\r\n".to_vec(),
                };
                let _ = stream.write_all(&[b"HTTP/1.1 ", reply.as_slice()].concat());
            }
        });
        Self { origin, dir }
    }

    fn command(&self) -> Command {
        let mut cmd = Command::new(env!("CARGO_BIN_EXE_roverlang"));
        cmd.current_dir(self.dir.path())
            .env("HTTP_PROXY", "http://127.0.0.1:1")
            .env("NO_PROXY", "");
        cmd
    }

    fn call(&self, name: &str, input: Value) -> Value {
        let out = self
            .command()
            .arg(format!("--allow-net={}", self.origin))
            .arg("--allow-write=.")
            .args(["call", name, "--json", &input.to_string()])
            .output()
            .unwrap();
        assert!(out.stderr.is_empty(), "{out:?}");
        serde_json::from_slice(&out.stdout).unwrap()
    }
}

#[test]
fn adapter_parity_and_grants() {
    let f = Fixture::new();
    for (name, route) in [("request", "start"), ("download", "bin")] {
        let url = format!("{}/{route}", f.origin);
        let mut direct = vec!["http", name, &url];
        let mut input = json!({"url":url});
        let mut lua = format!("http.{name}('{url}'");
        if name == "download" {
            direct.push("out");
            input["path"] = json!("out");
            lua.push_str(",'out'");
        }
        let source = format!("print(json.encode({lua})))");
        let operation = format!("http.{name}");
        let data = input.to_string();
        for args in [
            direct,
            vec!["eval", &source],
            vec!["call", &operation, "--json", &data],
        ] {
            let denied = f
                .command()
                .arg("--allow-write=.")
                .args(&args)
                .output()
                .unwrap();
            assert!(
                !denied.status.success() && format!("{denied:?}").contains("PERMISSION_DENIED")
            );
            let out = f
                .command()
                .arg(format!("--allow-net={}", f.origin))
                .arg("--allow-write=.")
                .args(&args)
                .output()
                .unwrap();
            assert!(out.status.success(), "{out:?}");
            let value: Value = serde_json::from_slice(&out.stdout).unwrap();
            let result = value.get("result").unwrap_or(&value);
            if name == "download" {
                assert_eq!(result, 3);
                let path = f.dir.path().join("out");
                assert_eq!(fs::read(&path).unwrap(), b"\0\xffx");
                fs::remove_file(path).unwrap();
            } else {
                assert_eq!(
                    *result,
                    json!({"status":200,"headers":{"x-item":["a","b"],"content-length":["2"]},"body":"ok"})
                );
            }
        }
    }
}

#[test]
fn no_connection_before_grants_or_across_origins() {
    let f = Fixture::new();
    let trap = TcpListener::bind("127.0.0.1:0").unwrap();
    trap.set_nonblocking(true).unwrap();
    let other = format!("http://{}", trap.local_addr().unwrap());
    fs::write(f.dir.path().join("target"), &other).unwrap();
    let direct = f.call("http.request", json!({"url":other}));
    assert_eq!(direct["error"]["code"], "PERMISSION_DENIED");
    let denied = f
        .command()
        .arg(format!("--allow-net={other}"))
        .args(["http", "download", &other, "out"])
        .output()
        .unwrap();
    assert!(String::from_utf8_lossy(&denied.stderr).contains("PERMISSION_DENIED"));
    let redirect = f
        .command()
        .arg(format!("--allow-net={other}"))
        .arg(format!("--allow-net={}", f.origin))
        .args(["http", "request", &format!("{}/away", f.origin)])
        .output()
        .unwrap();
    assert!(String::from_utf8_lossy(&redirect.stderr).contains("PERMISSION_DENIED"));
    assert_eq!(
        trap.accept().unwrap_err().kind(),
        std::io::ErrorKind::WouldBlock
    );
    for origin in [
        "ftp://host",
        "http://host/path",
        "http://host?key",
        "https://user:pass@host",
    ] {
        assert!(
            !f.command()
                .arg(format!("--allow-net={origin}"))
                .arg("guide")
                .output()
                .unwrap()
                .status
                .success()
        );
    }
}

#[test]
fn rest_status_limits_and_timeout() {
    let f = Fixture::new();
    let call = |path: &str, options: Value| {
        f.call(
            "http.request",
            json!({"url":format!("{}/{path}",f.origin),"options":options}),
        )
    };
    for method in ["POST", "PUT", "PATCH", "DELETE"] {
        let response = call(
            "rest",
            json!({"method":method,"headers":{"X-Check":"yes"},"body":"{\"name\":\"雪\"}"}),
        );
        assert_eq!(response["result"]["status"], 201, "{response}");
        assert_eq!(response["result"]["headers"]["x-method"][0], method);
        assert_eq!(response["result"]["body"], "{\"name\":\"雪\"}");
    }
    assert_eq!(call("bin", json!({}))["error"]["code"], "INVALID_UTF8");
    assert_eq!(call("missing", json!({}))["result"]["status"], 404);
    assert_eq!(
        call("start", json!({"method":"POST"}))["result"]["status"],
        302
    );
    assert_eq!(call("end", json!({"method":"HEAD"}))["result"]["body"], "");
    for options in [
        json!({"headers":{"Host":"other"}}),
        json!({"headers":{"x":"a\r\nb"}}),
        json!({"body":"get"}),
        json!({"timeout":0}),
        json!({"max_bytes":8388609}),
    ] {
        assert_eq!(call("end", options)["error"]["code"], "INVALID_ARGUMENT");
    }
    assert_eq!(
        call("chunks", json!({"max_bytes":3}))["result"]["body"],
        "abc"
    );
    for (path, code) in [
        ("chunks", "LIMIT_EXCEEDED"),
        ("bin", "LIMIT_EXCEEDED"),
        ("loop", "HTTP_REDIRECT"),
        ("slow", "HTTP_TIMEOUT"),
    ] {
        let response = call(path, json!({"max_bytes":2,"timeout":1}));
        assert_eq!(response["error"]["code"], code, "{response}");
    }
}

#[test]
fn failed_download_preserves_destination() {
    let f = Fixture::new();
    let out = f.dir.path().join("out");
    let get = |endpoint: &str, overwrite: bool, max: u32| {
        f.call("http.download",json!({"url":format!("{}/{endpoint}",f.origin),"path":"out","overwrite":overwrite,"options":{"max_bytes":max}}))
    };
    assert_eq!(get("cut", false, 10)["error"]["code"], "HTTP_IO");
    assert!(!out.exists());
    fs::write(&out, b"old").unwrap();
    for (route, max, code) in [
        ("cut", 10, "HTTP_IO"),
        ("broken-chunk", 10, "HTTP_IO"),
        ("partial", 10, "HTTP_STATUS"),
        ("missing", 10, "HTTP_STATUS"),
        ("bin", 2, "LIMIT_EXCEEDED"),
    ] {
        let reply = get(route, true, max);
        assert_eq!(reply["error"]["code"], code, "{reply}");
        assert_eq!(fs::read(&out).unwrap(), b"old");
    }
    assert_eq!(get("bin", false, 3)["error"]["code"], "FS_EXISTS");
    assert_eq!(get("bin", true, 3)["result"], 3);
    assert_eq!(fs::read(out).unwrap(), b"\0\xffx");
}

#[test]
fn read_only_origin_preserves_safe_methods_and_denies_mutations() {
    let f = Fixture::new();
    for method in ["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE"] {
        let args = json!({"url":format!("{}/end",f.origin),"options":{"method":method}});
        let out = f
            .command()
            .arg(format!("--allow-net-read={}", f.origin))
            .args(["call", "http.request", "--json", &args.to_string()])
            .output()
            .unwrap();
        let reply: Value = serde_json::from_slice(&out.stdout).unwrap();
        if matches!(method, "GET" | "HEAD") {
            assert_eq!(reply["result"]["status"], 200, "{reply}");
        } else {
            assert_eq!(reply["error"]["code"], "PERMISSION_DENIED", "{reply}");
        }
    }
    let out = f
        .command()
        .arg(format!("--allow-net-read={}/start", f.origin))
        .args(["system", "os"])
        .output()
        .unwrap();
    assert!(!out.status.success());
}
