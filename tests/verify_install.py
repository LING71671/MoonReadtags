"""Exercise the documented Mooncakes installation in a fresh consumer module."""
from __future__ import annotations

import argparse
import re
import subprocess
import tempfile
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--native", action="store_true", help="also run the native backend")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    readme = (root / "README.md").read_text(encoding="utf-8")
    api = (root / "API.mbt.md").read_text(encoding="utf-8")
    release = re.search(r"^moon add (LING71671/readtags@\d+\.\d+\.\d+)$", readme, re.MULTILINE)
    imports = re.search(r'^```moonbit\n(import \{[^}]+\} for "test"\n)```', readme, re.MULTILINE)
    examples = re.compile(r"^```mbt check\n(.*?)^```", re.MULTILINE | re.DOTALL)
    intro, usage = examples.findall(readme), examples.findall(api)
    if not (release and imports and intro and usage):
        raise SystemExit("Expected an installation command, test imports and runnable examples.")

    with tempfile.TemporaryDirectory(prefix="readtags-consumer-") as folder:
        project = Path(folder)

        def moon(*command):
            subprocess.run(["moon", *command], cwd=project, check=True, timeout=120)

        (project / "moon.mod").write_text(
            'name = "local/readtags_smoke"\nversion = "0.1.0"\npreferred_target = "wasm"\n',
            encoding="utf-8",
        )
        (project / "moon.pkg").write_text(imports[1], encoding="utf-8")
        (project / "examples_test.mbt").write_text("\n".join(intro + usage), encoding="utf-8")
        moon("add", release[1])
        moon("tree")
        moon("check", "--deny-warn")
        moon("test", "--target", "wasm", "--deny-warn")
        if args.native:
            moon("test", "--target", "native", "--deny-warn")
        print(f"PASS: {len(intro) + len(usage)} examples using {release[1]} from Mooncakes.")


if __name__ == "__main__":
    main()
