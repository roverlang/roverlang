//! Lexical paths perform no filesystem probes. Only the access layer can
//! authorize a resource, even when a caller first asks for an absolute path.
use super::{Context, PathArg};
use crate::{Failure, Result};
use schemars::JsonSchema;
use serde::Deserialize;
use std::path::{Component, Path, PathBuf};

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
pub(super) struct Parts {
    parts: Vec<String>,
}

pub(super) fn text(path: &Path) -> Result<String> {
    path.to_str()
        .map(str::to_owned)
        .ok_or_else(|| Failure::new("INVALID_UTF8", "Expected UTF-8 path"))
}
pub(super) fn join(_: &Context, input: Parts) -> Result<String> {
    let mut parts = input.parts.into_iter();
    let mut joined = PathBuf::from(
        parts
            .next()
            .ok_or_else(|| Failure::invalid("Expected at least one path component"))?,
    );
    for part in parts {
        let path = Path::new(&part);
        if path.has_root() || matches!(path.components().next(), Some(Component::Prefix(_))) {
            return Err(Failure::invalid("Only the first component may be rooted"));
        }
        joined.push(path);
    }
    text(&joined)
}

pub(super) fn resolve(ctx: &Context, input: PathArg) -> Result<String> {
    let mut out = PathBuf::new();
    for component in ctx.grants.cwd.join(input.path).components() {
        match component {
            Component::CurDir => (),
            Component::ParentDir => {
                out.pop();
            }
            _ => out.push(component),
        }
    }
    if !out.is_absolute() {
        return Err(Failure::invalid("Ambiguous drive-relative path"));
    }
    text(&out)
}
pub(super) fn basename(_: &Context, input: PathArg) -> Result<String> {
    text(Path::new(
        Path::new(&input.path).file_name().unwrap_or_default(),
    ))
}
pub(super) fn extension(_: &Context, input: PathArg) -> Result<String> {
    text(Path::new(
        Path::new(&input.path).extension().unwrap_or_default(),
    ))
}
