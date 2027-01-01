//! Shared execution contract. Adapters only translate values and render outcomes.
/// Shared cross-adapter budgets. Native parsers also apply domain-specific caps.
pub mod limits {
    pub const DATA: usize = 8 * 1024 * 1024;
    pub const FRAME: usize = 2 * DATA;
    pub const NODES: usize = 200_000;
    pub const DEPTH: usize = 64;
}
pub mod mcp;
mod permissions;
mod preflight;
mod registry;
pub mod runtime;
mod stdlib;

pub use permissions::Context;
pub use registry::{Operation, registry};

use serde::Serialize;

pub type Result<T> = std::result::Result<T, Failure>;

/// A portable diagnostic. Resource errors include only the caller's spelling
/// of the path, never a resolved path, OS error string or file contents.
#[derive(Debug, Clone, Serialize)]
pub struct Failure {
    pub code: &'static str,
    pub message: String,
    pub operation: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub path: Option<Box<str>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub field: Option<String>,
    pub retryable: bool,
    #[serde(flatten, skip_serializing_if = "Option::is_none")]
    location: Option<Box<Location>>,
}

#[derive(Debug, Clone, Serialize)]
struct Location {
    line: usize,
    suggestion: String,
}

impl Failure {
    pub fn new(code: &'static str, message: impl Into<String>) -> Self {
        Self {
            code,
            message: message.into(),
            operation: String::new(),
            path: None,
            field: None,
            // A busy transaction failed before commit. Transport failures
            // and interrupted remote mutations have ambiguous outcomes.
            retryable: code == "DB_BUSY",
            location: None,
        }
    }
    pub(crate) fn located(mut self, line: usize, suggestion: String) -> Self {
        self.location = Some(Box::new(Location { line, suggestion }));
        self
    }
    /// Rebuild from safe metadata. Paths, field names, VM messages and
    /// suggestions may contain script text or data from a remote service.
    pub fn redacted(self) -> Self {
        let operation = if matches!(
            self.operation.as_str(),
            "run" | "check" | "cli" | "api" | "mcp"
        ) || registry::known(&self.operation)
        {
            self.operation.as_str()
        } else {
            "cli"
        };
        Self::new(self.code, "Details withheld in audit mode").in_op(operation)
    }
    pub fn invalid(message: impl Into<String>) -> Self {
        Self::new("INVALID_ARGUMENT", message)
    }
    pub fn at(mut self, path: &str) -> Self {
        self.path = Some(path.into());
        self
    }
    pub fn in_op(mut self, name: &str) -> Self {
        self.operation = name.into();
        self
    }
    fn denied() -> Self {
        Self::new("PERMISSION_DENIED", "Access denied")
    }
}

impl std::fmt::Display for Failure {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{} [{}] {}", self.operation, self.code, self.message)?;
        if let Some(path) = &self.path {
            write!(f, " ({path})")?;
        }
        if let Some(loc) = &self.location {
            write!(f, " line {}. {}", loc.line, loc.suggestion)?;
        }
        Ok(())
    }
}

/// Reject integer literals outside Lua's signed range before serde_json can
/// reinterpret them as floats. Skip quoted strings, including escaped quotes.
/// The JSON parser remains responsible for validating the complete grammar.
pub fn parse_json(text: &str) -> Result<serde_json::Value> {
    let bytes = text.as_bytes();
    // Check decoded keys before Value collapses duplicate fields. Only
    // object frames need a set. Serde still validates the full grammar.
    let mut objects = Vec::<std::collections::BTreeSet<String>>::new();
    // A compact array fits millions of elements in one transport frame.
    // Charge values before serde allocates the tree. Keys are not value
    // nodes, but cap the duplicate-key index even for malformed objects.
    let mut nodes = 0;
    let mut keys_seen = 0;
    let mut i = 0;
    while i < bytes.len() {
        if matches!(
            bytes[i],
            b'{' | b'[' | b'-' | b'0'..=b'9' | b't' | b'f' | b'n'
        ) {
            nodes += 1;
        }
        match bytes[i] {
            b'{' => {
                if objects.len() >= 128 {
                    return Err(Failure::new("INVALID_JSON", "Excessive nesting"));
                }
                objects.push(Default::default());
                i += 1;
            }
            b'}' => {
                objects.pop();
                i += 1;
            }
            b'"' => {
                let start = i;
                i += 1;
                while i < bytes.len() && bytes[i] != b'"' {
                    if bytes[i] == b'\\' {
                        i += 1;
                    }
                    i += 1;
                }
                i += 1;
                if text
                    .get(i..)
                    .is_some_and(|tail| tail.trim_start().starts_with(':'))
                {
                    keys_seen += 1;
                    if let Some(keys) = objects.last_mut()
                        && let Ok(key) = serde_json::from_str::<String>(&text[start..i])
                        && !keys.insert(key)
                    {
                        return Err(Failure::new("INVALID_JSON", "Duplicate object key"));
                    }
                } else {
                    nodes += 1;
                }
            }
            b'-' | b'0'..=b'9' => {
                let start = i;
                while i < bytes.len()
                    && matches!(bytes[i], b'0'..=b'9' | b'.' | b'e' | b'E' | b'-' | b'+')
                {
                    i += 1;
                }
                let number = &text[start..i];
                if !number.contains(['.', 'e', 'E']) && number.parse::<i64>().is_err() {
                    return Err(Failure::invalid("Expected a signed 64-bit integer"));
                }
            }
            _ => i += 1,
        }
        if nodes > limits::NODES || keys_seen > limits::NODES {
            return Err(Failure::new("LIMIT_EXCEEDED", "JSON exceeds 200000 values"));
        }
    }
    serde_json::from_str(text).map_err(|_| Failure::new("INVALID_JSON", "Malformed JSON"))
}
