//! CLI and single-request JSON adapters. Never interpret flags from a payload.
use roverlang::{Context, Failure, Operation, Result, registry, runtime};
use serde_json::{Value, json};
use std::{
    env, fs,
    io::{self, Read, Write},
    process::ExitCode,
};

/// A committed operation cannot be retried just because delivery failed.
fn emit(args: std::fmt::Arguments<'_>) -> Result<()> {
    let mut out = io::stdout().lock();
    writeln!(out, "{args}")
        .and_then(|_| out.flush())
        .map_err(|_| Failure::new("OUTPUT_IO", "Cannot deliver result"))
}
macro_rules! line { ($($arg:tt)*) => {emit(format_args!($($arg)*))?}; }

const HELP: &str = "Roverlang — portable automation with embedded Lua

Usage: roverlang [grants] [--audit] [--dry-run] <command>
  --audit              Log operation metadata and redact structured failure details
  --dry-run            Preview call only: fs.write, fs.copy, fs.move, json.write
  run <file> [--json | --input-json <value or ->] [-- args...]\n  arg[1] is the first argument. In JSON mode use rover.input() and rover.result(value).\n  check <file> [--json] | eval <source>
  mcp                  Serve MCP tools over stdio
  guide | api [module|operation] [--json|--compact]
  <module> <operation> [arguments...]
  call <module.operation> --json <object or ->
  --help | --version

Grants (repeatable): --allow-read=DIR --allow-write=DIR --allow-delete=DIR --allow-env=NAME --allow-exec=FILE --allow-net=ORIGIN
  --allow-op=NAME       Restrict registry calls to exact names (repeatable)
  --allow-net-read=ORIGIN  Permit GET and HEAD only
  --allow-db-read=FILE --allow-db-write=FILE (mutations need both database grants)
Use trusted scripts only. Check validates syntax and direct calls without executing.";

fn usage() -> Failure {
    Failure::new("USAGE", HELP).in_op("cli")
}

/// Human help and machine schemas come from the same immutable descriptors.
/// A module is always a collection, even when it exposes only one operation.
fn inspect(ops: &[Operation], filter: Option<&str>, machine: bool, compact: bool) -> Result<()> {
    let selected: Vec<_> = ops
        .iter()
        .filter(|op| filter.is_none_or(|f| op.name == f || op.name.split('.').next() == Some(f)))
        .collect();
    if selected.is_empty() {
        return Err(Failure::new("UNKNOWN_OPERATION", "Unknown module or operation").in_op("api"));
    }
    if machine {
        if filter.is_some_and(|f| f.contains('.')) {
            line!("{}", json!(selected[0]));
        } else {
            line!("{}", json!(selected));
        }
    } else {
        for op in selected {
            let args = op
                .parameters
                .iter()
                .map(|name| {
                    let required = op.input_schema["required"]
                        .as_array()
                        .is_some_and(|fields| fields.iter().any(|key| key == *name));
                    if required {
                        name.to_string()
                    } else {
                        format!("{name}?")
                    }
                })
                .collect::<Vec<_>>()
                .join(", ");
            if compact {
                line!("{}({})", op.name, args);
                continue;
            }
            line!(
                "{}({})  {}  {:?}",
                op.name,
                args,
                op.description,
                op.permissions
            );
            if filter.is_some() {
                line!("  roverlang call {} --json '{}'", op.name, op.example);
            }
        }
    }
    Ok(())
}

fn json_input(input: &str, name: &str) -> Result<Value> {
    let mut buf = String::new();
    let input = if input == "-" {
        io::stdin()
            .take(roverlang::limits::FRAME as u64 + 1)
            .read_to_string(&mut buf)
            .map_err(|_| Failure::invalid("Expected UTF-8 input").in_op(name))?;
        if buf.len() > roverlang::limits::FRAME {
            return Err(Failure::new("LIMIT_EXCEEDED", "Input exceeds 16 MiB").in_op(name));
        }
        &buf
    } else {
        input
    };
    roverlang::parse_json(input).map_err(|e| e.in_op(name))
}

/// Only flags before the separator belong to the host. A script argument
/// that resembles a grant or output option is always literal data.
fn workflow(ctx: Context, args: &[String]) -> Result<Value> {
    let (path, rest) = args.split_first().ok_or_else(usage)?;
    let (options, argv) = rest.split_at(rest.iter().position(|a| a == "--").unwrap_or(rest.len()));
    let input = match options {
        [] => None,
        [flag] if flag == "--json" => Some(Value::Null),
        [flag, data] if flag == "--input-json" => Some(json_input(data, "run")?),
        _ => return Err(usage()),
    };
    let source = read_script(path).map_err(|_| {
        Failure::new("SCRIPT_IO", "Cannot read script")
            .at(path)
            .in_op("run")
    })?;
    runtime::execute(
        ctx,
        registry(),
        source,
        path,
        true,
        runtime::Invocation {
            args: argv.get(1..).unwrap_or_default(),
            input,
        },
    )
}

fn call(ctx: &Context, ops: &[Operation], name: &str, input: &str, preview: bool) -> Result<Value> {
    let op = ops
        .iter()
        .find(|op| op.name == name)
        .ok_or_else(|| Failure::new("UNKNOWN_OPERATION", "Unknown operation").in_op(name))?;
    let args = json_input(input, name)?;
    let value = op.invoke(ctx, args)?;
    if preview {
        return Ok(json!({"dry_run":true,"operation":op.name,"effects":op.effects}));
    }
    Ok(value)
}

// Probe one extra byte so oversized scripts cannot run a valid prefix.
fn read_script(path: &str) -> io::Result<Vec<u8>> {
    let mut bytes = Vec::new();
    fs::File::open(path)?
        .take(roverlang::limits::DATA as u64 + 1)
        .read_to_end(&mut bytes)?;
    Ok(bytes)
}

// Keep the successful v1 shape for clean checks. Advisory messages are
// additive, and audit mode suppresses source locations on both paths.
fn check_script(ctx: Context, source: &str, audit: bool) -> Result<Value> {
    let bytes = read_script(source).map_err(|_| {
        Failure::new("SCRIPT_IO", "Cannot read script")
            .at(source)
            .in_op("check")
    })?;
    let warnings = runtime::execute(ctx, registry(), bytes, source, false, Default::default())?;
    if warnings.is_array() && !audit {
        Ok(json!({"valid":true,"warnings":warnings}))
    } else {
        Ok(json!({"valid":true}))
    }
}

fn dispatch(ctx: Context, args: &[String]) -> Result<()> {
    let mut ops = registry();
    if matches!(args.first().map(String::as_str), Some("guide" | "api")) {
        ops.retain(|op| ctx.permits_operation(op.name));
    }
    match args {
        [action] if action == "mcp" => roverlang::mcp::serve(ctx, ops)?,
        [flag] if flag == "--version" || flag == "-V" => {
            line!("roverlang {}", env!("CARGO_PKG_VERSION"))
        }
        [flag] if flag == "--help" || flag == "-h" => line!("{HELP}"),
        [action, rest @ ..] if action == "run" => {
            workflow(ctx, rest)?;
        }
        [action, source] if action == "check" => {
            check_script(ctx, source, true)?;
        }
        [action, source] if action == "eval" => {
            runtime::execute(
                ctx,
                ops,
                source.as_bytes().to_vec(),
                "eval",
                true,
                Default::default(),
            )?;
        }
        [action] if action == "guide" => {
            line!(
                "{HELP}\n\nGrants precede commands. Use call for JSON. Use api --compact for signatures and api NAME --json for a schema.\nExample: roverlang --allow-read=. call fs.read --json '{{\"path\":\"notes.txt\"}}'\nText arguments are literal. Use JSON for arrays, objects and booleans. A ? marks an optional argument.\nLua uses json.null and json.array() for null and empty arrays."
            );
            line!(
                "Modules are preloaded globals. Use sqlite.query directly, without require or a rover. prefix. Pass arguments positionally. Keep module names free. Use relative_path as a loop variable so path.join remains callable. For filenames use path.join({{\"input\", relative_path}}). Lua string.match uses %d for digits. regex.is_match uses [0-9] instead. HTTP returns one table. Use the exact origin from input, including its variable port. Do not hard-code an address. rover.result stages a value and execution continues. Use return to exit early. Empty query results are truthy, so test #rows. Failures raise Lua errors. Use pcall to handle them.\n{}",
                include_str!("../examples/guide.lua")
            );
            inspect(&ops, None, false, false)?;
        }
        [action, rest @ ..] if action == "api" => {
            let json = rest.last().is_some_and(|s| s == "--json");
            let compact = rest.last().is_some_and(|s| s == "--compact");
            let filters = &rest[..rest.len() - usize::from(json || compact)];
            if filters.len() > 1 {
                return Err(usage());
            }
            inspect(&ops, filters.first().map(String::as_str), json, compact)?;
        }
        [module, method, rest @ ..] => {
            let name = format!("{module}.{method}");
            let op = ops.iter().find(|op| op.name == name).ok_or_else(usage)?;
            // Literal strings must survive shell quoting unchanged. Container
            // and scalar arguments of other types use JSON syntax.
            let mut values = vec![];
            for (i, s) in rest.iter().enumerate() {
                let key = op.parameters.get(i).ok_or_else(usage)?;
                let schema = &op.input_schema["properties"][*key];
                // Optional string arguments such as archive digests have a
                // nullable schema. Omission supplies None, not the text "null".
                let kind = &schema["type"];
                let optional_text = kind.as_array().is_some_and(|types| {
                    types.len() == 2
                        && types.iter().any(|t| t == "string")
                        && types.iter().any(|t| t == "null")
                });
                values.push(if kind == "string" || optional_text {
                    Value::String(s.clone())
                } else {
                    roverlang::parse_json(s).map_err(|_| {
                        Failure::invalid(format!("Expected JSON for {key}")).in_op(op.name)
                    })?
                });
            }
            match op.invoke(&ctx, op.positional(values)?)? {
                Value::String(s) => io::stdout()
                    .write_all(s.as_bytes())
                    .map_err(|_| Failure::new("OUTPUT_IO", "Cannot write result").in_op(op.name))?,
                other => line!("{other}"),
            }
        }
        _ => return Err(usage()),
    }
    Ok(())
}

fn main() -> ExitCode {
    let args = env::args_os()
        .skip(1)
        .map(|s| s.into_string())
        .collect::<std::result::Result<Vec<_>, _>>();
    let Ok(args) = args else {
        let _ = writeln!(io::stderr(), "Expected UTF-8 arguments");
        return ExitCode::from(2);
    };
    let n = args
        .iter()
        .take_while(|s| s.starts_with("--allow-") || matches!(s.as_str(), "--audit" | "--dry-run"))
        .count();
    let (flags, command) = args.split_at(n);
    let preview = flags.iter().any(|f| f == "--dry-run");
    let audit = flags.iter().any(|f| f == "--audit");
    let ctx = Context::new().and_then(|mut ctx| {
        if preview && !command.first().is_some_and(|s| s == "call") {
            return Err(usage());
        }
        ctx.modes(audit, preview);
        for flag in flags.iter().filter(|s| s.starts_with("--allow-")) {
            let (key, value) = flag.split_once('=').ok_or_else(usage)?;
            ctx.grant(key, value).map_err(|e| e.in_op("cli"))?;
        }
        Ok(ctx)
    });
    // Machine transports must never print progress alongside their JSON.
    let machine = matches!(command,[action,_,flag,..] if action=="run" && matches!(flag.as_str(),"--json"|"--input-json"))
        || command.first().is_some_and(|c| c == "call")
        || matches!(command, [action,_,flag] if action=="check" && flag=="--json");
    let json_error = machine
        || (command.first().is_some_and(|c| c == "api")
            && command.last().is_some_and(|f| f == "--json"));
    let result = if machine {
        ctx.and_then(|ctx| match command {
            [action, rest @ ..] if action == "run" => workflow(ctx, rest),
            [action, _, _] if action == "check" => check_script(ctx, &command[1], audit),
            [_, name, flag, input] if flag == "--json" => {
                call(&ctx, &registry(), name, input, preview)
            }
            _ => Err(usage()),
        })
        .and_then(|value| emit(format_args!("{}", json!({"success":true,"result":value}))))
    } else {
        ctx.and_then(|c| dispatch(c, command))
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            let exit_code = if e.code == "USAGE" { 2 } else { 1 };
            if e.code == "OUTPUT_IO" {
                let _ = writeln!(
                    io::stderr(),
                    "{}",
                    json!({"event":"failure","status":"OUTPUT_IO"})
                );
            } else if json_error {
                let e = if audit { e.redacted() } else { e };
                let _ = emit(format_args!("{}", json!({"success":false,"error":e})));
            } else if audit {
                let _ = writeln!(
                    io::stderr(),
                    "{}",
                    json!({"event":"failure","status":e.code})
                );
            } else {
                let _ = writeln!(io::stderr(), "{e}");
            }
            ExitCode::from(exit_code)
        }
    }
}
