"""Exercise the detached P-256 format with disposable local keys only."""

import subprocess
from pathlib import Path
import tempfile
import unittest

from release_set import NAMES, check_set, verify_set, notices


class ReleaseTests(unittest.TestCase):
    def test_interoperability(self):
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            approval = folder / "SHA256SUMS"
            private = folder / "temporary.key"
            public = folder / "temporary.pem"

            def openssl(*args):
                return subprocess.check_output(["openssl", *args], timeout=15)

            openssl(
                "ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", private
            )
            der = openssl("pkey", "-in", private, "-pubout", "-outform", "DER")
            pin = notices.digest(der)
            openssl("pkey", "-in", private, "-pubout", "-out", public)
            with approval.open("wb") as stream:
                for name in NAMES:
                    path = folder / name
                    path.write_bytes(name.encode())
                    message = f"{notices.digest(path.read_bytes())}  {name}\n".encode()
                    stream.write(message)
                    path.with_suffix(".sha256").write_bytes(message)
                    openssl(
                        "dgst",
                        "-sha256",
                        "-sign",
                        private,
                        "-out",
                        path.with_suffix(".sig"),
                        path.with_suffix(".sha256"),
                    )
            entries = check_set(folder, approval)
            verify_set(entries, public, pin)
            with self.assertRaises(ValueError):
                verify_set(entries, public, "0" * 64)
            path.with_suffix(".sig").write_bytes(
                (folder / NAMES[0]).with_suffix(".sig").read_bytes()
            )
            with self.assertRaises(subprocess.CalledProcessError):
                verify_set(entries, public, pin)
            path.write_bytes(b"changed")
            with self.assertRaises(ValueError):
                check_set(folder, approval)
            path.rename(folder / "candidate-test.zip")
            with self.assertRaises(ValueError):
                check_set(folder, approval)


if __name__ == "__main__":
    unittest.main()
