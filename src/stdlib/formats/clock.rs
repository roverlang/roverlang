//! Wall-clock values use integer Unix milliseconds. Neither conversion reads
//! the machine's time zone, locale or daylight-saving configuration.
use super::{Context, Empty, Failure, Result, Text};
use schemars::JsonSchema;
use serde::Deserialize;
use time::{OffsetDateTime, format_description::well_known::Rfc3339};

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct Timestamp {
    milliseconds: i64,
}

fn invalid() -> Failure {
    Failure::new(
        "INVALID_TIME",
        "Expected an RFC 3339 instant in UTC years 0000–9999 with millisecond precision",
    )
}

fn utc(ms: i64) -> Result<OffsetDateTime> {
    let value = OffsetDateTime::from_unix_timestamp_nanos(i128::from(ms) * 1_000_000)
        .map_err(|_| invalid())?;
    if !(0..=9999).contains(&value.year()) {
        return Err(invalid());
    }
    Ok(value)
}

pub(super) fn parse(_: &Context, arg: Text) -> Result<i64> {
    // RFC 3339 allows leap seconds and finer precision. Reject both before
    // the library can normalize a leap second or truncate fractional digits.
    let text = arg.text;
    // The dependency accepts arbitrary single-byte date separators.
    // Require the RFC spelling so a mistyped timestamp cannot pass unnoticed.
    if !matches!(text.as_bytes().get(10), Some(b'T' | b't'))
        || text.get(17..19) == Some("60")
        || text
            .split_once('.')
            .is_some_and(|(_, s)| s.bytes().take_while(u8::is_ascii_digit).count() > 3)
    {
        return Err(invalid());
    }
    let instant = OffsetDateTime::parse(&text, &Rfc3339).map_err(|_| invalid())?;
    let ms = (instant.unix_timestamp_nanos() / 1_000_000) as i64;
    utc(ms)?;
    Ok(ms)
}
pub(super) fn format(_: &Context, arg: Timestamp) -> Result<String> {
    utc(arg.milliseconds)?
        .format(&Rfc3339)
        .map_err(|_| invalid())
}
pub(super) fn now(_: &Context, _: Empty) -> Result<i64> {
    Ok(OffsetDateTime::now_utc()
        .unix_timestamp_nanos()
        .div_euclid(1_000_000) as i64)
}
