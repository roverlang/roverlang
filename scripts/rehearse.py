"""Build a private rehearsal archive. No publishing or production keys.

Usage: python3 scripts/rehearse.py [path-to-previous-executable]
The verifier trusts the key created for this invocation only. Artifacts
under target/rehearsal must never be treated as publisher-signed releases.
"""

import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

import notices
import sbom
import workflows
import standalone
import guide
from verify_package import verify

ROOT = Path(__file__).resolve().parents[1]
NAME = "roverlang.exe" if os.name == "nt" else "roverlang"
BIN = ROOT / "target/release" / NAME
OUT = ROOT / "target/rehearsal"


def capture(*args):
    return subprocess.check_output(args, cwd=ROOT, timeout=90, text=True).strip()


def inventory(archive):
    """Match resolved build and runtime crates against local Cargo sources."""
    target = capture("rustc", "-vV").split("host: ")[1].splitlines()[0]
    meta = json.loads(
        capture(
            "cargo",
            "metadata",
            "--offline",
            "--locked",
            "--format-version",
            "1",
            "--filter-platform",
            target,
        )
    )
    deps = capture(
        "cargo",
        "tree",
        "--offline",
        "--locked",
        "--prefix",
        "none",
        "--edges",
        "normal,build",
        "--format",
        "{p}",
    )
    expected = {
        tuple(line.split()[:2])
        for line in deps.splitlines()
        if not line.startswith("roverlang ")
    }
    packages = meta["packages"]
    mlua = next(
        Path(p["manifest_path"]).parent for p in packages if p["name"] == "mlua"
    )
    records = []
    reviewed = json.loads(notices.REVIEW.read_text(encoding="utf-8"))
    for package in packages:
        name, version = package["name"], package["version"]
        key = (name, "v" + version)
        if key not in expected:
            continue
        expected.remove(key)
        notices.include(archive, package, mlua, reviewed)
        records.append(
            {k: package[k] for k in ("name", "version", "license", "repository")}
        )
    if expected:
        raise ValueError(f"Missing dependency metadata {expected}")
    notices.rust_library(archive)
    archive.writestr("inventory.json", json.dumps(records, indent=2))
    archive.writestr(
        "sbom.cdx.json",
        json.dumps(
            sbom.document(
                records, (ROOT / "Cargo.lock").read_bytes(), BIN.read_bytes(), target
            ),
            indent=2,
        ),
    )
    print("Dependency inventory", target, len(records))


def sign(archive, work):
    """Verify a detached signature and require rejection of changed bytes."""
    manifest = archive.with_suffix(".sha256")
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    manifest.write_bytes(f"{digest}  {archive.name}\n".encode())
    private = work / "test.key"
    public = archive.with_suffix(".test.pub")
    signature = archive.with_suffix(".sig")
    capture("openssl", "genrsa", "-out", private, "2048")
    capture("openssl", "rsa", "-in", private, "-pubout", "-out", public)
    capture("openssl", "dgst", "-sha256", "-sign", private, "-out", signature, manifest)
    verify(archive, public)

    # Reject changes to either file independently before any extraction.
    damaged = work / archive.name
    shutil.copyfile(signature, damaged.with_suffix(".sig"))
    for changed in ("manifest", "archive"):
        damaged.write_bytes(
            archive.read_bytes() + (b"x" if changed == "archive" else b"")
        )
        damaged.with_suffix(".sha256").write_bytes(
            manifest.read_bytes() + (b"x" if changed == "manifest" else b"")
        )
        try:
            verify(damaged, public)
        except (ValueError, subprocess.CalledProcessError):
            continue
        raise RuntimeError(f"Accepted damaged {changed}")


def rehearse(work):
    version = capture(BIN, "--version").split()[1]
    system = capture(BIN, "system", "os")
    arch = capture(BIN, "system", "arch")
    OUT.mkdir(exist_ok=True)
    artifact = OUT / f"roverlang-{version}-{system}-{arch}-test.zip"
    with zipfile.ZipFile(
        artifact, "w", zipfile.ZIP_DEFLATED, strict_timestamps=False
    ) as z:
        z.write(BIN, NAME)
        # Only tracked distribution inputs may enter the archive. Local logs,
        # scratch notes and symlinks are never part of a candidate build.
        files = subprocess.check_output(
            [
                "git",
                "ls-files",
                "-z",
                "--",
                "examples",
                "docs",
                "README.md",
                "CONTRIBUTING.md",
                "LICENSE",
                "Cargo.lock",
                "SECURITY.md",
                "CHANGELOG.md",
                "scripts/verify_package.py",
            ],
            cwd=ROOT,
        )
        for name in files.decode("utf-8").split("\0"):
            if not name:
                continue
            path = ROOT / name
            if path.is_symlink() or not path.is_file():
                raise RuntimeError(f"Expected regular distribution input {name}")
            z.write(path, name)
        inventory(z)
    sign(artifact, work)
    fresh = work / "fresh"
    with zipfile.ZipFile(artifact) as z:
        assert z.testzip() is None
        notices.verify(z)
        sbom.verify(z)
        z.extractall(fresh)
    installed = fresh / NAME
    installed.chmod(0o755)
    assert installed.read_bytes() == BIN.read_bytes()
    env = {"PATH": ""}
    if os.name == "nt":
        env["SystemRoot"] = os.environ["SystemRoot"]

    def run(*args):
        return subprocess.check_output(
            [installed, *args], cwd=fresh, env=env, timeout=15
        )

    assert run("--version").decode().strip() == "roverlang " + version
    assert (
        json.loads(run("api", "--json"))
        == json.loads((fresh / "docs/api-v1.json").read_text(encoding="utf-8"))[
            "operations"
        ]
    )
    assert json.loads(
        run(
            "run", "examples/workflow.lua", "--input-json", '{"count":3}', "--", "stage"
        )
    )["result"] == {"target": "stage", "count": 3}
    # Check all shipped examples and the MCP catalog using the installed
    # bytes. The local verifier owns the fixtures, never the candidate.
    for name in (
        "SECURITY.md",
        "LICENSE",
        "CHANGELOG.md",
        "inventory.json",
        "scripts/verify_package.py",
    ):
        assert (fresh / name).is_file()
    with tempfile.TemporaryDirectory() as isolated:
        standalone.verify(Path(isolated), fresh)
    guide.verify(fresh, installed)
    transcript = [
        dict(
            id=0,
            method="initialize",
            params=dict(
                protocolVersion="2025-11-25",
                capabilities={},
                clientInfo=dict(name="offline", version="1"),
            ),
        ),
        dict(method="notifications/initialized"),
        dict(id=1, method="tools/list"),
        dict(id=2, method="tools/call", params=dict(name="system.os", arguments={})),
    ]
    wire = "".join(json.dumps(dict(jsonrpc="2.0", **r)) + "\n" for r in transcript)
    lines = subprocess.check_output(
        [installed, "--allow-op=system.os", "mcp"],
        cwd=fresh,
        env=env,
        input=wire.encode(),
        timeout=15,
    ).splitlines()
    _, catalog, reply = map(json.loads, lines)
    assert [t["name"] for t in catalog["result"]["tools"]] == ["system.os"]
    assert reply["result"]["structuredContent"] == dict(success=True, result=system)
    # Check both MCP representations and the audit stream. A failed
    # filesystem call must not put caller-provided paths on either channel.
    transcript[-1]["params"] = dict(
        name="fs.read", arguments={"path": "private-marker"}
    )
    wire = "".join(json.dumps(dict(jsonrpc="2.0", **r)) + "\n" for r in transcript)
    denied = subprocess.run(
        [installed, "--audit", "--allow-op=fs.read", "mcp"],
        cwd=fresh,
        env=env,
        input=wire.encode(),
        timeout=15,
        check=True,
        capture_output=True,
    )
    assert b"private-marker" not in denied.stdout + denied.stderr
    failure = json.loads(denied.stdout.splitlines()[-1])["result"]["structuredContent"]
    assert failure["error"]["code"] == "PERMISSION_DENIED"
    assert json.loads(denied.stderr)["status"] == "PERMISSION_DENIED"
    workflows.verify(installed)
    if len(sys.argv) > 1:
        previous = (
            ROOT / "target/previous" / NAME
            if sys.argv[1] == "--upgrade"
            else Path(sys.argv[1]).resolve()
        )
        active = work / "active"
        active.mkdir()
        shutil.copy2(previous, active / NAME)
        installed = active / NAME
        old = run("--version")
        if sys.argv[1] == "--upgrade":
            expected = "1.0.0-rc." + str(int(version.rsplit(".", 1)[1]) - 1)
            if old != run_version(expected):
                raise ValueError(f"Expected upgrade from {expected}, found {old}")
        assert old != run_version(version)
        backup = active / "rollback"
        installed.replace(backup)
        shutil.copy2(fresh / NAME, installed)
        assert run("--version") == run_version(version)
        backup.replace(installed)
        assert run("--version") == old
        assert installed.read_bytes() == previous.read_bytes()
        assert (
            json.loads(run("api", "--json"))
            == json.loads((fresh / "docs/api-v1.json").read_text(encoding="utf-8"))[
                "operations"
            ]
        )
        print("Upgrade and rollback verified", old.decode().strip())
    print("REHEARSAL", artifact.name, "passed")


def run_version(version):
    return f"roverlang {version}\n".encode()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as path:
        rehearse(Path(path))
