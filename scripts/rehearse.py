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

import workflows

ROOT = Path(__file__).resolve().parents[1]
NAME = "roverlang.exe" if os.name == "nt" else "roverlang"
BIN = ROOT / "target/release" / NAME
OUT = ROOT / "target/rehearsal"


def capture(*args):
    return subprocess.check_output(args, cwd=ROOT, timeout=90, text=True).strip()


def inventory(archive):
    """Match resolved build and runtime crates against local Cargo sources."""
    target = capture("rustc", "-vV").split("host: ")[1].splitlines()[0]
    meta = json.loads(capture("cargo", "metadata", "--offline", "--locked",
                              "--format-version", "1", "--filter-platform", target))
    deps = capture("cargo", "tree", "--offline", "--locked", "--prefix", "none",
                   "--edges", "normal,build", "--format", "{p}")
    expected = {tuple(line.split()[:2]) for line in deps.splitlines()
                if not line.startswith("roverlang ")}
    packages = meta["packages"]
    mlua = next(Path(p["manifest_path"]).parent for p in packages if p["name"] == "mlua")
    records = []
    for package in packages:
        name, version = package["name"], package["version"]
        key = (name, "v" + version)
        if key not in expected:
            continue
        expected.remove(key)
        folder = Path(package["manifest_path"]).parent
        # Both bindings come from the mlua repository. Include its license
        # also for the low-level crate whose tarball omits the root file.
        if name == "mlua-sys":
            folder = mlua
        texts = sorted(f for f in folder.iterdir() if f.is_file() and any(
            word in f.name.upper() for word in ("LICENCE", "LICENSE", "COPYING", "NOTICE")))
        if not texts:
            raise RuntimeError(f"Check license sources for {name} {version}")
        for f in texts:
            archive.write(f, f"notices/{name}-{version}/{f.name}")
        if name == "lua-src":
            header, = folder.glob("lua-5.5.*/lua.h")
            archive.write(header, "notices/lua/lua.h")
        records.append({k: package[k] for k in ("name", "version", "license", "repository")})
    assert not expected, expected
    archive.writestr("inventory.json", json.dumps(records, indent=2))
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
    verify = ["openssl", "dgst", "-sha256", "-verify", public, "-signature", signature]
    capture(*verify, manifest)
    damaged = work / "damaged"
    damaged.write_bytes(manifest.read_bytes() + b"x")
    assert subprocess.run([*verify, damaged], capture_output=True, timeout=10).returncode != 0
    assert hashlib.sha256(archive.read_bytes()).hexdigest() == manifest.read_text().split()[0]


def rehearse(work):
    version = capture(BIN, "--version").split()[1]
    system = capture(BIN, "system", "os")
    arch = capture(BIN, "system", "arch")
    OUT.mkdir(exist_ok=True)
    artifact = OUT / f"roverlang-{version}-{system}-{arch}-test.zip"
    with zipfile.ZipFile(artifact, "w", zipfile.ZIP_DEFLATED, strict_timestamps=False) as z:
        for path in [BIN, ROOT / "LICENSE", ROOT / "README.md", ROOT / "Cargo.lock"]:
            z.write(path, path.name)
        for folder in ("examples", "docs"):
            for path in sorted((ROOT / folder).rglob("*")):
                if path.is_file():
                    z.write(path, path.relative_to(ROOT))
        inventory(z)
    sign(artifact, work)
    fresh = work / "fresh"
    with zipfile.ZipFile(artifact) as z:
        assert z.testzip() is None
        z.extractall(fresh)
    installed = fresh / NAME
    installed.chmod(0o755)
    assert installed.read_bytes() == BIN.read_bytes()
    env = {"PATH": ""}
    if os.name == "nt":
        env["SystemRoot"] = os.environ["SystemRoot"]

    def run(*args):
        return subprocess.check_output([installed, *args], cwd=fresh, env=env, timeout=15)

    assert run("--version").decode().strip() == "roverlang " + version
    assert json.loads(run("api", "--json")) == json.loads(
        (fresh / "docs/api-v1.json").read_text(encoding="utf-8"))["operations"]
    assert json.loads(run("run", "examples/workflow.lua", "--input-json", '{"count":3}',
                          "--", "stage"))["result"] == {"target": "stage", "count": 3}
    workflows.verify(installed)
    if len(sys.argv) > 1:
        previous = Path(sys.argv[1]).resolve()
        active = work / "active"
        active.mkdir()
        shutil.copy2(previous, active / NAME)
        installed = active / NAME
        old = run("--version")
        assert old != run_version(version)
        backup = active / "rollback"
        installed.replace(backup)
        shutil.copy2(fresh / NAME, installed)
        assert run("--version") == run_version(version)
        backup.replace(installed)
        assert run("--version") == old
        print("Upgrade and rollback verified", old.decode().strip())
    print("REHEARSAL", artifact.name, "passed")


def run_version(version):
    return f"roverlang {version}\n".encode()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as path:
        rehearse(Path(path))
