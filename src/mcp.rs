//! Tools-only MCP server over newline-delimited JSON-RPC. A single event loop
//! owns protocol state and stdout. A serialized worker keeps host effects in
//! request order while the reader can still deliver cancellation and pings.
use crate::{Context, Failure, Operation, Result};
use serde_json::{Value, json};
use std::{
    collections::HashMap,
    io::{self, BufRead, Read, Write},
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
        mpsc,
    },
    thread,
    time::{Duration, Instant},
};

const VERSION: &str = "2025-11-25";
const MAX_FRAME: usize = crate::limits::FRAME;
const MAX_CALLS: usize = 16;

fn error(id: &Value, code: i32, message: &str) -> Value {
    json!({"jsonrpc":"2.0","id":id,"error":{"code":code,"message":message}})
}
fn reply(id: &Value, result: Value) -> Value {
    json!({"jsonrpc":"2.0","id":id,"result":result})
}

/// MCP structured content must be an object, even for string and list tools.
/// Keep the existing agent envelope in both the text and structured forms.
fn descriptor(op: &Operation) -> Value {
    let output = json!({
        "type":"object",
        "properties":{
            "success":{"type":"boolean"},
            "result":op.output_schema,
            "error":{"type":"object"}
        },
        "required":["success"],
        "oneOf":[
            {"properties":{"success":{"const":true}},"required":["result"]},
            {"properties":{"success":{"const":false}},"required":["error"]}
        ],
        "additionalProperties":false
    });
    json!({"name":op.name,"description":op.description,"inputSchema":op.input_schema,
        "outputSchema":output,"_meta":{"roverlang/permissions":op.permissions,
            "roverlang/dryRun":op.dry_run,"roverlang/effects":op.effects,"roverlang/errors":op.errors,"roverlang/example":op.example}})
}

fn outcome(result: Result<Value>) -> Value {
    let failed = result.is_err();
    let envelope = match result {
        Ok(value) => json!({"success":true,"result":value}),
        Err(failure) => json!({"success":false,"error":failure}),
    };
    json!({"isError":failed,"content":[{"type":"text","text":envelope.to_string()}],
        "structuredContent":envelope})
}

enum Event {
    Frame(Result<Value>, usize),
    Done(Value, Result<Value>),
    Eof,
    ReadFailed,
}

struct Job {
    id: Value,
    index: usize,
    args: Value,
    token: Arc<AtomicBool>,
}

/// Bound the allocation before looking for a newline. Drain the remainder
/// of an oversized record so its suffix can never become a second command.
fn read_frames(tx: mpsc::SyncSender<Event>) -> io::Result<()> {
    let mut input = io::stdin().lock();
    loop {
        let mut line = Vec::new();
        let size = input
            .by_ref()
            .take(MAX_FRAME as u64 + 1)
            .read_until(b'\n', &mut line)?;
        if size == 0 {
            let _ = tx.send(Event::Eof);
            return Ok(());
        }
        let frame = if size > MAX_FRAME {
            if !line.ends_with(b"\n") {
                input.skip_until(b'\n')?;
            }
            Err(Failure::new("LIMIT_EXCEEDED", "Request exceeds 16 MiB"))
        } else {
            std::str::from_utf8(&line)
                .map_err(|_| Failure::invalid("Expected UTF-8"))
                .and_then(crate::parse_json)
        };
        if tx.send(Event::Frame(frame, size)).is_err() {
            return Ok(());
        }
    }
}

#[derive(Default, PartialEq)]
enum Phase {
    #[default]
    New,
    Negotiated,
    Ready,
}

#[derive(Default)]
struct Session {
    phase: Phase,
    pending: HashMap<Value, (Arc<AtomicBool>, usize)>,
    queued_bytes: usize,
}

impl Session {
    fn cancel_all(&self) {
        for (flag, _) in self.pending.values() {
            flag.store(true, Ordering::Release);
        }
    }

    fn complete(&mut self, id: Value, result: Result<Value>) -> Option<Value> {
        let (token, bytes) = self.pending.remove(&id)?;
        self.queued_bytes -= bytes;
        // A cancellation that wins the race with completion suppresses the
        // reply. A late cancellation for an already retired ID is ignored.
        (!token.load(Ordering::Acquire)).then(|| reply(&id, outcome(result)))
    }

    fn receive(
        &mut self,
        msg: Value,
        size: usize,
        ops: &[Operation],
        jobs: &mpsc::Sender<Job>,
    ) -> Option<Value> {
        let id = &msg["id"];
        let method = msg["method"].as_str();
        let notification = msg.get("id").is_none();
        if msg["jsonrpc"] != "2.0"
            || method.is_none()
            || (!notification && !(id.is_string() || id.is_i64()))
            || msg.get("result").is_some()
            || msg.get("error").is_some()
        {
            return Some(error(&Value::Null, -32600, "Invalid request"));
        }
        let method = method.unwrap();
        let params = &msg["params"];
        if notification {
            match method {
                "notifications/initialized" if self.phase == Phase::Negotiated => {
                    self.phase = Phase::Ready
                }
                "notifications/cancelled" => {
                    if let Some((flag, _)) = self.pending.get(&params["requestId"]) {
                        flag.store(true, Ordering::Release);
                    }
                }
                _ => (),
            }
            return None;
        }
        if self.pending.contains_key(id) {
            return Some(error(id, -32600, "Request ID already in use"));
        }
        if msg.get("params").is_some() && !params.is_object() {
            return Some(error(id, -32602, "Expected an object for params"));
        }
        Some(match method {
            "ping" => reply(id, json!({})),
            "initialize" if self.phase == Phase::New => {
                if !params["protocolVersion"].is_string()
                    || !params["capabilities"].is_object()
                    || !params["clientInfo"]["name"].is_string()
                    || !params["clientInfo"]["version"].is_string()
                {
                    return Some(error(
                        id,
                        -32602,
                        "Expected protocolVersion, capabilities and clientInfo",
                    ));
                }
                self.phase = Phase::Negotiated;
                let version = if params["protocolVersion"] == "2025-06-18" {
                    "2025-06-18"
                } else {
                    VERSION
                };
                reply(
                    id,
                    json!({"protocolVersion":version,"capabilities":{"tools":{"listChanged":false}},
                    "serverInfo":{"name":"roverlang","version":env!("CARGO_PKG_VERSION")},
                    "instructions":"Tool names match Roverlang operations. Grants are fixed at launch. Check isError and structuredContent."}),
                )
            }
            "initialize" => error(id, -32600, "Already initialized"),
            _ if self.phase != Phase::Ready => error(id, -32002, "Initialize the session first"),
            "tools/list" if params.get("cursor").is_some() => {
                error(id, -32602, "No continuation cursor")
            }
            "tools/list" => reply(
                id,
                json!({"tools":ops.iter().map(descriptor).collect::<Vec<_>>()}),
            ),
            "tools/call" => {
                let Some(name) = params["name"].as_str() else {
                    return Some(error(id, -32602, "Expected tool name"));
                };
                let Some(index) = ops.iter().position(|op| op.name == name) else {
                    return Some(error(id, -32602, "Unknown tool"));
                };
                if params.get("arguments").is_some_and(|v| !v.is_object())
                    || params
                        .as_object()
                        .unwrap()
                        .keys()
                        .any(|k| !matches!(k.as_str(), "name" | "arguments" | "_meta"))
                {
                    return Some(error(
                        id,
                        -32602,
                        "Expected name and optional arguments object",
                    ));
                }
                if self.pending.len() >= MAX_CALLS || self.queued_bytes + size > MAX_FRAME {
                    return Some(error(id, -32000, "Tool queue full"));
                }
                let token = Arc::new(AtomicBool::new(false));
                let args = params
                    .get("arguments")
                    .cloned()
                    .unwrap_or_else(|| json!({}));
                if jobs
                    .send(Job {
                        id: id.clone(),
                        index,
                        args,
                        token: token.clone(),
                    })
                    .is_err()
                {
                    return Some(error(id, -32603, "Tool worker unavailable"));
                }
                self.pending.insert(id.clone(), (token, size));
                self.queued_bytes += size;
                return None;
            }
            _ => error(id, -32601, "Method not found"),
        })
    }
}

fn output(message: &Value) -> Result<()> {
    let mut stdout = io::stdout().lock();
    writeln!(stdout, "{message}")
        .and_then(|_| stdout.flush())
        .map_err(|_| Failure::new("OUTPUT_IO", "Cannot write MCP response"))
}

fn event_loop(
    session: &mut Session,
    ops: &[Operation],
    jobs: &mpsc::Sender<Job>,
    events: mpsc::Receiver<Event>,
) -> Result<()> {
    let mut shutdown: Option<Instant> = None;
    loop {
        // A finite piped transcript may close stdin immediately after a call.
        // Allow short jobs to drain, then interrupt outstanding work on EOF.
        let event = if let Some(deadline) = shutdown {
            if session.pending.is_empty() {
                break;
            }
            events
                .recv_timeout(deadline.saturating_duration_since(Instant::now()))
                .ok()
        } else {
            events.recv().ok()
        };
        let response = match event {
            Some(Event::Frame(Ok(msg), size)) => session.receive(msg, size, ops, jobs),
            Some(Event::Frame(Err(e), _)) if e.code == "LIMIT_EXCEEDED" => {
                Some(error(&Value::Null, -32600, &e.message))
            }
            Some(Event::Frame(Err(_), _)) => Some(error(&Value::Null, -32700, "Parse error")),
            Some(Event::Done(id, result)) => session.complete(id, result),
            Some(Event::Eof) => {
                shutdown = Some(Instant::now() + Duration::from_millis(250));
                None
            }
            Some(Event::ReadFailed) => {
                return Err(Failure::new("INPUT_IO", "Cannot read MCP request"));
            }
            None => break,
        };
        if let Some(message) = response {
            output(&message)?;
        }
    }
    Ok(())
}

/// Only the host constructs the context. Every call uses the original pinned
/// handles and typed operation handler, with its own cancellation token.
pub fn serve(mut ctx: Context, mut ops: Vec<Operation>) -> Result<()> {
    // Listing and name lookup share this filtered catalog for the session.
    ops.retain(|op| ctx.permits_operation(op.name));
    let (tx, events) = mpsc::sync_channel(2);
    let reader = tx.clone();
    thread::spawn(move || {
        if read_frames(reader.clone()).is_err() {
            let _ = reader.send(Event::ReadFailed);
        }
    });
    let (jobs, work) = mpsc::channel::<Job>();
    thread::scope(|scope| {
        let catalog = &ops;
        scope.spawn(move || {
            for job in work {
                ctx.call = crate::permissions::CallState {
                    audit: ctx.call.audit,
                    cancellation: job.token,
                    ..Default::default()
                };
                let result = ctx
                    .checkpoint()
                    .and_then(|_| catalog[job.index].invoke(&ctx, job.args))
                    .map_err(|e| if ctx.call.audit { e.redacted() } else { e });
                if tx.send(Event::Done(job.id, result)).is_err() {
                    break;
                }
            }
        });
        let mut session = Session::default();
        let result = event_loop(&mut session, &ops, &jobs, events);
        session.cancel_all();
        drop(jobs);
        result
    })
}
