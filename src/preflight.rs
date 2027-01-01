//! Conservative checks after the Lua compiler has accepted the source. Never
//! evaluate an expression to infer its type. A local binding anywhere in the
//! chunk suppresses checks of that name, even outside its lexical scope.
use crate::{Failure, Operation, Result};
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Copy)]
struct Token<'a> {
    text: &'a str,
    line: usize,
    pattern_hint: bool,
}

/// Keep source slices, not copies of literals. Consume long strings and long
/// comments using Lua's exact bracket level, including embedded fake calls.
fn tokens(source: &str) -> Result<Vec<Token<'_>>> {
    let mut rest = source;
    let mut line = 1;
    let mut out = Vec::new();
    while !rest.is_empty() {
        let start = rest;
        let comment = rest.starts_with("--");
        if comment {
            rest = &rest[2..];
        }
        let level = rest
            .as_bytes()
            .iter()
            .skip(1)
            .take_while(|&&c| c == b'=')
            .count();
        let mut text = "";
        if rest.starts_with('[') && rest.as_bytes().get(level + 1) == Some(&b'[') {
            let close = format!("]{}]", "=".repeat(level));
            rest = rest[level + 2..]
                .split_once(&close)
                .map_or("", |(_, tail)| tail);
            if !comment {
                text = "<literal>";
            }
        } else if comment {
            rest = rest.trim_start_matches(|c| c != '\n' && c != '\r');
        } else if rest.starts_with(['\'', '"']) {
            let quote = rest.as_bytes()[0];
            let mut escaped = false;
            let mut end = rest.len();
            for (i, c) in rest.bytes().enumerate().skip(1) {
                if !escaped && c == quote {
                    end = i + 1;
                    break;
                }
                escaped = !escaped && c == b'\\';
            }
            rest = &rest[end..];
            text = "<literal>";
        } else {
            let first = rest.chars().next().unwrap();
            let n = if first.is_ascii_alphanumeric() || first == '_' {
                rest.bytes()
                    .take_while(|c| c.is_ascii_alphanumeric() || *c == b'_')
                    .count()
            } else if rest.starts_with("...") {
                3
            } else if ["==", "~=", "<=", ">=", ".."]
                .iter()
                .any(|s| rest.starts_with(s))
            {
                2
            } else {
                first.len_utf8()
            };
            if !first.is_ascii_whitespace() {
                text = &rest[..n];
            }
            rest = &rest[n..];
        }
        if !text.is_empty() {
            if out.len() >= crate::limits::NODES {
                return Err(
                    Failure::new("LIMIT_EXCEEDED", "Too many tokens for preflight").in_op("check"),
                );
            }
            // Inspect the original spelling, never evaluate escapes or echo
            // the pattern. A percent class is legal literal text in a regex.
            let pattern_hint = text == "<literal>"
                && start[..start.len() - rest.len()]
                    .as_bytes()
                    .windows(2)
                    .any(|pair| pair[0] == b'%' && b"aAdDsSwWxXlLuUpPcCzZ".contains(&pair[1]));
            out.push(Token {
                text,
                line,
                pattern_hint,
            });
        }
        let consumed = &start[..start.len() - rest.len()];
        line += consumed.bytes().filter(|&b| b == b'\n').count();
    }
    Ok(out)
}

fn identifier(s: &str) -> bool {
    s.starts_with(|c: char| c.is_ascii_alphabetic() || c == '_')
}

/// Count only top-level commas. A final call or vararg can return an unknown
/// number of values. Anonymous function bodies have statement-level commas.
fn arity(args: &[Token<'_>]) -> Option<usize> {
    let mut depth = 0;
    let mut count = 0;
    let mut prev = "";
    for token in args {
        match token.text {
            "function" | "..." => return None,
            ")" if depth == 0 => {
                return if prev == ")" {
                    None
                } else {
                    Some(count + usize::from(!prev.is_empty()))
                };
            }
            "(" | "{" | "[" => depth += 1,
            ")" | "}" | "]" => depth -= 1,
            "," if depth == 0 => count += 1,
            _ => {}
        }
        prev = token.text;
    }
    None
}

pub(crate) fn check(
    source: &str,
    path: &str,
    ops: &[Operation],
    globals: mlua::Table,
) -> Result<Vec<serde_json::Value>> {
    // A normal LF-only script can be inspected without copying the source.
    let normalized;
    let text = if source.contains('\r') {
        normalized = source
            .replace("\r\n", "\n")
            .replace("\n\r", "\n")
            .replace('\r', "\n");
        &normalized
    } else {
        source
    };
    let tokens = tokens(text)?;
    let at = |i: usize| tokens.get(i).map_or("", |t| t.text);
    let mut bound = BTreeSet::new();
    let mut declarations = BTreeSet::new();
    for i in 0..tokens.len() {
        if matches!(at(i), "local" | "for") {
            let mut j = i + 1;
            while identifier(at(j)) {
                bound.insert(at(j));
                declarations.insert(j);
                if at(j + 1) != "," {
                    break;
                }
                j += 2;
            }
        }
        if at(i) == "function" {
            let mut j = i + 1;
            if identifier(at(j)) {
                bound.insert(at(j));
                declarations.insert(j);
                j += 1;
            }
            while matches!(at(j), "." | ":") {
                if at(j) == ":" {
                    bound.insert("self");
                }
                j += 2;
            }
            j += 1;
            while identifier(at(j)) {
                bound.insert(at(j));
                declarations.insert(j);
                if at(j + 1) != "," {
                    break;
                }
                j += 2;
            }
        }
        if at(i + 1) == "=" && !matches!(at(i.wrapping_sub(1)), "{" | ",") {
            bound.insert(at(i));
        }
    }
    if bound.contains("_ENV") {
        return Ok(Vec::new());
    }
    let mut signatures = BTreeMap::new();
    let mut modules = BTreeSet::from(["rover"]);
    for op in ops {
        modules.insert(op.name.split_once('.').unwrap().0);
        let min = op.input_schema["required"].as_array().map_or(0, Vec::len);
        signatures.insert(op.name, (min, op.parameters.len()));
    }
    signatures.extend([
        ("rover.input", (0, 0)),
        ("rover.result", (1, 1)),
        ("json.array", (0, 0)),
    ]);
    // Bound the diagnostic payload independently of the token budget. These
    // are observations about bindings, never assumptions about their types.
    let mut warnings = Vec::new();
    for (i, t) in tokens.iter().enumerate() {
        if warnings.len() < 16 && declarations.contains(&i) && modules.contains(t.text) {
            warnings.push(serde_json::json!({
                "code":"MODULE_SHADOW", "line":t.line,
                "suggestion":format!("Binding {} can hide the {} module. Rename the binding if you need that module here.", t.text,t.text)
            }));
        }
        if warnings.len() < 16
            && t.text == "regex"
            && !bound.contains("regex")
            && !matches!(at(i.wrapping_sub(1)), "." | ":")
            && at(i + 1) == "."
            && matches!(at(i + 2), "is_match" | "find_all" | "replace")
            && at(i + 3) == "("
            && tokens.get(i + 4).is_some_and(|lit| lit.pattern_hint)
            && at(i + 5) == ","
        {
            warnings.push(serde_json::json!({
                "code":"LUA_PATTERN_IN_REGEX", "line":tokens[i+4].line,
                "suggestion":"Regex treats %d as literal text. Use [0-9] for ASCII digits or string.match for Lua patterns."
            }));
        }
        let root = t.text;
        if !identifier(root)
            || bound.contains(root)
            || matches!(at(i.wrapping_sub(1)), "." | ":" | "function")
            || matches!(
                root,
                "if" | "while"
                    | "and"
                    | "or"
                    | "not"
                    | "return"
                    | "until"
                    | "then"
                    | "elseif"
                    | "function"
                    | "in"
                    | "do"
                    | "else"
                    | "repeat"
                    | "end"
                    | "break"
                    | "for"
                    | "local"
                    | "goto"
                    | "true"
                    | "false"
                    | "nil"
            )
        {
            continue;
        }
        let diagnostic = |code, message: &str, hint: String| {
            Failure::new(code, message)
                .at(path)
                .in_op("check")
                .located(t.line, hint)
        };
        let dotted = at(i + 1) == ".";
        let open = if dotted { i + 3 } else { i + 1 };
        let call = matches!(at(open), "(" | "{" | "<literal>");
        if !call
            && !(dotted && at(open) == ".")
            && !matches!(at(i.wrapping_sub(1)), "=" | "return" | "if" | "while" | "(")
        {
            continue;
        }
        if !modules.contains(root) {
            // Inspect the pristine VM only, before any user code or metatables run.
            if root == "arg" || root == "_ENV" || globals.contains_key(root).unwrap_or(false) {
                if dotted
                    && let Ok(table) = globals.raw_get::<mlua::Table>(root)
                    && root != "_G"
                    && !table.contains_key(at(i + 2)).unwrap_or(true)
                {
                    return Err(diagnostic(
                        "UNKNOWN_OPERATION",
                        "Unknown Lua library function",
                        format!("Check the {} library in Lua 5.5", root),
                    ));
                }
                continue;
            }
            return Err(diagnostic(
                "UNKNOWN_GLOBAL",
                &format!("Unknown global {root}"),
                "Use a local binding or a preloaded module from roverlang guide".into(),
            ));
        }
        if !call && !dotted {
            continue;
        }
        if !call && root == "json" && at(i + 2) == "null" {
            continue;
        }
        let name = if dotted {
            format!("{root}.{}", at(i + 2))
        } else {
            root.to_owned()
        };
        let Some(&(min, max)) = signatures.get(name.as_str()) else {
            let hint = if root == "rover" && modules.contains(at(i + 2)) {
                format!("Use {} directly without the rover. prefix", at(i + 2))
            } else if root == "rover" {
                "Use rover.input() or rover.result(value)".into()
            } else {
                format!("Inspect roverlang api {root} for supported functions")
            };
            return Err(diagnostic(
                "UNKNOWN_OPERATION",
                &format!("Unknown Lua function {name}"),
                hint,
            ));
        };
        if !call {
            continue;
        }
        let count = if at(open) == "(" {
            arity(&tokens[open + 1..])
        } else {
            Some(1)
        };
        if let Some(n) = count
            && !(min..=max).contains(&n)
        {
            return Err(diagnostic(
                "ARGUMENT_COUNT",
                &format!("{name} received {n} arguments"),
                format!("Pass {min} to {max} positional arguments to {name}"),
            ));
        }
    }
    Ok(warnings)
}
