//! Text operations share the registry's portable values. Keep parsing separate
//! from file access so configuration text never carries an implicit read grant.
mod clock;
mod csv;
mod documents;
mod strings;

use super::{
    Empty, PURE,
    data::{JsonValue, Text},
};
use crate::{Context, Failure, Operation, Result, registry::define};
use serde_json::json;

const MAX_BYTES: usize = crate::limits::DATA;
const MAX_ITEMS: usize = 100_000;

fn limit() -> Failure {
    Failure::new(
        "LIMIT_EXCEEDED",
        "Data operation exceeds its resource limit",
    )
}
fn check_size(size: usize) -> Result<()> {
    if size > MAX_BYTES {
        return Err(limit());
    }
    Ok(())
}

pub(super) fn operations() -> Vec<Operation> {
    vec![
        define(
            "csv.decode",
            "Parse rectangular CSV into rows of strings, including any header",
            &["text"],
            PURE,
            &["INVALID_CSV", "LIMIT_EXCEEDED"],
            json!({"text":"name,count\nRover,2\n"}),
            csv::decode,
        ),
        define(
            "csv.encode",
            "Encode rectangular rows of strings with LF record endings",
            &["rows"],
            PURE,
            &["INVALID_CSV", "LIMIT_EXCEEDED"],
            json!({"rows":[["name","count"],["Rover","2"]]}),
            csv::encode,
        ),
        define(
            "yaml.decode",
            "Read one YAML document with unique string keys",
            &["text"],
            PURE,
            &["INVALID_YAML", "UNREPRESENTABLE", "LIMIT_EXCEEDED"],
            json!({"text":"name: Rover\nactive: true"}),
            documents::yaml_decode,
        ),
        define(
            "yaml.encode",
            "Write portable data as deterministic flow-style YAML",
            &["value"],
            PURE,
            &["UNREPRESENTABLE", "LIMIT_EXCEEDED"],
            json!({"value":{"name":"Rover"}}),
            documents::yaml_encode,
        ),
        define(
            "toml.decode",
            "Read TOML tables without native datetimes or nonfinite numbers",
            &["text"],
            PURE,
            &["INVALID_TOML", "UNREPRESENTABLE", "LIMIT_EXCEEDED"],
            json!({"text":"name = \"Rover\""}),
            documents::toml_decode,
        ),
        define(
            "toml.encode",
            "Write a TOML document from a null-free object",
            &["value"],
            PURE,
            &["UNREPRESENTABLE", "LIMIT_EXCEEDED"],
            json!({"value":{"name":"Rover"}}),
            documents::toml_encode,
        ),
        define(
            "regex.is_match",
            "Test for a Unicode regular expression match",
            &["pattern", "text"],
            PURE,
            &["INVALID_REGEX", "LIMIT_EXCEEDED"],
            json!({"pattern":"^a","text":"abc"}),
            strings::is_match,
        ),
        define(
            "regex.find_all",
            "Collect nonoverlapping full matches in order",
            &["pattern", "text"],
            PURE,
            &["INVALID_REGEX", "LIMIT_EXCEEDED"],
            json!({"pattern":"[0-9]+","text":"v1.2"}),
            strings::find_all,
        ),
        define(
            "regex.replace",
            "Replace all matches with literal text, including dollar signs",
            &["pattern", "text", "replacement"],
            PURE,
            &["INVALID_REGEX", "LIMIT_EXCEEDED"],
            json!({"pattern":"[0-9]+","text":"id=42","replacement":"?"}),
            strings::replace,
        ),
        define(
            "encoding.encode",
            "Encode UTF-8 text as base64 or hex",
            &["text", "format"],
            PURE,
            &["LIMIT_EXCEEDED"],
            json!({"text":"abc","format":"base64"}),
            strings::encode,
        ),
        define(
            "encoding.decode",
            "Decode base64 or hex into strict UTF-8 text",
            &["text", "format"],
            PURE,
            &["INVALID_ENCODING", "INVALID_UTF8", "LIMIT_EXCEEDED"],
            json!({"text":"YWJj","format":"base64"}),
            strings::decode,
        ),
        define(
            "time.parse",
            "Convert an RFC 3339 timestamp to Unix milliseconds",
            &["text"],
            PURE,
            &["INVALID_TIME"],
            json!({"text":"1970-01-01T00:00:00Z"}),
            clock::parse,
        ),
        define(
            "time.format",
            "Format Unix milliseconds as RFC 3339 in UTC",
            &["milliseconds"],
            PURE,
            &["INVALID_TIME"],
            json!({"milliseconds":0}),
            clock::format,
        ),
        define(
            "time.now",
            "Read current Unix milliseconds from the wall clock",
            &[],
            (&[], "read clock"),
            &[],
            json!({}),
            clock::now,
        ),
    ]
}
