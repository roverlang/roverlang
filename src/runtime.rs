//! Lua is an adapter. Every host operation goes through the registry, including
//! callbacks reached inside a protected call or a coroutine.
use crate::{Context, Failure, Operation, Result};
use mlua::{
    Function, Lua, LuaOptions, MultiValue, StdLib, Table, Value as LuaValue, chunk::ChunkMode,
};
use serde_json::Value;
use std::rc::Rc;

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
fn from_lua(v: LuaValue, marker: &Table, stack: &mut Vec<Table>) -> Result<Value> {
    let invalid = || Failure::invalid("Expected a portable JSON value");
    match v {
        LuaValue::Boolean(b) => Ok(b.into()),
        LuaValue::Integer(i) => Ok(i.into()),
        LuaValue::Number(n) if n.is_finite() => Ok(n.into()),
        LuaValue::String(s) => Ok(s.to_str().map_err(|_| invalid())?.to_string().into()),
        LuaValue::Table(t) => {
            if stack.len() >= 64 || stack.contains(&t) {
                return Err(Failure::invalid("Cyclic or too deeply nested table"));
            }
            stack.push(t.clone());
            let mut array = std::collections::BTreeMap::new();
            let mut map = serde_json::Map::new();
            for pair in t.pairs::<LuaValue, LuaValue>() {
                let (key, child) = pair.map_err(|_| invalid())?;
                let value = from_lua(child, marker, stack)?;
                match key {
                    LuaValue::Integer(i) if i >= 1 => {
                        array.insert(i, value);
                    }
                    LuaValue::String(s) => {
                        map.insert(s.to_str().map_err(|_| invalid())?.to_string(), value);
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

fn install(lua: &Lua, ctx: Rc<Context>, ops: Vec<Operation>) -> mlua::Result<()> {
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
    for op in ops {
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
            let args = values
                .into_iter()
                .map(|v| from_lua(v, &marker, &mut vec![]))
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

/// Compile text in a fresh VM. In check mode no callback is installed and no
/// top-level code runs, even if the caller has supplied grants.
pub fn execute(
    ctx: Context,
    ops: Vec<Operation>,
    source: Vec<u8>,
    name: &str,
    run: bool,
) -> Result<()> {
    let runtime = |e: mlua::Error| Failure::new("LUA_RUNTIME", e.to_string()).in_op("run");
    let libs = StdLib::TABLE | StdLib::STRING | StdLib::MATH | StdLib::UTF8 | StdLib::COROUTINE;
    let lua = Lua::new_with(libs, LuaOptions::default()).map_err(runtime)?;
    for key in ["dofile", "loadfile", "load"] {
        lua.globals().set(key, LuaValue::Nil).map_err(runtime)?;
    }
    let script = lua
        .load(source)
        .set_name(format!("@{name}"))
        .set_mode(ChunkMode::Text)
        .into_function()
        .map_err(|e| {
            Failure::new("LUA_SYNTAX", e.to_string())
                .at(name)
                .in_op("check")
        })?;
    if run {
        install(&lua, Rc::new(ctx), ops).map_err(runtime)?;
        script.call::<()>(()).map_err(runtime)?;
    }
    Ok(())
}
