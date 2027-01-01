"""Collect approved upstream texts. Never silently accept a changed notice set."""

import hashlib
import json
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
REVIEW = ROOT / "docs/notice-review.json"
LEGAL = re.compile(r"licen[cs]e|copying|copyright|notice|^patents", re.I)


def digest(content):
    return hashlib.sha256(content).hexdigest()


def texts(name, folder, mlua):
    # mlua-sys declares the same upstream license but ships no separate text.
    if name == "mlua-sys":
        folder = mlua
    result = {}
    for path in sorted(folder.rglob("*")):
        if LEGAL.search(path.name) and path.is_file():
            if path.is_symlink():
                raise ValueError(f"Unexpected link in {name}")
            result[path.relative_to(folder).as_posix()] = path.read_bytes()
    if not result:
        raise ValueError(f"Missing license for {name}")
    # These notices are embedded in upstream source rather than separate files.
    if name == "lua-src":
        (header,) = folder.glob("lua-5.5.*/lua.h")
        result["lua.h"] = header.read_bytes()
    elif name == "aws-lc-sys":
        header = (
            folder
            / "aws-lc/third_party/jitterentropy/jitterentropy-library/jitterentropy.h"
        )
        block, end, _ = header.read_bytes().partition(b"*/")
        if not end or b"Redistribution" not in block:
            raise ValueError("Check upstream Jitter Entropy attribution")
        result["jitterentropy-notice.txt"] = block + end + b"\n"
    elif name == "libsqlite3-sys":
        with (folder / "sqlite3/sqlite3.c").open("rb") as source:
            prefix = source.read(8192)
        start = prefix.index(b"** The author disclaims copyright")
        stop = prefix.index(b"***", start)
        result["sqlite-notice.txt"] = prefix[start:stop]
    return result


def include(archive, package, mlua, reviewed):
    name = package["name"]
    key = f"{name}-{package['version']}"
    files = texts(name, Path(package["manifest_path"]).parent, mlua)
    hashes = {p: digest(data) for p, data in files.items()}
    if reviewed.get(key) != {"license": package["license"], "files": hashes}:
        raise ValueError(f"Review required for {key} and its notice files")
    for path, data in files.items():
        archive.writestr(f"notices/{key}/{path}", data)
    return hashes


def rust_library(archive):
    # Match the actual toolchain, including standard library contributors.
    sysroot = subprocess.check_output(
        ["rustc", "--print", "sysroot"], text=True
    ).strip()
    folder = Path(sysroot) / "share/doc/rust"
    notice = folder / "COPYRIGHT-library.html"
    if not notice.is_file():
        raise RuntimeError("Install rust-docs for the selected Rust toolchain")
    archive.write(notice, "notices/rust/COPYRIGHT-library.html")
    for name in ("Apache-2.0.txt", "MIT.txt", "LLVM-exception.txt"):
        archive.write(folder / "licenses" / name, "notices/rust/licenses/" + name)
    archive.writestr(
        "notices/rust/version.txt", subprocess.check_output(["rustc", "-Vv"])
    )


def verify(archive):
    """Compare packaged bytes to the reviewed inputs, not just self-reported hashes."""
    approved = json.loads(REVIEW.read_text(encoding="utf-8"))
    seen = set()
    for package in json.loads(archive.read("inventory.json")):
        key = f"{package['name']}-{package['version']}"
        if key in seen or approved[key]["license"] != package["license"]:
            raise ValueError(f"Inventory mismatch for {key}")
        seen.add(key)
        for path, expected in approved[key]["files"].items():
            if digest(archive.read(f"notices/{key}/{path}")) != expected:
                raise ValueError(f"Changed packaged notice for {key}")
    if not seen or not archive.read("notices/rust/COPYRIGHT-library.html"):
        raise ValueError("Missing notice inventory")
    # Detect dropped inventory rows, even if the corresponding texts disappear too.
    targets = json.loads(REVIEW.with_name("notice-targets.json").read_text())
    target = "-".join(Path(archive.filename).stem.removesuffix("-test").split("-")[-2:])
    if targets.get(target) != digest("\n".join(sorted(seen)).encode()):
        raise ValueError(f"Unreviewed dependency set on {target}")
    # All six 1.100.1 distributions were compared with the upstream toolchain.
    # Require explicit re-review when a compiler update changes attribution.
    reviewed = json.loads((ROOT / "docs/rust-notices.json").read_text())
    for name, expected in reviewed.items():
        if digest(archive.read(name)) != expected:
            raise ValueError(f"Unreviewed Rust attribution {name}")
    if not archive.read("notices/rust/version.txt").startswith(b"rustc 1.100.1 "):
        raise ValueError("Unreviewed compiler")
