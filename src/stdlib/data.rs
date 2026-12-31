//! Portable JSON values use signed 64-bit integers and finite IEEE doubles.
use super::{PathArg, fs};
use crate::{Context, Failure, Result};
use schemars::JsonSchema;
use serde::Deserialize;
use serde_json::Value;

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct JsonValue {
    pub(super) value: Value,
}
#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct Text {
    pub(super) text: String,
}
#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct WriteJson {
    path: String,
    value: Value,
    #[serde(default)]
    overwrite: bool,
}

/// Keep JSON documents reusable across Lua and structured callers.
fn portable(value: Value) -> Result<Value> {
    fn visit(v: &Value, depth: usize, left: &mut usize) -> Result<()> {
        if *left == 0 || (depth >= crate::limits::DEPTH && (v.is_array() || v.is_object())) {
            return Err(Failure::new(
                "LIMIT_EXCEEDED",
                "JSON exceeds portable depth or node budget",
            ));
        }
        *left -= 1;
        match v {
            Value::Object(m) => {
                for child in m.values() {
                    visit(child, depth + 1, left)?;
                }
            }
            Value::Array(a) => {
                for child in a {
                    visit(child, depth + 1, left)?;
                }
            }
            _ => (),
        }
        Ok(())
    }
    let mut left = crate::limits::NODES;
    visit(&value, 0, &mut left)?;
    Ok(value)
}

pub(super) fn encode(_: &Context, arg: JsonValue) -> Result<String> {
    Ok(portable(arg.value)?.to_string())
}
pub(super) fn decode(_: &Context, arg: Text) -> Result<Value> {
    portable(crate::parse_json(&arg.text)?)
}
/// Reuse the text reader so that parsing JSON cannot bypass read grants,
/// input limits or UTF-8 validation.
pub(super) fn read(ctx: &Context, arg: PathArg) -> Result<Value> {
    portable(crate::parse_json(&fs::read(ctx, arg)?)?)
}
pub(super) fn write(ctx: &Context, arg: WriteJson) -> Result<u64> {
    let text = portable(arg.value)?.to_string();
    if text.len() as u64 > fs::MAX_BYTES {
        return Err(Failure::new("LIMIT_EXCEEDED", "JSON file exceeds 8 MiB"));
    }
    fs::write(
        ctx,
        fs::WriteArgs {
            path: arg.path,
            text,
            overwrite: arg.overwrite,
        },
    )
}

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct Env {
    name: String,
}

/// Check the grant first. Only an authorized caller may distinguish an empty
/// variable from one which is absent.
pub(super) fn env(ctx: &Context, arg: Env) -> Result<Option<String>> {
    if arg.name.is_empty() || arg.name.contains(['=', '\0']) {
        return Err(Failure::invalid("Invalid variable name"));
    }
    if !ctx.grants.variables.contains(&arg.name) {
        return Err(Failure::denied());
    }
    std::env::var_os(arg.name)
        .map(|s| {
            s.into_string()
                .map_err(|_| Failure::new("INVALID_UTF8", "Expected UTF-8 environment value"))
        })
        .transpose()
}
