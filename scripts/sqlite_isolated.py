"""Run the Linux release in a minimal container without SQLite or a shell.

Docker and Python belong to the CI host. Build the image locally from only
the executable, its loader and libraries, and the script under test.
"""
import io
import json
from pathlib import Path
import subprocess
import tarfile

REPO = Path(__file__).resolve().parents[1]
BINARY = REPO / "target/release/roverlang"


def rootfs():
    # Preserve the loader's absolute paths and copy symlink targets as bytes.
    # No package manager, host directories or base image enter the container.
    report = subprocess.check_output(["ldd", BINARY], text=True)
    assert "sqlite" not in report.lower() and "not found" not in report, report
    libraries = {token for token in report.split() if token.startswith("/")}
    assert libraries, report
    data = io.BytesIO()
    with tarfile.open(fileobj=data, mode="w", dereference=True) as image:
        for lib in sorted(libraries):
            image.add(lib, arcname=lib.lstrip("/"), recursive=False)
        image.add(BINARY, arcname="roverlang")
        image.add(REPO / "examples/sqlite.lua", arcname="sqlite.lua")
    print("Runtime libraries", sorted(libraries))
    return data.getvalue()


def verify():
    image = subprocess.check_output(["docker", "image", "import", "-"], input=rootfs()).decode().strip()
    try:
        # Grant only disposable memory-backed storage. The Lua example checks
        # bound values, a failed transaction, rollback and a subsequent commit.
        data = subprocess.check_output([
            "docker", "run", "--rm", "--network=none", "--read-only",
            "--cap-drop=ALL", "--security-opt=no-new-privileges",
            "--user=65534:65534", "--tmpfs=/work:rw,mode=1777", "--workdir=/work",
            image, "/roverlang", "--allow-db-read=tasks.db", "--allow-db-write=tasks.db",
            "run", "/sqlite.lua",
        ], timeout=30)
        assert json.loads(data) == [{"id": 1, "name": "Review O'Brien's build 雪", "done": 1}]
        print("SQLite persistence and rollback passed without a system SQLite installation")
    finally:
        subprocess.run(["docker", "image", "rm", image], check=True)


if __name__ == "__main__":
    verify()
