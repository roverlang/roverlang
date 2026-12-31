//! The parser is deliberately strict about quote placement. Repairing damaged
//! CSV could silently shift a field into the wrong column of a report.
use super::{Context, Failure, MAX_ITEMS, Result, Text, check_size, limit};
use schemars::JsonSchema;
use serde::Deserialize;

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct Rows {
    rows: Vec<Vec<String>>,
}

fn invalid() -> Failure {
    Failure::new(
        "INVALID_CSV",
        "Expected rectangular CSV with balanced quotes",
    )
}

fn validate(rows: &[Vec<String>]) -> Result<()> {
    if let Some(first) = rows.first() {
        if first.is_empty() || rows.iter().any(|r| r.len() != first.len()) {
            return Err(invalid());
        }
        if rows.len().saturating_mul(first.len()) > MAX_ITEMS {
            return Err(limit());
        }
    }
    Ok(())
}

pub(super) fn decode(_: &Context, arg: Text) -> Result<Vec<Vec<String>>> {
    check_size(arg.text.len())?;
    let mut chars = arg.text.chars().peekable();
    let mut rows = Vec::new();
    let mut count = 0;
    while chars.peek().is_some() {
        let mut row = Vec::new();
        loop {
            count += 1;
            if count > MAX_ITEMS {
                return Err(limit());
            }
            let mut field = String::new();
            if chars.next_if_eq(&'"').is_some() {
                loop {
                    match chars.next() {
                        Some('"') if chars.next_if_eq(&'"').is_some() => field.push('"'),
                        Some('"') => break,
                        Some(c) => field.push(c),
                        None => return Err(invalid()),
                    }
                }
            } else {
                while let Some(c) = chars.next_if(|c| !matches!(c, ',' | '\r' | '\n' | '"')) {
                    field.push(c);
                }
            }
            row.push(field);
            // After a closing quote only a delimiter or the record end is legal.
            match chars.next() {
                Some(',') => continue,
                Some('\r') if chars.next_if_eq(&'\n').is_some() => break,
                Some('\n') | None => break,
                _ => return Err(invalid()),
            }
        }
        rows.push(row);
    }
    validate(&rows)?;
    Ok(rows)
}

pub(super) fn encode(_: &Context, arg: Rows) -> Result<String> {
    validate(&arg.rows)?;
    let mut output = String::new();
    for row in arg.rows {
        for (i, field) in row.iter().enumerate() {
            check_size(output.len().saturating_add(field.len()))?;
            if i > 0 {
                output.push(',');
            }
            if field.is_empty() || field.contains([',', '"', '\r', '\n']) {
                output.push('"');
                output.push_str(&field.replace('"', "\"\""));
                output.push('"');
            } else {
                output.push_str(field);
            }
        }
        output.push('\n');
        check_size(output.len())?;
    }
    Ok(output)
}
