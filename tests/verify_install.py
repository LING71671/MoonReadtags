"""Exercise the documented Mooncakes installation in a fresh consumer module."""
from __future__ import annotations

import argparse
import re
import subprocess
import tempfile
from pathlib import Path
from zipfile import ZipFile


def stage_package(root, workspace, release):
    version = release.split("@")[1]
    package = root / "_build" / "publish" / f"LING71671-readtags-{version}.zip"
    if not package.is_file():
        raise SystemExit(f"Run moon package first. Missing {package.name}")
    required = {"moon.mod", "moon.pkg", "LICENSE", "UNICODE-LICENSE.txt", "casefold_data.mbt",
                "tools/generate_casefold.py", "README.md", "API.mbt.md", "PROTOCOL.md",
                "CHANGELOG.md", "pkg.generated.mbti", "cmd/main/moon.pkg", "examples/demo.jsonl",
                "cmd/main/cli_wbtest.mbt", "cmd/main/files_wbtest.mbt", "examples/demo.tags",
                "examples/sorted.tags", "examples/neovim.lua", "tests/verify_session.py",
                "tests/verify_cli.py", "tests/browser_checks.js", "tests/verify_install.py"}
    with ZipFile(package) as archive:
        names = set(archive.namelist())
        if len(names) != len(archive.infolist()):
            raise SystemExit("Duplicate path in package.")
        if not required.issubset(names):
            raise SystemExit(f"Missing package files: {sorted(required - names)}")
        if (root / ".git").exists():
            tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=root)
            expected = {p for p in tracked.decode("utf-8").split("\0")
                        if p and p != "AGENTS.md" and not p.startswith(".")}
            if names != expected:
                raise SystemExit(f"Package differs from public source files. "
                                 f"Missing {sorted(expected - names)}, extra {sorted(names - expected)}")
        for name in names:
            path = Path(name)
            if (path.is_absolute() or path.drive or name in {"moon-local.ps1", "AGENTS.md"}
                    or any(part.startswith(".") or part == "_build" for part in path.parts)):
                raise SystemExit(f"Unexpected local path in package: {name}")
            if archive.read(name) != (root / path).read_bytes():
                raise SystemExit(f"Out-of-date packaged file: {name}")
        archive.extractall(workspace / "release")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--native", action="store_true", help="also run the native backend")
    parser.add_argument("--local", action="store_true", help="test the local moon package archive")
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
        workspace = Path(folder)
        project = workspace / "consumer"
        project.mkdir()

        def moon(*command):
            subprocess.run(["moon", *command], cwd=project, check=True, timeout=120)

        manifest = 'name = "local/readtags_smoke"\nversion = "0.1.0"\npreferred_target = "wasm"\n'
        if args.local:
            stage_package(root, workspace, release[1])
            manifest += f'import {{\n  "{release[1]}",\n}}\n'
        (project / "moon.mod").write_text(manifest, encoding="utf-8")
        (project / "moon.pkg").write_text(imports[1], encoding="utf-8")
        (project / "examples_test.mbt").write_text("\n".join(intro + usage), encoding="utf-8")
        if args.local:
            subprocess.run(["moon", "work", "init", "release", "consumer"],
                           cwd=workspace, check=True, timeout=30)
        else:
            moon("add", release[1])
        moon("tree")
        moon("check", "--deny-warn")
        moon("test", "examples_test.mbt", "--target", "wasm", "--deny-warn")
        if args.native:
            moon("test", "examples_test.mbt", "--target", "native", "--deny-warn")
        source = "the local package" if args.local else "Mooncakes"
        print(f"PASS: {len(intro) + len(usage)} examples using {release[1]} from {source}.")


if __name__ == "__main__":
    main()
