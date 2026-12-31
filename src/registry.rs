//! Descriptors drive discovery, argument order and invocation in every adapter.
use crate::{Context, Failure, Result, stdlib};
use schemars::JsonSchema;
use serde::{Serialize, de::DeserializeOwned};
use serde_json::{Value, json};
use std::collections::BTreeSet;

type Handler = dyn Fn(&Context, Value) -> Result<Value> + Send + Sync;

/// The serialized view is the agent discovery document. A function pointer
/// stays inside the process and can never be supplied by an external caller.
#[derive(Serialize)]
pub struct Operation {
    pub name: &'static str,
    pub description: &'static str,
    pub parameters: &'static [&'static str],
    pub permissions: &'static [&'static str],
    pub effects: &'static str,
    pub errors: Vec<&'static str>,
    pub example: Value,
    pub input_schema: Value,
    pub output_schema: Value,
    #[serde(skip)]
    handler: Box<Handler>,
}

/// The argument type drives both schema generation and decoding. Keep positional
/// order explicit because JSON object property order carries no meaning.
pub(crate) fn define<
    A: DeserializeOwned + JsonSchema + 'static,
    R: Serialize + JsonSchema + 'static,
>(
    name: &'static str,
    description: &'static str,
    parameters: &'static [&'static str],
    policy: (&'static [&'static str], &'static str),
    errors: &'static [&'static str],
    example: Value,
    run: fn(&Context, A) -> Result<R>,
) -> Operation {
    let (permissions, effects) = policy;
    let mut codes = vec!["INVALID_ARGUMENT"];
    if !permissions.is_empty() {
        codes.push("PERMISSION_DENIED");
    }
    codes.extend_from_slice(errors);
    Operation {
        name,
        description,
        parameters,
        permissions,
        effects,
        errors: codes,
        example,
        input_schema: json!(schemars::schema_for!(A)),
        output_schema: json!(schemars::schema_for!(R)),
        handler: Box::new(move |ctx, input| {
            // Serde also accepts positional arrays for some structs. Only
            // named objects are legal once an adapter reaches this boundary.
            if !input.is_object() {
                return Err(Failure::invalid("Expected an argument object"));
            }
            let args = serde_json::from_value(input)
                .map_err(|_| Failure::invalid("Arguments do not match the operation schema"))?;
            let result = run(ctx, args)?;
            serde_json::to_value(result)
                .map_err(|_| Failure::new("INTERNAL", "Result encoding failed"))
        }),
    }
}

/// Serde also accepts sequences for nested named structs. Follow the
/// generated object and array shapes before dispatch, including local refs.
fn shape(root: &Value, schema: &Value, input: &Value) -> Result<()> {
    let schema = schema["$ref"]
        .as_str()
        .and_then(|r| r.strip_prefix('#'))
        .and_then(|p| root.pointer(p))
        .unwrap_or(schema);
    if schema["type"] == "object" {
        let map = input
            .as_object()
            .ok_or_else(|| Failure::invalid("Expected a named object"))?;
        for (k, v) in map {
            shape(root, &schema["properties"][k], v)?;
        }
    } else if schema["type"] == "array"
        && let Some(items) = input.as_array()
    {
        for v in items {
            shape(root, &schema["items"], v)?;
        }
    }
    Ok(())
}

impl Operation {
    /// The common dispatch boundary associates even validation failures
    /// with the operation selected by the caller.
    pub fn invoke(&self, ctx: &Context, args: Value) -> Result<Value> {
        // Preview is closed by default. Each supported handler has a guard
        // immediately before its first mutation, after ordinary validation.
        let result = ctx
            .checkpoint()
            .and_then(|_| {
                if ctx.preview
                    && !matches!(self.name, "fs.write" | "fs.copy" | "fs.move" | "json.write")
                {
                    return Err(Failure::new(
                        "PREVIEW_UNSUPPORTED",
                        "No preview for this operation",
                    ));
                }
                shape(&self.input_schema, &self.input_schema, &args)?;
                (self.handler)(ctx, args)
            })
            .map_err(|e| e.in_op(self.name));
        if ctx.audit {
            // Only compile-time metadata belongs here. Even paths, option
            // names and result lengths can disclose caller-controlled data.
            use std::io::Write;
            let event = json!({"event":"operation","operation":self.name,
                "effects":self.effects,"dry_run":ctx.preview,
                "status":result.as_ref().map_or_else(|e| e.code, |_| "OK")});
            // Failure to emit telemetry must never encourage retrying a
            // mutation that already committed.
            let _ = writeln!(std::io::stderr().lock(), "{event}");
        }
        result
    }

    /// The CLI and Lua bind the same sequence of positional values to names.
    pub fn positional(&self, values: Vec<Value>) -> Result<Value> {
        if values.len() > self.parameters.len() {
            return Err(Failure::invalid("Too many arguments").in_op(self.name));
        }
        Ok(Value::Object(
            self.parameters
                .iter()
                .zip(values)
                .map(|(key, v)| (key.to_string(), v))
                .collect(),
        ))
    }
}

/// Construct a self-contained catalog for an invocation. Descriptor errors
/// are programmer errors and must fail even when listing APIs without running.
pub fn registry() -> Vec<Operation> {
    let ops = stdlib::operations();
    // A duplicate would shadow one binding in Lua while the CLI chose the
    // other. Reject inconsistent built-ins before installing any of them.
    let mut names = BTreeSet::new();
    for op in &ops {
        assert!(names.insert(op.name) && !op.effects.is_empty());
        let keys = &op.input_schema["properties"];
        assert_eq!(keys.as_object().map_or(0, |p| p.len()), op.parameters.len());
        assert!(op.parameters.iter().all(|key| keys.get(*key).is_some()));
    }
    ops
}
