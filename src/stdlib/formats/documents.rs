//! Parse into the same signed, finite data model on every adapter. Reject
//! information that cannot survive a round trip instead of coercing it to text.
use super::{Context, Failure, JsonValue, MAX_ITEMS, Result, Text, check_size, limit};
use serde_json::{Map, Value};
use yaml_rust2::{
    parser::{Event, Parser},
    scanner::TScalarStyle,
};

fn unsupported() -> Failure {
    Failure::new(
        "UNREPRESENTABLE",
        "Value is outside the portable document subset",
    )
}
fn invalid_yaml() -> Failure {
    Failure::new(
        "INVALID_YAML",
        "Expected one well-formed YAML document with unique keys",
    )
}

/// Budget nodes before descending. In particular, do not expand aliases into
/// repeated subtrees or allow duplicate keys to overwrite earlier values.
struct Budget(usize);
impl Budget {
    fn visit(&mut self, depth: usize) -> Result<()> {
        self.0 += 1;
        if depth > 64 || self.0 > MAX_ITEMS {
            return Err(limit());
        }
        Ok(())
    }
}

fn scalar(text: String, style: TScalarStyle) -> Result<Value> {
    if style != TScalarStyle::Plain {
        return Ok(Value::String(text));
    }
    match text.as_str() {
        "" | "~" | "null" | "Null" | "NULL" => return Ok(Value::Null),
        "true" | "True" | "TRUE" => return Ok(true.into()),
        "false" | "False" | "FALSE" => return Ok(false.into()),
        _ => {}
    }
    let digits = text.trim_start_matches(['+', '-']);
    if matches!(digits.to_ascii_lowercase().as_str(), ".inf" | ".nan") {
        return Err(unsupported());
    }
    for (prefix, radix) in [("0x", 16), ("0o", 8)] {
        if let Some(number) = text.strip_prefix(prefix)
            && !number.is_empty()
            && number.chars().all(|c| c.is_digit(radix))
        {
            return i64::from_str_radix(number, radix)
                .map(Value::from)
                .map_err(|_| unsupported());
        }
    }
    // Never let an overflowing decimal integer fall through to a rounded f64.
    let decimal = text.strip_prefix(['+', '-']).unwrap_or(&text);
    if !decimal.is_empty() && decimal.bytes().all(|c| c.is_ascii_digit()) {
        return text
            .parse::<i64>()
            .map(Value::from)
            .map_err(|_| unsupported());
    }
    if text.contains(['.', 'e', 'E'])
        && let Ok(n) = text.parse::<f64>()
    {
        return serde_json::Number::from_f64(n)
            .map(Value::Number)
            .ok_or_else(unsupported);
    }
    Ok(Value::String(text))
}

type Reader<'a> = Parser<std::str::Chars<'a>>;
fn next(reader: &mut Reader<'_>) -> Result<Event> {
    reader
        .next_token()
        .map(|(event, _)| event)
        .map_err(|_| invalid_yaml())
}

fn node(reader: &mut Reader<'_>, event: Event, depth: usize, budget: &mut Budget) -> Result<Value> {
    budget.visit(depth)?;
    match event {
        Event::Scalar(s, style, 0, None) => scalar(s, style),
        Event::SequenceStart(0, None) => {
            let mut array = Vec::new();
            loop {
                let item = next(reader)?;
                if item == Event::SequenceEnd {
                    break;
                }
                array.push(node(reader, item, depth + 1, budget)?);
            }
            Ok(Value::Array(array))
        }
        Event::MappingStart(0, None) => {
            let mut map = Map::new();
            loop {
                let key = next(reader)?;
                if key == Event::MappingEnd {
                    break;
                }
                let Event::Scalar(s, style, 0, None) = key else {
                    return Err(unsupported());
                };
                let Value::String(name) = scalar(s, style)? else {
                    return Err(unsupported());
                };
                if map.contains_key(&name) {
                    return Err(invalid_yaml());
                }
                let value = next(reader)?;
                map.insert(name, node(reader, value, depth + 1, budget)?);
            }
            Ok(Value::Object(map))
        }
        Event::Alias(_)
        | Event::Scalar(..)
        | Event::MappingStart(..)
        | Event::SequenceStart(..) => Err(unsupported()),
        _ => Err(invalid_yaml()),
    }
}

fn yaml(text: &str) -> Result<Value> {
    check_size(text.len())?;
    if text.contains('\0') {
        return Err(invalid_yaml());
    }
    let mut reader = Parser::new_from_str(text);
    if next(&mut reader)? != Event::StreamStart || next(&mut reader)? != Event::DocumentStart {
        return Err(invalid_yaml());
    }
    let first = next(&mut reader)?;
    let value = node(&mut reader, first, 0, &mut Budget(0))?;
    if next(&mut reader)? != Event::DocumentEnd || next(&mut reader)? != Event::StreamEnd {
        return Err(invalid_yaml());
    }
    Ok(value)
}

pub(super) fn yaml_decode(_: &Context, arg: Text) -> Result<Value> {
    yaml(&arg.text)
}
pub(super) fn yaml_encode(_: &Context, arg: JsonValue) -> Result<String> {
    // JSON flow syntax is YAML 1.2. Quoting every string prevents values
    // such as "true" and numeric-looking keys changing type on a later read.
    let output = arg.value.to_string();
    verify(output, arg.value, yaml)
}

fn portable(value: toml::Value, depth: usize, budget: &mut Budget) -> Result<Value> {
    budget.visit(depth)?;
    Ok(match value {
        toml::Value::Datetime(_) => return Err(unsupported()),
        toml::Value::Float(f) if !f.is_finite() => return Err(unsupported()),
        toml::Value::Float(f) => f.into(),
        toml::Value::Integer(i) => i.into(),
        toml::Value::Boolean(b) => b.into(),
        toml::Value::String(s) => s.into(),
        toml::Value::Array(a) => Value::Array(
            a.into_iter()
                .map(|v| portable(v, depth + 1, budget))
                .collect::<Result<_>>()?,
        ),
        toml::Value::Table(t) => Value::Object(
            t.into_iter()
                .map(|(k, v)| Ok((k, portable(v, depth + 1, budget)?)))
                .collect::<Result<_>>()?,
        ),
    })
}

fn table(text: &str) -> Result<Value> {
    check_size(text.len())?;
    let t = text
        .parse::<toml::Table>()
        .map_err(|_| Failure::new("INVALID_TOML", "Expected a valid TOML document"))?;
    portable(toml::Value::Table(t), 0, &mut Budget(0))
}

pub(super) fn toml_decode(_: &Context, arg: Text) -> Result<Value> {
    table(&arg.text)
}
pub(super) fn toml_encode(_: &Context, arg: JsonValue) -> Result<String> {
    if !arg.value.is_object() {
        return Err(unsupported());
    }
    let output = toml::to_string(&arg.value).map_err(|_| unsupported())?;
    verify(output, arg.value, table)
}

/// Some TOML serializers omit null fields. Verify the actual representation
/// through our decoder so no adapter can report success after losing data.
fn verify(output: String, expected: Value, read: fn(&str) -> Result<Value>) -> Result<String> {
    match read(&output) {
        Ok(actual) if actual == expected => Ok(output),
        Err(e) if e.code == "LIMIT_EXCEEDED" => Err(e),
        _ => Err(unsupported()),
    }
}
