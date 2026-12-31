//! Archives use binary data internally. Only explicit source and destination
//! arguments can select host files. Member names never become ambient paths.
mod codecs;
mod plan;

use super::{PathArg, READ, fs};
use crate::{
    Context, Failure, Operation, Result,
    permissions::{Access, io_error},
    registry::define,
};
use schemars::JsonSchema;
use serde::Deserialize;
use serde_json::json;
use sha2::{Digest, Sha256};
use std::io::Read;

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
struct Create {
    source: String,
    destination: String,
}

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
struct Extract {
    source: String,
    destination: String,
    /// Optional SHA-256 of the entire input file, in hexadecimal.
    sha256: Option<String>,
}

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
struct Verify {
    path: String,
    sha256: String,
}

fn invalid() -> Failure {
    Failure::new(
        "INVALID_ARCHIVE",
        "Malformed, corrupt or unsupported archive",
    )
}
fn unsafe_entry() -> Failure {
    Failure::new("UNSAFE_ENTRY", "Unsafe or conflicting archive member")
}
fn limit() -> Failure {
    Failure::new(
        "LIMIT_EXCEEDED",
        "Archive exceeds the byte, entry or path budget",
    )
}

fn hash(ctx: &Context, arg: PathArg) -> Result<String> {
    // File hashes are useful even for inputs larger than the archive budget.
    // Read through the no-follow handle with constant scratch space.
    let mut file = fs::open(ctx, &arg.path).map_err(|e| e.at(&arg.path))?;
    let mut hasher = Sha256::new();
    let mut buffer = [0; 32768];
    loop {
        ctx.checkpoint()?;
        let n = file.read(&mut buffer).map_err(io_error)?;
        if n == 0 {
            break;
        }
        hasher.update(&buffer[..n]);
    }
    Ok(data_encoding::HEXLOWER.encode(&hasher.finalize()))
}

fn check(expected: &str, actual: &str) -> Result<bool> {
    if expected.len() != 64 || !expected.bytes().all(|c| c.is_ascii_hexdigit()) {
        return Err(Failure::invalid("Expected 64 hexadecimal SHA-256 digits"));
    }
    if !expected.eq_ignore_ascii_case(actual) {
        return Err(Failure::new("CHECKSUM_MISMATCH", "SHA-256 does not match"));
    }
    Ok(true)
}

fn verify(ctx: &Context, arg: Verify) -> Result<bool> {
    check(&arg.sha256, &hash(ctx, PathArg { path: arg.path })?)
}

/// Check both grants before probing the source. Hash the exact buffer passed
/// to the decoder so a later filename replacement cannot change the contents.
fn input(ctx: &Context, arg: &Extract) -> Result<Vec<u8>> {
    ctx.locate(&arg.destination, Access::Write)?;
    let bytes = fs::bounded(fs::open(ctx, &arg.source)?)?;
    if let Some(expected) = &arg.sha256 {
        check(
            expected,
            &data_encoding::HEXLOWER.encode(&Sha256::digest(&bytes)),
        )?;
    }
    Ok(bytes)
}

fn save(ctx: &Context, path: &str, bytes: &[u8]) -> Result<u64> {
    if bytes.len() as u64 > fs::MAX_BYTES {
        return Err(limit());
    }
    fs::store(ctx, path, bytes, false, None).map_err(|e| e.at(path))
}

const ACCESS: &[&str] = &["filesystem.read", "filesystem.write"];
const ERRORS: &[&str] = &[
    "FS_NOT_FOUND",
    "FS_EXISTS",
    "FS_IO",
    "INVALID_UTF8",
    "INVALID_ARCHIVE",
    "UNSAFE_ENTRY",
    "LIMIT_EXCEEDED",
];
const EXTRACT_ERRORS: &[&str] = &[
    "FS_NOT_FOUND",
    "FS_EXISTS",
    "FS_IO",
    "INVALID_ARCHIVE",
    "UNSAFE_ENTRY",
    "LIMIT_EXCEEDED",
    "CHECKSUM_MISMATCH",
];

pub(super) fn operations() -> Vec<Operation> {
    let mut ops = vec![
        define(
            "hash.sha256",
            "Stream a regular file and return lowercase SHA-256 hex",
            &["path"],
            (READ, "read file"),
            &["FS_IO", "FS_NOT_FOUND"],
            json!({"path":"artifact.zip"}),
            hash,
        ),
        define(
            "hash.verify",
            "Return true for a matching SHA-256 or fail on mismatch",
            &["path", "sha256"],
            (READ, "read file"),
            &["FS_IO", "FS_NOT_FOUND", "CHECKSUM_MISMATCH"],
            json!({"path":"abc.txt","sha256":"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"}),
            verify,
        ),
        define(
            "gzip.compress",
            "Compress a file to a new GZIP file and return bytes written",
            &["source", "destination"],
            (ACCESS, "read file and create file"),
            ERRORS,
            json!({"source":"report.csv","destination":"report.csv.gz"}),
            codecs::compress,
        ),
        define(
            "gzip.decompress",
            "Inflate one verified GZIP member to a new file and return bytes written",
            &["source", "destination", "sha256"],
            (ACCESS, "read file and create file"),
            EXTRACT_ERRORS,
            json!({"source":"report.csv.gz","destination":"report.csv"}),
            codecs::decompress,
        ),
    ];
    // Both directory formats have the same policy and result shape. Only
    // their byte codecs differ. Keep the public examples format-specific.
    for (create, extract, file, pack, unpack) in [
        (
            "zip.create",
            "zip.extract",
            "artifact.zip",
            codecs::zip_create as fn(&Context, Create) -> Result<u64>,
            codecs::zip_extract as fn(&Context, Extract) -> Result<u64>,
        ),
        (
            "tar.create",
            "tar.extract",
            "artifact.tar",
            codecs::tar_create,
            codecs::tar_extract,
        ),
    ] {
        ops.push(define(
            create,
            "Archive the contents of a directory to a new file and return bytes written",
            &["source", "destination"],
            (ACCESS, "read tree and create file"),
            ERRORS,
            json!({"source":"src","destination":file}),
            pack,
        ));
        ops.push(define(
            extract,
            "Extract into a new directory and return total file bytes",
            &["source", "destination", "sha256"],
            (ACCESS, "read archive and create tree"),
            EXTRACT_ERRORS,
            json!({"source":file,"destination":"unpacked"}),
            unpack,
        ));
    }
    ops
}
