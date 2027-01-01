"""Gate a stable six-archive release against an independently approved SHA256SUMS."""

import argparse
import hashlib
from pathlib import Path
import subprocess
import zipfile

import notices
import sbom
from verify_package import verify

NAMES = sorted(
    f"roverlang-1.0.0-{system}-{arch}.zip"
    for system in ("macos", "linux", "windows")
    for arch in ("arm64", "x86_64")
)


def check_set(folder, approval, names=NAMES):
    """Check all six inputs before creating even the first signing request."""
    if sorted(p.name for p in folder.iterdir() if p.suffix.lower() == ".zip") != names:
        raise ValueError("Expected exactly the six expected archives")
    files = [folder / name for name in names]
    entries = {}
    for path in files:
        if path.is_symlink() or not path.is_file():
            raise ValueError("Require regular archives")
        entries[path] = f"{notices.digest(path.read_bytes())}  {path.name}\n".encode()
    if b"".join(entries.values()) != approval.read_bytes():
        raise ValueError("Archives differ from the approved release")
    return entries


def inspect(path, version="1.0.0"):
    # Approval is the trust boundary. Read no ZIP contents until hashes match.
    import tomllib

    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        if len(names) != len(set(names)) or archive.testzip() is not None:
            raise ValueError("Duplicate or corrupt entry")
        executable = "roverlang.exe" if "-windows-" in path.name else "roverlang"
        if not archive.getinfo(executable).file_size:
            raise ValueError("Empty executable")
        for item in [
            "LICENSE",
            "Cargo.lock",
            "docs/notice-review.json",
            "docs/notice-targets.json",
        ]:
            if archive.read(item).replace(b"\r\n", b"\n") != (
                notices.ROOT / item
            ).read_bytes().replace(b"\r\n", b"\n"):
                raise ValueError(f"{item} differs from the reviewed checkout")
        locked = tomllib.loads(archive.read("Cargo.lock").decode())
        if [p["version"] for p in locked["package"] if p["name"] == "roverlang"] != [
            version
        ]:
            raise ValueError("Stable Roverlang lockfile required")
        notices.verify(archive)
        sbom.verify(archive)


def verify_set(entries, public, pin):
    der = subprocess.check_output(
        ["openssl", "pkey", "-pubin", "-in", public, "-outform", "DER"], timeout=15
    )
    if hashlib.sha256(der).hexdigest() != pin:
        raise ValueError("Unexpected publisher")
    for path in entries:
        verify(path, public)


def validate(entries, prepare, version="1.0.0"):
    """Inspect every ZIP before creating any manifest. Stable CLI pins 1.0.0."""
    for path in entries:
        inspect(path, version)
    if prepare:
        if any(
            p.with_suffix(ext).exists() for p in entries for ext in (".sha256", ".sig")
        ):
            raise ValueError("Use a fresh signing directory")
        for path, message in entries.items():
            with path.with_suffix(".sha256").open("xb") as stream:
                stream.write(message)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["prepare", "verify"])
    parser.add_argument("folder", type=Path)
    parser.add_argument("approval", type=Path)
    parser.add_argument("--key", type=Path)
    parser.add_argument("--pin")
    args = parser.parse_args()
    entries = check_set(args.folder, args.approval)
    if args.action == "verify":
        if not args.key or not args.pin:
            parser.error("Verification requires --key and --pin")
        verify_set(entries, args.key, args.pin)
    validate(entries, args.action == "prepare")
    print(args.action, "passed for all six packages")
