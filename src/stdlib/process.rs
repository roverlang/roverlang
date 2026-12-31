//! Literal child arguments and separate bounded streams. An execution grant
//! trusts the selected program with the user's OS privileges.
use crate::{Context, Failure, Result};
use command_group::CommandGroup;
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use std::{
    collections::BTreeMap,
    io::{self, Read, Write},
    process::{Command, Stdio},
    sync::mpsc,
    thread,
    time::{Duration, Instant},
};

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct RunArgs {
    program: String,
    options: Options,
}

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
struct Options {
    #[serde(default)]
    args: Vec<String>,
    /// Emit UTF-8 chunks as process.output JSON lines on Roverlang stderr.
    #[serde(default)]
    stream: bool,
    #[serde(default = "default_timeout")]
    #[schemars(range(min = 1, max = 3600))]
    timeout: u32,
    #[serde(default)]
    env: BTreeMap<String, String>,
}

fn default_timeout() -> u32 {
    30
}

#[derive(Serialize, JsonSchema)]
pub(super) struct Outcome {
    exit_code: Option<i32>,
    signal: Option<i32>,
    stdout: String,
    stderr: String,
    timed_out: bool,
}

fn io_failure() -> Failure {
    Failure::new("PROCESS_IO", "Process I/O failed")
}

/// Serialize a complete record under one lock so concurrent pipe readers can
/// never splice two JSON objects together. A chunk may span multiple lines.
fn emit(stream: &str, text: &str) -> Result<()> {
    let event = serde_json::json!({"event":"process.output","stream":stream,"text":text});
    let mut sink = io::stderr().lock();
    writeln!(sink, "{event}")
        .and_then(|_| sink.flush())
        .map_err(|_| io_failure())
}

/// Keep draining after a limit or encoding error. Closing the pipe early can
/// change the child's exit status, and a full pipe can stall the other writer.
fn drain(mut pipe: impl Read, stream: &str, live: bool) -> Result<String> {
    const LIMIT: usize = 1024 * 1024;
    let mut buffer = Vec::new();
    let mut chunk = [0; 8192];
    let mut sent = 0;
    let mut failure = None;
    loop {
        let n = match pipe.read(&mut chunk) {
            Ok(0) => break,
            Ok(n) => n,
            Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
            Err(_) => return Err(io_failure()),
        };
        if failure.is_some() {
            continue;
        }
        if buffer.len() + n > LIMIT {
            failure = Some(Failure::new(
                "LIMIT_EXCEEDED",
                "Process stream exceeds 1 MiB",
            ));
            continue;
        }
        buffer.extend_from_slice(&chunk[..n]);
        if live {
            // Pipe reads can split one scalar. Revisit only the incomplete
            // suffix on the next read, keeping total decoding work linear.
            let pending = &buffer[sent..];
            let text = match std::str::from_utf8(pending) {
                Ok(text) => text,
                Err(e) if e.error_len().is_none() => {
                    std::str::from_utf8(&pending[..e.valid_up_to()]).unwrap()
                }
                Err(_) => {
                    failure = Some(invalid_utf8());
                    continue;
                }
            };
            if !text.is_empty() {
                failure = emit(stream, text).err();
                sent += text.len();
            }
        }
    }
    if let Some(error) = failure {
        return Err(error);
    }
    String::from_utf8(buffer).map_err(|_| invalid_utf8())
}

fn invalid_utf8() -> Failure {
    Failure::new("INVALID_UTF8", "Expected UTF-8 process output")
}

pub(super) fn run(ctx: &Context, input: RunArgs) -> Result<Outcome> {
    let options = input.options;
    // Live stream events carry raw child text on the same descriptor as
    // audit records. Refuse this combination before launching the child.
    if ctx.call.audit && options.stream {
        return Err(Failure::invalid(
            "Live streaming conflicts with audit logging",
        ));
    }
    if !(1..=3600).contains(&options.timeout)
        || options.args.iter().any(|arg| arg.contains('\0'))
        || options.env.values().any(|value| value.contains('\0'))
        || options
            .env
            .keys()
            .any(|k| k.is_empty() || k.contains(['=', '\0']))
    {
        return Err(Failure::invalid("Invalid timeout, argument or environment"));
    }
    let path = ctx.grants.cwd.join(&input.program);
    if !ctx.grants.programs.contains(&path) {
        return Err(Failure::denied());
    }
    #[cfg(windows)]
    if !path
        .extension()
        .is_some_and(|s| s.eq_ignore_ascii_case("exe"))
    {
        return Err(Failure::invalid("Windows requires an explicit .exe path"));
    }
    let deadline = ctx.until(Instant::now() + Duration::from_secs(options.timeout.into()));
    let mut command = Command::new(path);
    command
        .args(options.args)
        .current_dir(&ctx.grants.cwd)
        .env_clear()
        .envs(options.env)
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());
    let mut group = command.group();
    // Closing a Windows job should also clean up on early returns.
    #[cfg(windows)]
    group.kill_on_drop(true);
    ctx.checkpoint()?;
    let mut child = group
        .spawn()
        .map_err(|_| Failure::new("PROCESS_SPAWN_FAILED", "Could not launch program"))?;
    let out = child.inner().stdout.take().unwrap();
    let err = child.inner().stderr.take().unwrap();
    let (tx, rx) = mpsc::channel();
    let tx_out = tx.clone();
    thread::spawn(move || {
        let _ = tx_out.send((0, drain(out, "stdout", options.stream)));
    });
    thread::spawn(move || {
        let _ = tx.send((1, drain(err, "stderr", options.stream)));
    });
    let (status, timed_out) = loop {
        // Observe the leader independently. Waiting on the group here
        // would let a grandchild delay detection of a completed command.
        if let Some(status) = child.inner().try_wait().map_err(|_| io_failure())? {
            // An empty Unix process group already ceased to exist.
            let _ = child.kill();
            break (status, false);
        }
        if ctx.cancelled() || Instant::now() >= deadline {
            child.kill().map_err(|_| io_failure())?;
            break (child.inner().wait().map_err(|_| io_failure())?, true);
        }
        thread::sleep(Duration::from_millis(5));
    };
    // A descendant can inherit the pipes. Bound the EOF wait even after the
    // direct child exits. A Unix descendant can leave its group.
    let mut streams = [Ok(String::new()), Ok(String::new())];
    let eof_deadline = Instant::now() + Duration::from_secs(2);
    for _ in 0..2 {
        let (index, text) = rx
            .recv_timeout(eof_deadline.saturating_duration_since(Instant::now()))
            .map_err(|_| io_failure())?;
        streams[index] = text;
    }
    ctx.checkpoint()?;
    let [stdout, stderr] = streams;
    #[cfg(unix)]
    let signal = std::os::unix::process::ExitStatusExt::signal(&status);
    #[cfg(not(unix))]
    let signal = None;
    Ok(Outcome {
        exit_code: status.code(),
        signal,
        stdout: stdout?,
        stderr: stderr?,
        timed_out,
    })
}
