//! Lua is an adapter. Every host operation goes through the registry, including
//! callbacks reached inside a protected call or a coroutine.
use crate::{Context, Failure, Operation, Result};
use mlua::{
    Function, Lua, LuaOptions, MultiValue, StdLib, Table, Value as LuaValue, chunk::ChunkMode,
};
use serde_json::Value;
use std::{
    cell::{Cell, RefCell},
    io::Write,
    rc::Rc,
    time::{Duration, Instant},
};

fn limit() -> Failure {
    Failure::new("LIMIT_EXCEEDED", "Lua resource budget exhausted").in_op("run")
}

/// Shared Lua tables can represent exponentially larger trees once aliases
/// are expanded. Charge each visit and key before copying any string to Rust.
struct Conversion {
    nodes: usize,
    bytes: usize,
}

impl Conversion {
    fn text(&mut self, value: mlua::LuaString) -> Result<String> {
        self.bytes = self
            .bytes
            .checked_sub(value.as_bytes().len())
            .ok_or_else(limit)?;
        Ok(value
            .to_str()
            .map_err(|_| Failure::invalid("Expected UTF-8"))?
            .to_string())
    }
}

/// A caught hook error must not restore authority to call the host. A sticky
/// flag also prevents a protected call from reporting success on exhaustion.
#[derive(Default)]
struct Budget {
    spent: Cell<bool>,
    ticks: Cell<u32>,
    calls: Cell<u32>,
    output: Cell<usize>,
}

impl Budget {
    fn check(&self, exceeded: bool) -> mlua::Result<()> {
        if exceeded || self.spent.get() {
            self.spent.set(true);
            return Err(mlua::Error::runtime("Lua resource budget exhausted"));
        }
        Ok(())
    }
}

/// Use a private marker so an empty array can round-trip without changing
/// ordinary empty tables (objects). JSON null must survive assignment to a key.
fn to_lua(lua: &Lua, value: Value) -> mlua::Result<LuaValue> {
    Ok(match value {
        Value::Null => LuaValue::NULL,
        Value::Bool(v) => LuaValue::Boolean(v),
        Value::String(s) => LuaValue::String(lua.create_string(s)?),
        Value::Number(n) => {
            if let Some(i) = n.as_i64() {
                LuaValue::Integer(i)
            } else if n.is_f64() {
                LuaValue::Number(n.as_f64().unwrap())
            } else {
                return Err(mlua::Error::runtime("Integer out of range"));
            }
        }
        Value::Object(o) => {
            let t = lua.create_table()?;
            for (k, v) in o {
                t.raw_set(k, to_lua(lua, v)?)?;
            }
            LuaValue::Table(t)
        }
        Value::Array(a) => {
            let t = lua.create_table()?;
            t.set_metatable(Some(lua.named_registry_value("array")?))?;
            for (i, v) in a.into_iter().enumerate() {
                t.raw_set(i + 1, to_lua(lua, v)?)?;
            }
            LuaValue::Table(t)
        }
    })
}

/// Inspect raw entries rather than trusting Lua's length operator for sparse
/// tables. Track ancestors only, so shared but acyclic children remain legal.
fn from_lua(
    v: LuaValue,
    marker: &Table,
    stack: &mut Vec<Table>,
    budget: &mut Conversion,
) -> Result<Value> {
    budget.nodes = budget.nodes.checked_sub(1).ok_or_else(limit)?;
    let invalid = || Failure::invalid("Expected a portable JSON value");
    match v {
        LuaValue::Boolean(b) => Ok(b.into()),
        LuaValue::Integer(i) => Ok(i.into()),
        LuaValue::Number(n) if n.is_finite() => Ok(n.into()),
        LuaValue::String(s) => Ok(budget.text(s)?.into()),
        LuaValue::Table(t) => {
            if stack.len() >= crate::limits::DEPTH || stack.contains(&t) {
                return Err(Failure::invalid("Cyclic or too deeply nested table"));
            }
            stack.push(t.clone());
            let mut array = std::collections::BTreeMap::new();
            let mut map = serde_json::Map::new();
            for pair in t.pairs::<LuaValue, LuaValue>() {
                let (key, child) = pair.map_err(|_| invalid())?;
                let value = from_lua(child, marker, stack, budget)?;
                match key {
                    LuaValue::Integer(i) if i >= 1 => {
                        array.insert(i, value);
                    }
                    LuaValue::String(s) => {
                        map.insert(budget.text(s)?, value);
                    }
                    _ => return Err(invalid()),
                }
            }
            stack.pop();
            if !array.is_empty() || t.metatable().as_ref() == Some(marker) {
                if !map.is_empty() || array.keys().copied().ne(1..=array.len() as i64) {
                    return Err(Failure::invalid(
                        "Expected dense array or string-keyed object",
                    ));
                }
                Ok(Value::Array(array.into_values().collect()))
            } else {
                Ok(Value::Object(map))
            }
        }
        v if v.is_null() => Ok(Value::Null),
        _ => Err(invalid()),
    }
}

fn install(
    lua: &Lua,
    ctx: Rc<Context>,
    ops: Vec<Operation>,
    budget: Rc<Budget>,
    machine: bool,
) -> mlua::Result<()> {
    let marker = lua.create_table()?;
    marker.set("__metatable", false)?;
    lua.set_named_registry_value("array", marker.clone())?;
    // Raise an actual table in Lua so pcall preserves machine-readable fields.
    // Capture error locally before user code can reassign the global.
    let wrap: Function = lua
        .load(
            r#"
        local raise, meta = error, setmetatable
        return function(call)
            return function(...)
                local value, err = call(...)
                if err then
                    raise(meta(err, {__tostring=function(e)
                        return e.operation .. " [" .. e.code .. "] " .. e.message ..
                               (e.path and (" (" .. e.path .. ")") or "")
                    end}), 0)
                end
                return value
            end
        end
    "#,
        )
        .eval()?;
    let globals = lua.globals();
    let audit = ctx.call.audit;
    let output = budget.clone();
    let tostring: Function = globals.get("tostring")?;
    globals.set(
        "print",
        lua.create_function(move |_, args: MultiValue| {
            // Charge before publishing a line and never hold the stdout lock
            // while invoking an arbitrary Lua __tostring metamethod.
            let mut line = Vec::new();
            for (i, arg) in args.into_iter().enumerate() {
                let text: mlua::LuaString = tostring.call(arg)?;
                let bytes = text.as_bytes();
                output.check(
                    output.output.get() + line.len() + bytes.len() + usize::from(i > 0) + 1
                        > crate::limits::DATA,
                )?;
                if i > 0 {
                    line.push(b'\t');
                }
                line.extend_from_slice(&bytes);
            }
            line.push(b'\n');
            output.check(output.output.get() + line.len() > crate::limits::DATA)?;
            output.output.set(output.output.get() + line.len());
            // Structured runs reserve stdout for one final envelope. Audit
            // stderr is metadata-only, so suppress print in that combination.
            if machine {
                if audit {
                    return Ok(());
                }
                return std::io::stderr()
                    .lock()
                    .write_all(&line)
                    .map_err(mlua::Error::external);
            }
            std::io::stdout()
                .lock()
                .write_all(&line)
                .map_err(mlua::Error::external)
        })?,
    )?;
    for op in ops {
        let budget = budget.clone();
        let (module, name) = op.name.split_once('.').unwrap();
        let table = match globals.get::<Option<Table>>(module)? {
            Some(t) => t,
            None => {
                let t = lua.create_table()?;
                globals.set(module, t.clone())?;
                t
            }
        };
        let ctx = ctx.clone();
        let marker = marker.clone();
        let call = lua.create_function(move |lua, values: MultiValue| {
            budget.check(budget.calls.get() >= 10_000 || ctx.checkpoint().is_err())?;
            budget.calls.set(budget.calls.get() + 1);
            let mut conversion = Conversion {
                nodes: crate::limits::NODES,
                bytes: crate::limits::FRAME,
            };
            let args = values
                .into_iter()
                .map(|v| from_lua(v, &marker, &mut vec![], &mut conversion))
                .collect::<Result<Vec<_>>>();
            match args
                .and_then(|v| op.positional(v))
                .and_then(|a| op.invoke(&ctx, a))
            {
                Ok(result) => Ok((to_lua(lua, result)?, LuaValue::Nil)),
                Err(e) => Ok((
                    LuaValue::Nil,
                    to_lua(lua, serde_json::json!(e.in_op(op.name)))?,
                )),
            }
        })?;
        table.set(name, wrap.call::<Function>(call)?)?;
    }
    let json: Table = globals
        .get::<Option<Table>>("json")?
        .unwrap_or(lua.create_table()?);
    json.set("null", LuaValue::NULL)?;
    json.set(
        "array",
        lua.create_function(|lua, ()| to_lua(lua, Value::Array(vec![])))?,
    )?;
    globals.set("json", json)?;
    Ok(())
}

/// Per-script data. None selects legacy text output. JSON null still
/// requests a structured result and therefore differs from None.
#[derive(Default)]
pub struct Invocation<'a> {
    pub args: &'a [String],
    pub input: Option<Value>,
}

/// Compile text in a fresh VM. In check mode no callback is installed and no
/// top-level code runs, even if the caller has supplied grants.
pub fn execute(
    mut ctx: Context,
    ops: Vec<Operation>,
    source: Vec<u8>,
    name: &str,
    run: bool,
    invocation: Invocation<'_>,
) -> Result<Value> {
    if source.len() > crate::limits::DATA {
        return Err(limit());
    }
    let end = Instant::now() + Duration::from_secs(60);
    ctx.call.deadline = Some(end);
    let budget = Rc::new(Budget::default());
    // A drive letter may contain a colon. Only accept a numeric Lua line
    // component, and never echo the VM message in a suggested repair.
    let diagnostic = |code, message: String, hint: &str| {
        let line = message
            .lines()
            .flat_map(|s| s.split(':').skip(1))
            .find_map(|s| s.parse::<usize>().ok());
        let err = Failure::new(code, message);
        match line {
            Some(n) => err.located(n, hint.into()),
            None => err,
        }
    };
    let runtime = |e: mlua::Error| {
        if budget.spent.get() || Instant::now() >= end || matches!(e, mlua::Error::MemoryError(_)) {
            limit()
        } else {
            let message = e.to_string();
            // The VM identifies the field, but cannot tell us which local
            // hid a module. Offer a conditional hint without copying script
            // text, file names or other user data into the repair suggestion.
            let hint = if message
                .lines()
                .next()
                .is_some_and(|line| line.ends_with("attempt to call a nil value (field 'join')"))
            {
                "For path.join, check whether a local or loop variable named path hides the module. Rename it to relative_path."
            } else {
                "Inspect this call and its input. Run roverlang check before retrying."
            };
            diagnostic("LUA_RUNTIME", message, hint).in_op("run")
        }
    };
    let libs = StdLib::TABLE | StdLib::STRING | StdLib::MATH | StdLib::UTF8 | StdLib::COROUTINE;
    let lua = Lua::new_with(libs, LuaOptions::default()).map_err(runtime)?;
    lua.set_memory_limit(64 * 1024 * 1024).map_err(runtime)?;
    for key in ["dofile", "loadfile", "load", "warn"] {
        lua.globals().set(key, LuaValue::Nil).map_err(runtime)?;
    }
    let script = lua
        .load(source.as_slice())
        .set_name(format!("@{name}"))
        .set_mode(ChunkMode::Text)
        .into_function()
        .map_err(|e| {
            diagnostic(
                "LUA_SYNTAX",
                e.to_string(),
                "Check delimiters and Lua syntax near this line.",
            )
            .at(name)
            .in_op("check")
        })?;
    if !run {
        if let Ok(text) = std::str::from_utf8(&source) {
            let warnings = crate::preflight::check(text, name, &ops, lua.globals())?;
            if !warnings.is_empty() {
                return Ok(Value::Array(warnings));
            }
        }
        return Ok(Value::Null);
    }
    let result = Rc::new(RefCell::new(None));
    let machine = invocation.input.is_some();
    {
        install(&lua, Rc::new(ctx), ops, budget.clone(), machine).map_err(runtime)?;
        let args = lua
            .create_sequence_from(invocation.args.iter().map(String::as_str))
            .map_err(runtime)?;
        args.set(0, name).map_err(runtime)?;
        lua.globals().set("arg", args).map_err(runtime)?;
        if let Some(input) = invocation.input {
            let api = lua.create_table().map_err(runtime)?;
            let input = to_lua(&lua, input).map_err(runtime)?;
            api.set(
                "input",
                lua.create_function(move |_, ()| Ok(input.clone()))
                    .map_err(runtime)?,
            )
            .map_err(runtime)?;
            let pending = result.clone();
            // Snapshot at result time. Nothing is published until the script
            // returns successfully, including the final budget check.
            api.set(
                "result",
                lua.create_function(move |lua, v: LuaValue| {
                    if pending.borrow().is_some() {
                        return Err(mlua::Error::runtime("Result already set"));
                    }
                    let mut conversion = Conversion {
                        nodes: crate::limits::NODES,
                        bytes: crate::limits::FRAME,
                    };
                    let value = from_lua(
                        v,
                        &lua.named_registry_value("array")?,
                        &mut vec![],
                        &mut conversion,
                    )
                    .map_err(|_| mlua::Error::runtime("Invalid workflow result"))?;
                    *pending.borrow_mut() = Some(value);
                    Ok(())
                })
                .map_err(runtime)?,
            )
            .map_err(runtime)?;
            lua.globals().set("rover", api).map_err(runtime)?;
        }
        let fuel = budget.clone();
        lua.set_global_hook(
            mlua::HookTriggers::new().every_nth_instruction(1000),
            move |_, _| {
                fuel.ticks.set(fuel.ticks.get().saturating_add(1));
                fuel.check(fuel.ticks.get() >= 10_000 || Instant::now() >= end)?;
                Ok(mlua::VmState::Continue)
            },
        )
        .map_err(runtime)?;
        script.call::<()>(()).map_err(runtime)?;
        if budget.spent.get() || Instant::now() >= end {
            return Err(limit());
        }
    }
    if machine {
        result
            .borrow_mut()
            .take()
            .ok_or_else(|| Failure::new("MISSING_RESULT", "Call rover.result once").in_op("run"))
    } else {
        Ok(Value::Null)
    }
}
