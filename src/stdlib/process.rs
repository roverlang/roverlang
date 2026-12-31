//! Literal child arguments and separate bounded streams. An execution grant
//! trusts the selected program with the user's OS privileges.
use crate::{Context, Failure, Result};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use std::{
    collections::BTreeMap,
    io::Read,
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
    #[serde(default = "default_timeout")]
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

/// Continue draining even after the retention limit, otherwise a full pipe can
/// deadlock a child. Exceeding the limit is an explicit failure, never success.
fn drain(mut pipe: impl Read) -> Result<String> {
    const LIMIT: usize = 1024 * 1024;
    let mut buffer = Vec::new();
    pipe.by_ref()
        .take((LIMIT + 1) as u64)
        .read_to_end(&mut buffer)
        .map_err(|_| io_failure())?;
    if buffer.len() > LIMIT {
        std::io::copy(&mut pipe, &mut std::io::sink()).map_err(|_| io_failure())?;
        return Err(Failure::new(
            "LIMIT_EXCEEDED",
            "Process stream exceeds 1 MiB",
        ));
    }
    String::from_utf8(buffer)
        .map_err(|_| Failure::new("INVALID_UTF8", "Expected UTF-8 process output"))
}

pub(super) fn run(ctx: &Context, input: RunArgs) -> Result<Outcome> {
    let options = input.options;
    if !(1..=3600).contains(&options.timeout)
        || options
            .env
            .keys()
            .any(|k| k.is_empty() || k.contains(['=', '\0']))
    {
        return Err(Failure::invalid("Invalid timeout or environment name"));
    }
    let path = ctx.cwd.join(&input.program);
    if !ctx.programs.contains(&path) {
        return Err(Failure::denied());
    }
    #[cfg(windows)]
    if !path
        .extension()
        .is_some_and(|s| s.eq_ignore_ascii_case("exe"))
    {
        return Err(Failure::invalid("Windows requires an explicit .exe path"));
    }
    let deadline = Instant::now() + Duration::from_secs(options.timeout.into());
    let mut child = Command::new(path)
        .args(options.args)
        .current_dir(&ctx.cwd)
        .env_clear()
        .envs(options.env)
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|_| Failure::new("PROCESS_SPAWN_FAILED", "Could not launch program"))?;
    let out = child.stdout.take().unwrap();
    let err = child.stderr.take().unwrap();
    let (tx, rx) = mpsc::channel();
    let tx_out = tx.clone();
    thread::spawn(move || {
        let _ = tx_out.send((0, drain(out)));
    });
    thread::spawn(move || {
        let _ = tx.send((1, drain(err)));
    });
    let (status, timed_out) = loop {
        if let Some(status) = child.try_wait().map_err(|_| io_failure())? {
            break (status, false);
        }
        if Instant::now() >= deadline {
            let _ = child.kill();
            break (child.wait().map_err(|_| io_failure())?, true);
        }
        thread::sleep(Duration::from_millis(5));
    };
    // A descendant can inherit the pipes. Bound the EOF wait even after the
    // direct child exits. Process-tree containment belongs to the OS layer.
    let mut streams = [String::new(), String::new()];
    let eof_deadline = Instant::now() + Duration::from_secs(2);
    for _ in 0..2 {
        let (index, text) = rx
            .recv_timeout(eof_deadline.saturating_duration_since(Instant::now()))
            .map_err(|_| io_failure())?;
        streams[index] = text?;
    }
    let [stdout, stderr] = streams;
    #[cfg(unix)]
    let signal = std::os::unix::process::ExitStatusExt::signal(&status);
    #[cfg(not(unix))]
    let signal = None;
    Ok(Outcome {
        exit_code: status.code(),
        signal,
        stdout,
        stderr,
        timed_out,
    })
}
