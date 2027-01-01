//! Synchronous HTTP shared by all adapters. Keep transport errors opaque:
//! URLs, headers and even a server's reason phrase can contain credentials.
use super::fs;
use crate::{
    Context, Failure, Result,
    permissions::{Access, network_url},
};
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use std::{
    collections::BTreeMap,
    time::{Duration, Instant},
};
use ureq::{
    Agent, Body,
    http::{HeaderMap, HeaderName, HeaderValue, Request, Response},
    tls::TlsConfig,
};

const LIMIT: u64 = crate::limits::DATA as u64;
const MAX_HEADERS: usize = 32 * 1024;

#[derive(Default, Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
struct Options {
    /// GET by default. Downloads accept only GET.
    #[serde(default)]
    method: Method,
    #[serde(default)]
    headers: BTreeMap<String, String>,
    /// UTF-8 payload for POST, PUT, PATCH or DELETE.
    body: Option<String>,
    /// Total timeout in seconds, 1–300 (default 30).
    timeout: Option<u32>,
    /// Response bytes, 1–8388608 (default 8388608).
    max_bytes: Option<u64>,
}

#[derive(Default, Deserialize, JsonSchema, Clone, Copy)]
#[serde(rename_all = "UPPERCASE")]
enum Method {
    #[default]
    Get,
    Head,
    Post,
    Put,
    Patch,
    Delete,
}

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct RequestArgs {
    url: String,
    #[serde(default)]
    options: Options,
}

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct DownloadArgs {
    url: String,
    path: String,
    #[serde(default)]
    options: Options,
    #[serde(default)]
    overwrite: bool,
}

#[derive(Serialize, JsonSchema)]
pub(super) struct Reply {
    status: u16,
    headers: BTreeMap<String, Vec<String>>,
    body: String,
}

fn limit() -> Failure {
    Failure::new("LIMIT_EXCEEDED", "HTTP size limit exceeded")
}
fn transport(error: ureq::Error) -> Failure {
    match error {
        ureq::Error::Timeout(_) => Failure::new("HTTP_TIMEOUT", "HTTP deadline exceeded"),
        ureq::Error::BodyExceedsLimit(_) | ureq::Error::LargeResponseHeader(..) => limit(),
        _ => Failure::new("HTTP_IO", "Connection, TLS or HTTP transfer failed"),
    }
}

/// The library owns routing, message framing and connection lifetime. Reject
/// ambiguous duplicate names before converting the case-sensitive input map.
fn headers(input: &BTreeMap<String, String>) -> Result<HeaderMap> {
    let mut headers = HeaderMap::new();
    let mut size = 0;
    for (name, value) in input {
        size += name.len() + value.len() + 4;
        if size > MAX_HEADERS {
            return Err(limit());
        }
        let invalid = || Failure::invalid("Invalid, duplicate or reserved HTTP header");
        let name = HeaderName::from_bytes(name.as_bytes()).map_err(|_| invalid())?;
        if matches!(
            name.as_str(),
            "host"
                | "connection"
                | "content-length"
                | "transfer-encoding"
                | "te"
                | "trailer"
                | "upgrade"
                | "expect"
                | "accept-encoding"
                | "keep-alive"
        ) || name.as_str().starts_with("proxy-")
            || headers.contains_key(&name)
        {
            return Err(invalid());
        }
        headers.insert(name, HeaderValue::from_str(value).map_err(|_| invalid())?);
    }
    Ok(headers)
}

/// Disable ambient proxies and automatic redirects. Resolve each Location
/// against the current URL and check it before contacting another endpoint.
/// Never replay a mutation or forward credentials to a different origin.
fn send(ctx: &Context, raw: &str, options: &Options, tls: TlsConfig) -> Result<Response<Body>> {
    let mut url = network_url(raw)?;
    let origin = url.origin();
    // Authorize before constructing the transport. Redirects below keep
    // both the original method and origin. GET can still transmit data.
    let read = matches!(options.method, Method::Get | Method::Head);
    if !(ctx.grants.origins.contains(&origin) || read && ctx.grants.read_origins.contains(&origin))
    {
        return Err(Failure::denied());
    }
    let timeout = options.timeout.unwrap_or(30);
    if !(1..=300).contains(&timeout) || !(1..=LIMIT).contains(&options.max_bytes.unwrap_or(LIMIT)) {
        return Err(Failure::invalid("Invalid HTTP timeout or byte limit"));
    }
    let method = match options.method {
        Method::Get => "GET",
        Method::Head => "HEAD",
        Method::Post => "POST",
        Method::Put => "PUT",
        Method::Patch => "PATCH",
        Method::Delete => "DELETE",
    };
    if read && options.body.is_some() {
        return Err(Failure::invalid("GET and HEAD cannot have a body"));
    }
    if options
        .body
        .as_ref()
        .is_some_and(|s| s.len() as u64 > LIMIT)
    {
        return Err(limit());
    }
    let headers = headers(&options.headers)?;
    let deadline = ctx.until(Instant::now() + Duration::from_secs(timeout.into()));
    for hop in 0..=5 {
        ctx.checkpoint()?;
        let remaining = deadline
            .checked_duration_since(Instant::now())
            .ok_or_else(|| Failure::new("HTTP_TIMEOUT", "HTTP deadline exceeded"))?;
        let config = Agent::config_builder()
            .proxy(None)
            .max_redirects(0)
            .tls_config(tls.clone())
            .http_status_as_error(false)
            .max_response_header_size(MAX_HEADERS)
            .timeout_global(Some(remaining))
            .build();
        let agent = Agent::new_with_config(config);
        let mut builder = Request::builder().method(method).uri(url.as_str());
        for (name, value) in &headers {
            builder = builder.header(name, value);
        }
        let req = builder
            .body(())
            .map_err(|_| Failure::invalid("Invalid HTTP request"))?;
        let response = match &options.body {
            None => agent.run(req),
            Some(data) => agent.run(req.map(|_| data.as_bytes())),
        }
        .map_err(transport)?;
        if !read || !matches!(response.status().as_u16(), 301 | 302 | 303 | 307 | 308) {
            return Ok(response);
        }
        let redirect = || Failure::new("HTTP_REDIRECT", "Invalid or excessive HTTP redirects");
        if hop == 5 {
            return Err(redirect());
        }
        let location = response
            .headers()
            .get("location")
            .and_then(|v| v.to_str().ok())
            .ok_or_else(redirect)?;
        let next = url.join(location).map_err(|_| redirect())?;
        if next.origin() != origin {
            return Err(Failure::denied());
        }
        url = network_url(next.as_str()).map_err(|_| redirect())?;
    }
    unreachable!("last redirect returns an error")
}

/// Buffer a bounded body before opening the destination. A truncated fixed
/// length response must never replace a good local file, even on clean EOF.
fn capture(mut response: Response<Body>, options: &Options) -> Result<Vec<u8>> {
    if matches!(options.method, Method::Head) {
        return Ok(vec![]);
    }
    let max = options.max_bytes.unwrap_or(LIMIT);
    let expected = response.body().content_length();
    if expected.is_some_and(|n| n > max) {
        return Err(limit());
    }
    let bytes = response
        .body_mut()
        .with_config()
        .limit(max)
        .read_to_vec()
        .map_err(transport)?;
    if expected.is_some_and(|n| n != bytes.len() as u64) {
        return Err(Failure::new("HTTP_IO", "Incomplete HTTP response"));
    }
    Ok(bytes)
}

pub(super) fn request(ctx: &Context, args: RequestArgs) -> Result<Reply> {
    let response = send(ctx, &args.url, &args.options, TlsConfig::default())?;
    let status = response.status().as_u16();
    let invalid = || Failure::new("INVALID_UTF8", "Expected UTF-8 HTTP response");
    let mut headers = BTreeMap::<String, Vec<String>>::new();
    for (name, value) in response.headers() {
        headers.entry(name.to_string()).or_default().push(
            std::str::from_utf8(value.as_bytes())
                .map_err(|_| invalid())?
                .to_owned(),
        );
    }
    let body = String::from_utf8(capture(response, &args.options)?).map_err(|_| invalid())?;
    Ok(Reply {
        status,
        headers,
        body,
    })
}

pub(super) fn download(ctx: &Context, args: DownloadArgs) -> Result<u64> {
    if !matches!(args.options.method, Method::Get) {
        return Err(Failure::invalid("Downloads require GET"));
    }
    ctx.locate(&args.path, Access::Write)?;
    let response = send(ctx, &args.url, &args.options, TlsConfig::default())?;
    // A partial-content response can be perfectly framed but still represent
    // only one range of the requested resource.
    if !response.status().is_success()
        || response.status().as_u16() == 206
        || response.headers().contains_key("content-range")
    {
        return Err(Failure::new(
            "HTTP_STATUS",
            format!(
                "Download refused HTTP status {}",
                response.status().as_u16()
            ),
        ));
    }
    let bytes = capture(response, &args.options)?;
    fs::store(ctx, &args.path, &bytes, args.overwrite, None).map_err(|e| e.at(&args.path))
}

#[cfg(test)]
mod tests;
