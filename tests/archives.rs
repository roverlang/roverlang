//! Use byte fixtures and disposable directories. Even malformed archives are
//! passed through the same public operations used by scripts and agents.
use roverlang::{Context, registry};
use serde_json::{Value, json};
use std::{
    fs,
    io::{Cursor, Write},
    path::Path,
    process::Command,
};

const BIN: &str = env!("CARGO_BIN_EXE_roverlang");
const ABC: &str = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";
const LIMIT: usize = 8 * 1024 * 1024;

fn invoke(root: &Path, op: &str, input: Value) -> roverlang::Result<Value> {
    let mut ctx = Context::new()?;
    for grant in ["--allow-read", "--allow-write"] {
        ctx.grant(grant, root.to_str().unwrap())?;
    }
    registry()
        .into_iter()
        .find(|o| o.name == op)
        .unwrap()
        .invoke(&ctx, input)
}

fn transfer(root: &Path, op: &str, source: &str, dest: &str) -> roverlang::Result<Value> {
    invoke(
        root,
        op,
        json!({"source":root.join(source),"destination":root.join(dest)}),
    )
}

#[test]
fn round_trips_and_grants_across_adapters() {
    for mode in ["call", "lua", "direct"] {
        let dir = tempfile::tempdir().unwrap();
        let p = dir.path();
        fs::create_dir_all(p.join("src/nested/empty")).unwrap();
        fs::write(p.join("src/nested/雪.txt"), "abc").unwrap();
        fs::write(p.join("src/.binary"), [0, 255, 1]).unwrap();
        fs::write(p.join("src/zero"), []).unwrap();
        let run = |op: &str, values: &[&str]| {
            let (module, method) = op.split_once('.').unwrap();
            let keys: &[&str] = if module == "hash" {
                &["path", "sha256"]
            } else {
                &["source", "destination", "sha256"]
            };
            let mut input = json!({});
            for (key, value) in keys.iter().zip(values) {
                input[key] = json!(value);
            }
            let mut cmd = Command::new(BIN);
            cmd.current_dir(p);
            let args = match mode {
                "call" => vec!["call".into(), op.into(), "--json".into(), input.to_string()],
                "lua" => vec![
                    "eval".into(),
                    format!(
                        "print(json.encode({op}(table.unpack(json.decode([==[{}]==])))))",
                        json!(values)
                    ),
                ],
                _ => [module, method]
                    .into_iter()
                    .chain(values.iter().copied())
                    .map(str::to_owned)
                    .collect(),
            };
            for flags in [&["--allow-write=."][..], &["--allow-read=."][..]] {
                if module == "hash" && flags[0] == "--allow-read=." {
                    continue;
                }
                let denied = Command::new(BIN)
                    .current_dir(p)
                    .args(flags)
                    .args(&args)
                    .output()
                    .unwrap();
                assert!(
                    !denied.status.success() && format!("{denied:?}").contains("PERMISSION_DENIED"),
                    "{op} {denied:?}"
                );
            }
            let out = cmd
                .arg("--allow-read=.")
                .args(if module == "hash" {
                    vec![]
                } else {
                    vec!["--allow-write=."]
                })
                .args(args)
                .output()
                .unwrap();
            assert!(out.status.success(), "{op} {out:?}");
            if mode == "direct" && op == "hash.sha256" {
                return json!(String::from_utf8(out.stdout).unwrap());
            }
            let v: Value = serde_json::from_slice(&out.stdout).unwrap();
            if mode == "call" {
                v["result"].clone()
            } else {
                v
            }
        };
        assert_eq!(run("hash.sha256", &["src/nested/雪.txt"]), ABC);
        assert_eq!(
            run("hash.verify", &["src/nested/雪.txt", &ABC.to_uppercase()]),
            true
        );
        for (pack, unpack, file, dest) in [
            ("zip.create", "zip.extract", "a.zip", "z"),
            ("tar.create", "tar.extract", "a.tar", "t"),
            ("gzip.compress", "gzip.decompress", "a.gz", "g"),
        ] {
            let single = file == "a.gz";
            let src = if single { "src/.binary" } else { "src" };
            let written = run(pack, &[src, file]);
            assert_eq!(written, fs::metadata(p.join(file)).unwrap().len());
            let digest = run("hash.sha256", &[file]);
            assert_eq!(
                run(unpack, &[file, dest, digest.as_str().unwrap()]),
                if single { 3 } else { 6 }
            );
            let path = p.join(dest);
            if single {
                assert_eq!(fs::read(path).unwrap(), [0, 255, 1]);
            } else {
                assert!(path.join("nested/empty").is_dir());
                assert_eq!(fs::read(path.join("nested/雪.txt")).unwrap(), b"abc");
                assert_eq!(fs::read(path.join(".binary")).unwrap(), [0, 255, 1]);
                assert_eq!(fs::metadata(path.join("zero")).unwrap().len(), 0);
            }
        }
    }
}

fn zip_bytes(names: &[&str], content: &[u8]) -> Vec<u8> {
    let mut w = zip::ZipWriter::new(Cursor::new(Vec::new()));
    for name in names {
        w.start_file(
            *name,
            zip::write::SimpleFileOptions::default()
                .compression_method(zip::CompressionMethod::Stored),
        )
        .unwrap();
        w.write_all(content).unwrap();
    }
    w.finish().unwrap().into_inner()
}

/// Write raw names to bypass the fixture builder's own path validation.
/// Include a valid first member so the test detects premature publication.
fn tar_bytes(name: &str, kind: tar::EntryType) -> Vec<u8> {
    let mut tar = tar::Builder::new(Vec::new());
    for (path, ty) in [("first", tar::EntryType::Regular), (name, kind)] {
        let mut h = tar::Header::new_ustar();
        h.as_old_mut().name[..path.len()].copy_from_slice(path.as_bytes());
        h.set_entry_type(ty);
        h.set_size(0);
        h.set_cksum();
        tar.append(&h, std::io::empty()).unwrap();
    }
    tar.into_inner().unwrap()
}

fn refused(op: &str, bytes: &[u8], code: &str) {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path();
    fs::write(p.join("archive"), bytes).unwrap();
    fs::write(p.join("outside"), b"original").unwrap();
    let err = transfer(p, op, "archive", "out").unwrap_err();
    assert_eq!(err.code, code, "{err}");
    assert_eq!(fs::read(p.join("outside")).unwrap(), b"original");
    assert_eq!(
        fs::read_dir(p).unwrap().count(),
        2,
        "partial destination or staging directory"
    );
}

#[test]
fn portable_names_and_conflicts() {
    let mut links = zip::ZipWriter::new(Cursor::new(Vec::new()));
    links
        .add_symlink(
            "link",
            "../outside",
            zip::write::SimpleFileOptions::default(),
        )
        .unwrap();
    refused(
        "zip.extract",
        &links.finish().unwrap().into_inner(),
        "UNSAFE_ENTRY",
    );
    for name in [
        "../outside",
        "/outside",
        "C:/outside",
        "a\\b",
        "x/./y",
        "a//b",
        "NUL.txt",
        "a:stream",
        "tail.",
        "first",
        "FIRST",
        "first/child",
    ] {
        refused(
            "tar.extract",
            &tar_bytes(name, tar::EntryType::Regular),
            "UNSAFE_ENTRY",
        );
    }
    for kind in [
        tar::EntryType::Link,
        tar::EntryType::Symlink,
        tar::EntryType::Fifo,
    ] {
        refused("tar.extract", &tar_bytes("link", kind), "UNSAFE_ENTRY");
    }
    let mut zip = zip_bytes(&["first", "aa/outside"], b"bad");
    // Match both local and central records without modifying the data CRC.
    for i in 0..zip.len() - 10 {
        if &zip[i..i + 10] == b"aa/outside" {
            zip[i..i + 2].copy_from_slice(b"..");
        }
    }
    refused("zip.extract", &zip, "UNSAFE_ENTRY");
    refused("zip.extract", &zip_bytes(&["a", "A"], b"x"), "UNSAFE_ENTRY");
    refused(
        "zip.extract",
        &zip_bytes(&["a/b", "a"], b"x"),
        "UNSAFE_ENTRY",
    );
}

#[test]
fn checksum_and_corrupt_input_are_distinct() {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path();
    fs::write(p.join("bad"), b"not an archive").unwrap();
    for op in ["zip.extract", "tar.extract", "gzip.decompress"] {
        let err = invoke(
            p,
            op,
            json!({"source":p.join("bad"),"destination":p.join("out"),"sha256":ABC}),
        )
        .unwrap_err();
        assert_eq!(err.code, "CHECKSUM_MISMATCH");
        assert!(!p.join("out").exists());
    }
    for (expected, code) in [(ABC, "CHECKSUM_MISMATCH"), ("12xz", "INVALID_ARGUMENT")] {
        assert_eq!(
            invoke(
                p,
                "hash.verify",
                json!({"path":p.join("bad"),"sha256":expected})
            )
            .unwrap_err()
            .code,
            code
        );
    }
    let mut zip = zip_bytes(&["file"], b"sample");
    let idx = zip.windows(6).position(|w| w == b"sample").unwrap();
    zip[idx] ^= 1;
    refused("zip.extract", &zip, "INVALID_ARCHIVE");
    let mut tar = tar_bytes("second", tar::EntryType::Regular);
    tar[0] ^= 1;
    refused("tar.extract", &tar, "INVALID_ARCHIVE");
    refused("tar.extract", &tar[..512], "INVALID_ARCHIVE");
    let mut gzip = gz(b"sample");
    refused("gzip.decompress", &gzip.repeat(2), "INVALID_ARCHIVE");
    let tail = gzip.len() - 8;
    gzip[tail] ^= 1;
    refused("gzip.decompress", &gzip, "INVALID_ARCHIVE");
}

fn gz(data: &[u8]) -> Vec<u8> {
    let mut enc = flate2::write::GzEncoder::new(Vec::new(), flate2::Compression::fast());
    enc.write_all(data).unwrap();
    enc.finish().unwrap()
}

#[test]
fn compressed_and_expanded_limits() {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path();
    let bytes = vec![0; LIMIT + 1];
    fs::write(p.join("exact.gz"), gz(&bytes[..LIMIT])).unwrap();
    assert_eq!(
        transfer(p, "gzip.decompress", "exact.gz", "exact").unwrap(),
        LIMIT
    );
    refused("gzip.decompress", &gz(&bytes), "LIMIT_EXCEEDED");
    refused("tar.extract", &bytes, "LIMIT_EXCEEDED");
    let mut w = zip::ZipWriter::new(Cursor::new(Vec::new()));
    for name in ["one", "two"] {
        w.start_file(
            name,
            zip::write::SimpleFileOptions::default()
                .compression_method(zip::CompressionMethod::Deflated),
        )
        .unwrap();
        w.write_all(&bytes[..LIMIT / 2 + 1]).unwrap();
    }
    refused(
        "zip.extract",
        &w.finish().unwrap().into_inner(),
        "LIMIT_EXCEEDED",
    );
    // A flat archive index can hide many directories in member paths.
    let nested: Vec<_> = (0..513).map(|i| format!("{i}/x")).collect();
    refused(
        "zip.extract",
        &zip_bytes(&nested.iter().map(String::as_str).collect::<Vec<_>>(), b""),
        "LIMIT_EXCEEDED",
    );
    let names: Vec<_> = (0..1025).map(|i| i.to_string()).collect();
    refused(
        "zip.extract",
        &zip_bytes(&names.iter().map(String::as_str).collect::<Vec<_>>(), b""),
        "LIMIT_EXCEEDED",
    );
    refused(
        "tar.extract",
        &tar_bytes(&"a/".repeat(33), tar::EntryType::Directory),
        "LIMIT_EXCEEDED",
    );
}

#[test]
fn existing_destinations_and_source_links_are_refused() {
    let tmp = tempfile::tempdir().unwrap();
    let p = tmp.path();
    fs::create_dir(p.join("existing")).unwrap();
    fs::write(p.join("existing/keep"), b"unchanged").unwrap();
    fs::write(p.join("in.zip"), zip_bytes(&["keep"], b"bad")).unwrap();
    assert_eq!(
        transfer(p, "zip.extract", "in.zip", "existing")
            .unwrap_err()
            .code,
        "FS_EXISTS"
    );
    assert_eq!(fs::read(p.join("existing/keep")).unwrap(), b"unchanged");
    fs::create_dir(p.join("src")).unwrap();
    #[cfg(unix)]
    std::os::unix::fs::symlink(p.join("existing"), p.join("src/link")).unwrap();
    #[cfg(windows)]
    assert!(
        Command::new("cmd")
            .current_dir(p.join("src"))
            .args(["/c", "mklink", "/J", "link"])
            .arg(p.join("existing"))
            .status()
            .unwrap()
            .success()
    );
    for op in ["zip.create", "tar.create"] {
        assert_eq!(
            transfer(p, op, "src", "out").unwrap_err().code,
            "PERMISSION_DENIED"
        );
        assert!(!p.join("out").exists());
    }
}
