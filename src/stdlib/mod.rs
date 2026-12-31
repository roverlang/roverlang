mod archive;
mod changes;
mod data;
mod formats;
mod fs;
mod http;
mod path;
mod process;
mod sqlite;
mod tree;
use crate::{Context, Operation, registry::define};
use schemars::JsonSchema;
use serde::Deserialize;
use serde_json::json;

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
struct PathArg {
    path: String,
}

const READ: &[&str] = &["filesystem.read"];
const READ_ERRORS: &[&str] = &["FS_NOT_FOUND", "FS_IO", "INVALID_UTF8", "LIMIT_EXCEEDED"];

const WRITE: &[&str] = &["filesystem.write"];
const WRITE_ERRORS: &[&str] = &["FS_NOT_FOUND", "FS_IO", "FS_EXISTS"];
const PURE: (&[&str], &str) = (&[], "none");

#[derive(Deserialize, JsonSchema)]
#[serde(deny_unknown_fields)]
struct Empty {}

/// Each row owns the public name, positional order, access contract, example
/// and handler. The compiler infers input/output schemas from the last field.
pub(super) fn operations() -> Vec<Operation> {
    let mut ops = vec![
        define(
            "http.request",
            "Send an HTTP(S) request and return status, headers and UTF-8 body",
            &["url", "options"],
            (&["network.connect"], "send request"),
            &[
                "HTTP_IO",
                "HTTP_TIMEOUT",
                "HTTP_REDIRECT",
                "LIMIT_EXCEEDED",
                "INVALID_UTF8",
            ],
            json!({"url":"https://example.org/","options":{"method":"GET"}}),
            http::request,
        ),
        define(
            "http.download",
            "Save a complete successful GET response as binary data",
            &["url", "path", "options", "overwrite"],
            (
                &["network.connect", "filesystem.write"],
                "send request and write file",
            ),
            &[
                "HTTP_IO",
                "HTTP_TIMEOUT",
                "HTTP_REDIRECT",
                "HTTP_STATUS",
                "LIMIT_EXCEEDED",
                "FS_NOT_FOUND",
                "FS_EXISTS",
                "FS_IO",
            ],
            json!({"url":"https://example.org/file","path":"file.bin"}),
            http::download,
        ),
        define(
            "fs.glob",
            "Match regular files relative to root (default .) with / and **",
            &["pattern", "root"],
            (READ, "read tree"),
            READ_ERRORS,
            json!({"pattern":"**/*.rs","root":"src"}),
            tree::glob,
        ),
        define(
            "fs.temp_file",
            "Create an exclusive temporary file in a directory and return its path",
            &["path"],
            (WRITE, "create file"),
            WRITE_ERRORS,
            json!({"path":"."}),
            changes::temp_file,
        ),
        define(
            "fs.temp_dir",
            "Create a unique temporary directory and return its path",
            &["path"],
            (WRITE, "create directory"),
            WRITE_ERRORS,
            json!({"path":"."}),
            changes::temp_dir,
        ),
        define(
            "fs.move",
            "Rename a file or directory without replacing the destination",
            &["source", "destination"],
            (
                &["filesystem.read", "filesystem.delete", "filesystem.write"],
                "move entry",
            ),
            WRITE_ERRORS,
            json!({"source":"old.txt","destination":"new.txt"}),
            changes::move_entry,
        )
        .previewable(),
        define(
            "fs.remove",
            "Delete a regular file or empty directory. Recursive removal requires true",
            &["path", "recursive"],
            (&["filesystem.delete"], "delete entries"),
            READ_ERRORS,
            json!({"path":"old.txt"}),
            tree::remove,
        ),
        define(
            "fs.walk",
            "Sorted relative files and directories without following links",
            &["path"],
            (READ, "read tree"),
            READ_ERRORS,
            json!({"path":"."}),
            tree::walk,
        ),
        define(
            "fs.read",
            "Read a UTF-8 file verbatim (up to 8 MiB)",
            &["path"],
            (READ, "read file"),
            READ_ERRORS,
            json!({"path":"notes.txt"}),
            fs::read,
        ),
        define(
            "fs.write",
            "Write UTF-8 text, overwrite defaults to false",
            &["path", "text", "overwrite"],
            (WRITE, "write file"),
            WRITE_ERRORS,
            json!({"path":"notes.txt","text":"hello"}),
            fs::write,
        )
        .previewable(),
        define(
            "fs.copy",
            "Copy a regular file up to 8 MiB, overwrite defaults to false",
            &["source", "destination", "overwrite"],
            (
                &["filesystem.read", "filesystem.write"],
                "read and write files",
            ),
            &["FS_NOT_FOUND", "FS_IO", "FS_EXISTS", "LIMIT_EXCEEDED"],
            json!({"source":"notes.txt","destination":"backup.txt"}),
            fs::copy,
        )
        .previewable(),
        define(
            "fs.exists",
            "Check entry existence without following a final link",
            &["path"],
            (READ, "read metadata"),
            &["FS_IO"],
            json!({"path":"notes.txt"}),
            fs::exists,
        ),
        define(
            "fs.mkdirs",
            "Create directory and parents",
            &["path"],
            (WRITE, "create directories"),
            WRITE_ERRORS,
            json!({"path":"build/reports"}),
            fs::mkdirs,
        ),
        define(
            "fs.list",
            "List up to 100000 immediate names in UTF-8 byte order",
            &["path"],
            (READ, "read directory"),
            &["FS_NOT_FOUND", "FS_IO", "INVALID_UTF8", "LIMIT_EXCEEDED"],
            json!({"path":"."}),
            fs::list,
        ),
        define(
            "fs.stat",
            "Report kind and file size in bytes",
            &["path"],
            (READ, "read metadata"),
            &["FS_NOT_FOUND", "FS_IO"],
            json!({"path":"notes.txt"}),
            fs::stat,
        ),
        define(
            "path.join",
            "Join an array of parts using native separators",
            &["parts"],
            PURE,
            &[],
            json!({"parts":["build","report.json"]}),
            path::join,
        ),
        define(
            "path.resolve",
            "Resolve an absolute path without filesystem probes",
            &["path"],
            PURE,
            &["INVALID_UTF8"],
            json!({"path":"."}),
            path::resolve,
        ),
        define(
            "path.basename",
            "Return the final component",
            &["path"],
            PURE,
            &[],
            json!({"path":"src/main.rs"}),
            path::basename,
        ),
        define(
            "path.extension",
            "Return the extension without a dot",
            &["path"],
            PURE,
            &[],
            json!({"path":"main.rs"}),
            path::extension,
        ),
        define(
            "json.encode",
            "Encode a value with sorted object keys",
            &["value"],
            PURE,
            &["LIMIT_EXCEEDED"],
            json!({"value":{"example":true}}),
            data::encode,
        ),
        define(
            "json.decode",
            "Decode JSON text",
            &["text"],
            PURE,
            &["INVALID_JSON", "LIMIT_EXCEEDED"],
            json!({"text":"[1,2]"}),
            data::decode,
        ),
        define(
            "json.read",
            "Decode a UTF-8 JSON file",
            &["path"],
            (READ, "read file"),
            &[
                "FS_NOT_FOUND",
                "FS_IO",
                "LIMIT_EXCEEDED",
                "INVALID_UTF8",
                "INVALID_JSON",
            ],
            json!({"path":"report.json"}),
            data::read,
        ),
        define(
            "json.write",
            "Write compact JSON, overwrite defaults to false",
            &["path", "value", "overwrite"],
            (WRITE, "write file"),
            &["FS_NOT_FOUND", "FS_IO", "FS_EXISTS", "LIMIT_EXCEEDED"],
            json!({"path":"report.json","value":{"ok":true}}),
            data::write,
        )
        .previewable(),
        define(
            "system.os",
            "Operating system of this binary",
            &[],
            PURE,
            &[],
            json!({}),
            |_, _: Empty| Ok(std::env::consts::OS),
        ),
        define(
            "system.arch",
            "CPU architecture of this binary",
            &[],
            PURE,
            &[],
            json!({}),
            |_, _: Empty| {
                Ok(match std::env::consts::ARCH {
                    "aarch64" => "arm64",
                    other => other,
                })
            },
        ),
        define(
            "system.cwd",
            "Absolute invocation directory",
            &[],
            (READ, "read working directory"),
            &["INVALID_UTF8"],
            json!({}),
            |ctx: &Context, _: Empty| {
                ctx.locate(".", crate::permissions::Access::Read)?;
                path::text(&ctx.grants.cwd)
            },
        ),
        define(
            "env.get",
            "Read an explicitly granted variable or return null",
            &["name"],
            (&["environment.read"], "read environment"),
            &["INVALID_UTF8"],
            json!({"name":"HOME"}),
            data::env,
        ),
        define(
            "process.run",
            "Run an approved file with literal args, explicit env, timeout in seconds and optional live stderr events",
            &["program", "options"],
            (&["process.execute"], "launch child"),
            &[
                "PROCESS_IO",
                "PROCESS_SPAWN_FAILED",
                "INVALID_UTF8",
                "LIMIT_EXCEEDED",
            ],
            json!({"program":"./tool","options":{"args":["--version"],"timeout":5}}),
            process::run,
        ),
    ];
    ops.extend(formats::operations());
    ops.extend(archive::operations());
    ops.extend(sqlite::operations());
    ops
}
