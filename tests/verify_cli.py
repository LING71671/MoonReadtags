"""Run the built MoonBit CLI against independent data and reference tools."""
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BINARY = ROOT / "_build/wasm/debug/build/cmd/main/main.wasm"


def process(*args, cwd=ROOT, data=b"", fail=False):
    result = subprocess.run([str(arg) for arg in args], cwd=cwd, input=data,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            timeout=45, check=False)
    if (result.returncode == 0) == fail:
        raise AssertionError((args, result.returncode,
                              result.stderr.decode("utf-8", "replace")[:700],
                              result.stdout.decode("utf-8", "replace")[:350]))
    return result.stdout


def run(*args, **options):
    return process("moonrun", BINARY, "--", *args, **options).decode("utf-8")


if not BINARY.is_file():
    raise SystemExit("Run moon build --target wasm first.")


with tempfile.TemporaryDirectory(prefix="readtags-") as temp:
    folder = Path(temp)
    (folder / "one.c").write_text(
        "static int lookup(int x) { return x; }\n"
        "int lookup_all(void) { return lookup(1); }\n", encoding="utf-8")
    (folder / "two.c").write_text(
        "static int lookup(void) { return 2; }\n"
        "int answer(void) { return lookup(); }\n", encoding="utf-8")
    path = folder / "tags"
    process("ctags", "--options=NONE", "--output-format=u-ctags",
            "--fields=+nK", "--sort=yes", "-f", path, "one.c", "two.c", cwd=folder)
    for query in (["-l"], ["lookup"], ["-p", "look"], ["-i", "LOOKUP"]):
        output = process("readtags", "-t", path, *query).decode("utf-8")
        expected = [line.split("\t")[:2] for line in output.splitlines() if line]
        args = ["list", path] if query == ["-l"] else ["find", path, query[-1]]
        if "-p" in query:
            args.append("--prefix")
        if "-i" in query:
            args.append("--ignore-case")
        hits = json.loads(run(*args))
        assert [[x["name"], x["file"]] for x in hits] == expected, (query, hits, expected)
        assert all(x["fields"]["line"].isdigit() for x in hits)
    stats = json.loads(run("stats", path))
    assert (stats["definitions"], stats["files"], stats["symbols"]) == (4, 2, 3)
    path.write_text("invalid-entry\n", encoding="utf-8")
    assert run("list", path, fail=True) == ""
print("PASS: Universal Ctags and readtags agree on all four query modes.")
