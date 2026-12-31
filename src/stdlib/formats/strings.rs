//! UTF-8 utilities. Binary results cannot be represented by the Lua/JSON
//! string contract, so an invalid decode fails without replacement characters.
use super::{Context, Failure, MAX_ITEMS, Result, check_size, limit};
use data_encoding::{BASE64, HEXLOWER, HEXLOWER_PERMISSIVE};
use regex::{Regex, RegexBuilder};
use schemars::JsonSchema;
use serde::Deserialize;

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct Codec {
    text: String,
    format: Format,
}
#[derive(Deserialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
#[schemars(inline)]
enum Format {
    Base64,
    Hex,
}

pub(super) fn encode(_: &Context, arg: Codec) -> Result<String> {
    check_size(arg.text.len())?;
    let codec = match arg.format {
        Format::Base64 => BASE64,
        Format::Hex => HEXLOWER,
    };
    check_size(codec.encode_len(arg.text.len()))?;
    Ok(codec.encode(arg.text.as_bytes()))
}
pub(super) fn decode(_: &Context, arg: Codec) -> Result<String> {
    check_size(arg.text.len())?;
    let codec = match arg.format {
        Format::Base64 => BASE64,
        Format::Hex => HEXLOWER_PERMISSIVE,
    };
    let bytes = codec
        .decode(arg.text.as_bytes())
        .map_err(|_| Failure::new("INVALID_ENCODING", "Malformed encoded text"))?;
    String::from_utf8(bytes)
        .map_err(|_| Failure::new("INVALID_UTF8", "Decoded bytes are not UTF-8"))
}

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct Search {
    pattern: String,
    text: String,
}
#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct Replace {
    pattern: String,
    text: String,
    replacement: String,
}

fn compile(pattern: &str, text: &str) -> Result<Regex> {
    check_size(text.len())?;
    if pattern.len() > 4096 {
        return Err(limit());
    }
    RegexBuilder::new(pattern)
        .size_limit(2 * 1024 * 1024)
        .build()
        .map_err(|e| match e {
            regex::Error::CompiledTooBig(_) => limit(),
            _ => Failure::new("INVALID_REGEX", "Invalid or unsupported regular expression"),
        })
}
pub(super) fn is_match(_: &Context, arg: Search) -> Result<bool> {
    Ok(compile(&arg.pattern, &arg.text)?.is_match(&arg.text))
}
pub(super) fn find_all(_: &Context, arg: Search) -> Result<Vec<String>> {
    let regex = compile(&arg.pattern, &arg.text)?;
    regex
        .find_iter(&arg.text)
        .enumerate()
        .map(|(i, m)| {
            if i >= MAX_ITEMS {
                return Err(limit());
            }
            Ok(m.as_str().to_owned())
        })
        .collect()
}
pub(super) fn replace(_: &Context, arg: Replace) -> Result<String> {
    check_size(arg.replacement.len())?;
    let regex = compile(&arg.pattern, &arg.text)?;
    let mut output = String::new();
    let mut offset = 0;
    // Check growth before appending. A zero-width pattern with a long
    // replacement can otherwise turn a tiny request into gigabytes of data.
    for (i, m) in regex.find_iter(&arg.text).enumerate() {
        if i >= MAX_ITEMS {
            return Err(limit());
        }
        let gap = &arg.text[offset..m.start()];
        check_size(output.len() + gap.len() + arg.replacement.len())?;
        output.push_str(gap);
        output.push_str(&arg.replacement);
        offset = m.end();
    }
    check_size(output.len() + arg.text.len() - offset)?;
    output.push_str(&arg.text[offset..]);
    Ok(output)
}
