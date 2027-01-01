"""Prove the packager fails closed when an archive loses reviewed attribution."""

import json
import unittest
import zipfile

import notices
import sbom
import rehearse_set
from pathlib import Path


class Overlay:
    """Replace one ZIP entry in memory without modifying a retained candidate."""

    def __init__(self, source, path, replacement):
        self.filename = source.filename
        self.source = source
        self.path = path
        self.replacement = replacement

    def read(self, name):
        if name != self.path:
            return self.source.read(name)
        if self.replacement is None:
            raise KeyError(name)
        return self.replacement


class NoticeTests(unittest.TestCase):
    def test_integrity(self):
        packages = list(
            (notices.ROOT / "target/rehearsal").glob("roverlang-*-test.zip")
        )
        self.assertTrue(packages, "Run scripts/rehearse.py first")
        with zipfile.ZipFile(
            max(packages, key=lambda p: p.stat().st_mtime_ns)
        ) as archive:
            path = Path(archive.filename)
            version = path.name.split("-")[1] + "-" + path.name.split("-")[2]
            rehearse_set.exercise(
                path.parent, path.with_suffix(".sha256"), [path.name], version
            )
            notices.verify(archive)
            sbom.verify(archive)
            with self.assertRaises(ValueError):
                sbom.verify(Overlay(archive, "sbom.cdx.json", b"{}"))
            with self.assertRaises(ValueError):
                notices.verify(
                    Overlay(archive, "notices/rust/licenses/MIT.txt", b"changed")
                )
            path = next(n for n in archive.namelist() if n.endswith("/fiat/LICENSE"))
            with self.assertRaises(ValueError):
                notices.verify(Overlay(archive, path, b"changed"))
            with self.assertRaises(KeyError):
                notices.verify(Overlay(archive, path, None))
            inventory = json.loads(archive.read("inventory.json"))
            for entries in [inventory[1:], inventory + inventory[:1]]:
                with self.assertRaises(ValueError):
                    notices.verify(
                        Overlay(archive, "inventory.json", json.dumps(entries))
                    )


if __name__ == "__main__":
    unittest.main()
