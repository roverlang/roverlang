"""Verify the detached manifest with a separately trusted PEM public key."""

import argparse
import hashlib
from pathlib import Path
import subprocess


def verify(archive, public):
    """Authenticate the manifest first. Never use a filename supplied by a manifest."""
    manifest = archive.with_suffix(".sha256")
    signature = archive.with_suffix(".sig")
    # Verify the same bytes we compare below. Bound this small, one-entry file.
    with manifest.open("rb") as stream:
        signed = stream.read(1025)
    if len(signed) > 1024:
        raise ValueError("Oversized manifest")
    subprocess.run(
        ["openssl", "dgst", "-sha256", "-verify", public, "-signature", signature],
        input=signed,
        capture_output=True,
        check=True,
        timeout=15,
    )
    digest = hashlib.sha256()
    with archive.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    if signed != f"{digest.hexdigest()}  {archive.name}\n".encode():
        raise ValueError("Archive name or contents do not match the signed manifest")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument(
        "--key", type=Path, required=True, help="Independently trusted public key"
    )
    options = parser.parse_args()
    verify(options.archive, options.key)
    print("Archive matches the manifest signed by the supplied key")
