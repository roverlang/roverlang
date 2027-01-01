"""Exercise the shared manifest path with real private ZIPs and a temporary P-256 key."""

import hashlib
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import tomllib

import release_set as release


def rehearse(source, approval):
    version = tomllib.loads((release.notices.ROOT / "Cargo.toml").read_text())[
        "package"
    ]["version"]
    if version not in ("1.0.0-rc.2", "1.0.0-rc.3", "1.0.0-rc.4"):
        raise ValueError("Only private release rehearsals allowed")
    names = [
        n.replace("1.0.0", version).replace(".zip", "-test.zip") for n in release.NAMES
    ]
    exercise(source, approval, names, version)


def exercise(source, approval, names, version):
    """Also used for one native test package while the matrix is running."""
    with tempfile.TemporaryDirectory() as work:
        folder = Path(work)
        for name in names:
            shutil.copyfile(source / name, folder / name)
        entries = release.check_set(folder, approval, names)
        # Keep the production inspection guard intact even during rehearsals.
        for path in entries:
            try:
                release.inspect(path)
            except ValueError as exc:
                if str(exc) != "Stable Roverlang lockfile required":
                    raise
            else:
                raise ValueError("Candidate passed stable guard")
        release.validate(entries, True, version)

        def openssl(*args):
            return subprocess.check_output(["openssl", *args], timeout=15)

        private, public = folder / "temporary.key", folder / "temporary.pem"
        openssl("ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", private)
        openssl("pkey", "-in", private, "-pubout", "-out", public)
        pin = hashlib.sha256(
            openssl("pkey", "-in", private, "-pubout", "-outform", "DER")
        ).hexdigest()
        for path in entries:
            openssl(
                "dgst",
                "-sha256",
                "-sign",
                private,
                "-out",
                path.with_suffix(".sig"),
                path.with_suffix(".sha256"),
            )
        entries = release.check_set(folder, approval, names)
        release.verify_set(entries, public, pin)
        release.validate(entries, False, version)
        print(
            version,
            len(names),
            "ZIPs passed preparation, stable refusal, test signing and verification",
        )


if __name__ == "__main__":
    rehearse(Path(sys.argv[1]), Path(sys.argv[2]))
