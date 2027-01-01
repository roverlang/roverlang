"""Build the pinned prior revision on this runner. Preserve it before Cargo relinks."""

import os
from pathlib import Path
import shutil
import subprocess

target = Path("target").resolve()
name = "roverlang.exe" if os.name == "nt" else "roverlang"
subprocess.run(
    [
        "cargo",
        "build",
        "--locked",
        "--release",
        "--manifest-path",
        target / "predecessor/Cargo.toml",
        "--target-dir",
        target,
    ],
    check=True,
)
(target / "previous").mkdir(exist_ok=True)
shutil.copy2(target / "release" / name, target / "previous" / name)
