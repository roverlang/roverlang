"""Recheck immutable RC1 ZIPs. Never create or sign a stable artifact."""

import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1] / "scripts"))
import notices
import release_set


def check(archives):
    """Use a private working copy so original test signatures remain intact."""
    rust = (
        Path(
            subprocess.check_output(["rustc", "--print", "sysroot"], text=True).strip()
        )
        / "share/doc/rust"
    )
    version = subprocess.check_output(["rustc", "-V"], text=True).strip()
    if not version.startswith("rustc 1.100.1 "):
        raise ValueError("Select the reviewed Rust 1.100.1 toolchain with rust-docs")
    records = json.loads((HERE / "archive-hashes.json").read_text())
    expected = {
        name.replace("roverlang-1.0.0-", "roverlang-1.0.0-rc.1-").replace(
            ".zip", "-test.zip"
        )
        for name in release_set.NAMES
    }
    if (
        len(records) != 6
        or {f"roverlang-1.0.0-rc.1-{t}-test.zip" for t, _, _ in records} != expected
    ):
        raise ValueError("Unexpected target list")
    with tempfile.TemporaryDirectory() as work:
        folder = Path(work)
        entries = {}
        for target, count, digest in records:
            original = archives / f"roverlang-1.0.0-rc.1-{target}-test.zip"
            path = folder / original.name
            shutil.copyfile(original, path)
            if notices.digest(path.read_bytes()) != digest:
                raise ValueError(f"Unreviewed bytes for {target}")
            with zipfile.ZipFile(path) as archive:
                notices.verify(archive)
                if len(json.loads(archive.read("inventory.json"))) != count:
                    raise ValueError("Inventory count mismatch")
                if (
                    archive.read("notices/rust/version.txt").decode().splitlines()[0]
                    != version
                ):
                    raise ValueError("Compiler mismatch")
                for name in [
                    "COPYRIGHT-library.html",
                    "licenses/Apache-2.0.txt",
                    "licenses/MIT.txt",
                    "licenses/LLVM-exception.txt",
                ]:
                    if (
                        archive.read("notices/rust/" + name)
                        != (rust / name).read_bytes()
                    ):
                        raise ValueError(
                            f"Rust attribution mismatch for {target}/{name}"
                        )
            try:
                release_set.inspect(path)
            except ValueError as exc:
                if str(exc) != "Stable Roverlang lockfile required":
                    raise
            else:
                raise ValueError("RC passed stable inspection")
            entries[path] = f"{digest}  {path.name}\n".encode()

        # Exercise the production verifier with a common throwaway identity.
        # Inputs keep their explicit RC and test names throughout.
        def openssl(*args):
            return subprocess.check_output(["openssl", *args], timeout=15)

        private, public = folder / "temporary.key", folder / "temporary.pem"
        openssl("ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", private)
        openssl("pkey", "-in", private, "-pubout", "-out", public)
        pin = notices.digest(
            openssl("pkey", "-in", private, "-pubout", "-outform", "DER")
        )
        for path, entry in entries.items():
            path.with_suffix(".sha256").write_bytes(entry)
            openssl(
                "dgst",
                "-sha256",
                "-sign",
                private,
                "-out",
                path.with_suffix(".sig"),
                path.with_suffix(".sha256"),
            )
        release_set.verify_set(entries, public, pin)
    print(
        "Verified six RC digests, crate and compiler notices, stable rejection and disposable P-256 signatures"
    )


if __name__ == "__main__":
    check(Path(sys.argv[1]))
