"""CycloneDX 1.6 inventory of resolved build and runtime crates for one ZIP."""

import hashlib
import json
import tomllib
from urllib.parse import quote


def document(records, lock, binary, target):
    # Source archive checksums identify crates. The application hash identifies
    # the executable itself, which excludes its enclosing ZIP and this document.
    packages = tomllib.loads(lock.decode())["package"]
    checks = {
        (p["name"], p["version"]): p["checksum"] for p in packages if "checksum" in p
    }
    (version,) = [p["version"] for p in packages if p["name"] == "roverlang"]
    components = []
    for row in sorted(records, key=lambda item: (item["name"], item["version"])):
        name, v = row["name"], row["version"]
        purl = f"pkg:cargo/{name}@{quote(v, safe='')}"
        components.append(
            {
                "type": "library",
                "bom-ref": purl,
                "purl": purl,
                "name": name,
                "version": v,
                "hashes": [{"alg": "SHA-256", "content": checks[name, v]}],
                "licenses": [{"expression": row["license"].replace("/", " OR ")}],
            }
        )
    return {
        "bomFormat": "CycloneDX",
        "specVersion": "1.6",
        "version": 1,
        "metadata": {
            "component": {
                "type": "application",
                "name": "roverlang",
                "version": version,
                "licenses": [{"license": {"id": "BSD-3-Clause"}}],
                "hashes": [
                    {"alg": "SHA-256", "content": hashlib.sha256(binary).hexdigest()}
                ],
                "properties": [{"name": "roverlang:target", "value": target}],
            }
        },
        "components": components,
    }


def verify(archive):
    # Derive the target from the compiler report rather than trusting the BOM.
    (host,) = [
        s[6:]
        for s in archive.read("notices/rust/version.txt").decode().splitlines()
        if s.startswith("host: ")
    ]
    exe = "roverlang.exe" if "windows" in host else "roverlang"
    expected = document(
        json.loads(archive.read("inventory.json")),
        archive.read("Cargo.lock"),
        archive.read(exe),
        host,
    )
    if json.loads(archive.read("sbom.cdx.json")) != expected:
        raise ValueError("SBOM differs from package inputs")
