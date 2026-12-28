"""Run the built MoonBit CLI against independent data and reference tools."""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import tempfile
from html import unescape
from pathlib import Path

from verify_session import verify_sessions

ROOT = Path(__file__).resolve().parents[1]
arguments = argparse.ArgumentParser(description=__doc__)
arguments.add_argument("--binary", type=Path, help="test this native executable instead of the Wasm build")
arguments.add_argument("--zlib", type=Path, metavar="DIR",
                       help="also check a clean, unpacked zlib 1.3.1 source tree")
options = arguments.parse_args()
if options.binary:
    BINARY = options.binary.resolve()
    CLI = [BINARY]
else:
    BINARY = ROOT / "_build/wasm/debug/build/cmd/main/main.wasm"
    CLI = ["moonrun", BINARY, "--"]


def process(*args, cwd=ROOT, data=b"", fail=False):
    result = subprocess.run([str(arg) for arg in args], cwd=cwd, input=data,
                            capture_output=True, timeout=45, check=False)
    if (result.returncode == 0) == fail:
        raise AssertionError((args, result.returncode,
                              result.stderr.decode("utf-8", "replace")[:700],
                              result.stdout.decode("utf-8", "replace")[:350]))
    if fail:
        assert result.stderr.strip(), ("missing error diagnostic", args)
    return result.stdout


def run(*args, **options):
    return process(*CLI, *args, **options).decode("utf-8")


def reference(path, *query):
    output = process("readtags", "-t", path, *query).decode("utf-8")
    return [line.split("\t")[:2] for line in output.splitlines() if line]


def verify_json_index(root, files):
    if b"+json" not in process("ctags", "--version"):
        print("SKIP: this Ctags build lacks JSON output. The checked-in JSON fixture is still tested.")
        return
    data = process("ctags", "--options=NONE", "--output-format=json", "--extras=+p",
                   "--language-force=C", "--fields=+nleS", "-f", "-", *files, cwd=root)
    objects = [json.loads(line) for line in data.splitlines() if line.strip()]
    entries = [row for row in objects if row["_type"] == "tag"]
    actual = json.loads(run("list", "-", "--input-format", "json", data=data))
    assert entries and len(actual) == len(entries)
    for row, tag in zip(entries, actual):
        assert (tag["name"], tag["file"], tag["kind"]) == (row["name"], row["path"], row["kind"])
        assert tag["address"] == (row.get("pattern") or str(row["line"]))
        expected = {k: str(v) if not isinstance(v, bool) else str(v).lower()
                    for k, v in row.items() if not k.startswith("_")
                    and k not in ("name", "path", "pattern", "kind", "file")}
        if row.get("file"):
            expected["file"] = ""
        assert tag["fields"] == expected, (tag, expected)
    print(f"PASS: {len(actual)} entries match Universal Ctags JSON output.")


def verify_json_cli(examples, functions):
    path = examples / "demo.jsonl"
    opts = ["--input-format", "json"]
    stats = json.loads(run("stats", path, *opts))
    assert stats == {"definitions": 4, "files": 4, "symbols": 3,
                     "by_kind": {"function": 3, "struct": 1}}
    args = ["find", path, "PAR", *opts, "--prefix", "--ignore-case", "--kind", "function"]
    rows = [json.loads(line) for line in run(*args, "--locations", "--jsonl").splitlines()]
    assert rows == [dict(hit, kind="function") for hit in functions]
    local = [*args, "--field", "file=", "--offset", "1", "--limit", "1"]
    assert json.loads(run(*local, "--locations")) == rows[1:2]
    assert '<a href="./src/query.c#L9"' in run(*local, "--html", ".", "--embed-sources", examples)
    assert run("find", path, "parse", *opts, "--sorted", fail=True) == ""
    assert run("list", path, *opts, *opts, fail=True) == ""
    assert run("stats", path, "--input-format", "unknown", fail=True) == ""
    assert run("list", path, fail=True) == ""
    source = path.read_bytes()
    assert run("list", "-", *opts, "--limit", "1", data=source+b"\ninvalid", fail=True) == ""
    long_tag = {"_type": "tag", "name": "λ", "path": "a.c", "line": 7, "note": "来源🎵" * 30000}
    full = b"\xef\xbb\xbf" + json.dumps(long_tag, ensure_ascii=False).encode() + b"\r\n"
    tags = json.loads(run("list", "-", *opts, data=full+source.rstrip()))
    assert len(tags) == 5 and tags[0]["fields"]["note"] == long_tag["note"]


def verify_foldcase(folder):
    # '_' sorts after uppercase Z, but before lowercase a. Repeated folded
    # keys interleave different spellings and span several binary-search probes.
    words = ["A", "a", "a1", "aa", "AA", "aZ", "a_", "Abc", "ABC", "abc",
             "Abcd", "abCd", "b", "Z", "zzz", "ZZ_", "_fn", "_Z", "__"]
    content = "".join(f"int {word}(void) {{ return {i}; }}\n"
                      for i in range(60) for word in words)
    (folder / "words.c").write_text(content, encoding="ascii")
    path = folder / "fold.tags"
    process("ctags", "--options=NONE", "--sort=foldcase", "--fields=+n", "--excmd=number",
            "-f", path, "words.c", cwd=folder)
    assert b"!_TAG_FILE_SORTED\t2\t" in path.read_bytes() and path.stat().st_size > 8192
    for name, opts in [
        ("a", []), ("abc", []), ("AbC", ["--ignore-case"]),
        ("ABC", ["--prefix"]), ("Ab", ["--prefix", "--ignore-case"]),
        ("a_", ["--ignore-case"]), ("ZZ_", ["--ignore-case"]),
        ("_", ["--prefix", "--ignore-case"]), ("_z", ["--ignore-case"]),
        ("ZZZ", ["--ignore-case"]), ("__", []), ("noSuch", ["--ignore-case"]),
    ]:
        args = ["find", path, name, *opts]
        hits = json.loads(run(*args, "--sorted"))
        assert hits == json.loads(run(*args)), (name, opts)
        reference_opts = [short for flag, short in [("--prefix", "-p"), ("--ignore-case", "-i")]
                          if flag in opts]
        assert [[row["name"], row["file"]] for row in hits] == reference(path, *reference_opts, name)
    args = ["find", path, "aB", "--ignore-case", "--prefix", "--offset", "16",
            "--limit", "13", "--kind", "f", "--locations", "--jsonl"]
    assert run(*args, "--sorted") == run(*args)
    print("PASS: foldcase searches agree with full scans and readtags, including '_' and mixed case.")


def verify_pseudo_tags(folder):
    path = folder / "all-metadata.tags"
    source = "examples/src/query.c"
    process("ctags", "--options=NONE", "--pseudo-tags=*", "--extras=+p", "--fields=+n",
            "--sort=yes", "--language-force=C", "-f", path, source)
    assert reference(path, "-l") == [["parse", source]]
    # Some versions only emit this marker for JSON. Also exercise a traditional
    # file with a non-TAG_ pseudo-tag before the sorting declaration.
    if not path.read_bytes().startswith(b"!_JSON_OUTPUT_VERSION\t"):
        path.write_bytes(b"!_JSON_OUTPUT_VERSION\t1.0\t/version/\n" + path.read_bytes())
    assert json.loads(run("stats", path))["definitions"] == 1
    args = ["find", path, "parse", "--locations"]
    assert json.loads(run(*args, "--sorted")) == json.loads(run(*args)) == [
        {"name": "parse", "file": source, "kind": "f", "line": 9}
    ]
    print("PASS: metadata before the sort declaration is excluded from counts and seeks.")


def verify_source_links(page, root, sources, entries, path):
    """Check every offline button against the original C files and tag lines."""
    page = page.replace("\r\n", "\n")
    bodies = re.findall(r'<template id="(src-\d+)">(.*?)</template>', page, re.DOTALL)
    documents = {key: unescape(body) for key, body in bodies}
    assert len(documents) == len(bodies) == len(sources)
    buttons = re.findall(r'data-doc="(src-\d+)" data-line="(\d+)"', page)
    targets = json.loads(run("list", path, "--locations"))
    assert [[t["name"], t["file"]] for t in targets] == entries
    assert page.count('class="code"') == len(buttons) == len(entries)
    files = {}
    for (key, number), tag in zip(buttons, targets):
        filename = tag["file"]
        if filename not in files:
            assert filename in sources, filename
            text = (root / filename).read_text(encoding="utf-8")
            assert documents[key] == text, filename
            files[filename] = (key, len(text.splitlines()))
        expected, count = files[filename]
        assert key == expected and 1 <= int(number) == tag["line"] <= count, tag
    assert set(files) == set(sources)
    print(f"PASS: {len(buttons)} offline line targets and {len(files)} complete sources.")


def verify_pattern_locations(root, path):
    # Use Ctags' own explicit line as the oracle. Removing the field from the
    # same physical rows avoids any generator-dependent resorting or dedup.
    data = path.read_bytes()
    stripped = re.sub(rb"\tline:\d+(?=\t|\r?$)", b"", data, flags=re.MULTILINE)
    assert stripped != data and b"\tline:" not in stripped
    locations = ["list", "-", "--locations"]
    expected = json.loads(run(*locations, data=data))
    bare = json.loads(run(*locations, data=stripped))
    resolved = json.loads(run(*locations, "--resolve-sources", root, data=stripped))
    assert len(resolved) == len(bare) == len(expected)
    recovered = 0
    for original, plain, result in zip(expected, bare, resolved):
        if "line" in result:
            assert original == result, (original, result)
            recovered += int("line" not in plain)
        else:
            assert plain == result
    target = [r for r in resolved if r["name"] == "deflateInit2_" and r["file"] == "deflate.c"]
    assert len(target) == 1 and target[0]["line"] == 379
    assert recovered > len(expected) // 2
    page = run("list", "-", "--html", ".", "--embed-sources", root, data=stripped)
    buttons = re.findall(r'data-line="(\d+)"', page)
    assert [int(line) for line in buttons] == [t.get("line", 0) for t in resolved]
    print(f"PASS: recovered {recovered} source lines with no incorrect jumps.")


def verify_zlib(root):
    """Read a local checkout without writing generated files into it."""
    header = root / "zlib.h"
    if not header.is_file() or '#define ZLIB_VERSION "1.3.1"' not in header.read_text(encoding="utf-8"):
        raise SystemExit(f"--zlib expects the zlib 1.3.1 source directory: {root}")
    sources = sorted(p.relative_to(root).as_posix() for p in root.rglob("*.c") if p.is_file())
    if len(sources) != 41:
        raise SystemExit(f"Expected 41 C sources in a clean zlib 1.3.1 tree, found {len(sources)}")
    verify_json_index(root, sources)
    with tempfile.TemporaryDirectory(prefix="readtags-zlib-") as temp:
        path = Path(temp) / "zlib.tags"
        process("ctags", "--options=NONE", "--language-force=C", "--fields=+n", "--excmd=pattern",
                "--sort=yes", "-f", path, *sources, cwd=root)
        entries = reference(path, "-l")
        stats = json.loads(run("stats", path))
        expected = (len(entries), len({file for _, file in entries}), len({name for name, _ in entries}))
        actual = (stats["definitions"], stats["files"], stats["symbols"])
        assert actual == expected, (actual, expected)
        print(f"zlib 1.3.1: {actual[0]} definitions, {actual[1]} files, {actual[2]} unique names")
        for prefix in ("deflate", "inflate", "gz", "adler", "crc", "zlib"):
            args = ["find", path, prefix, "--prefix"]
            scan = json.loads(run(*args))
            fast = json.loads(run(*args, "--sorted"))
            assert fast == scan, f"sorted and sequential results differ for {prefix}"
            names = reference(path, "-p", prefix)
            assert names and [[r["name"], r["file"]] for r in scan] == names, prefix
            print(f"  {prefix}: {len(scan)} matches")
        base = "https://github.com/madler/zlib/blob/v1.3.1"
        html = run("list", path, "--html", base)
        assert html.count("<tr><td>") == len(entries)
        assert f'<td>deflateInit2_</td><td>f</td><td><a href="{base}/deflate.c#L379"' in html
        assert "deflateInit2_(" in (root / "deflate.c").read_text(encoding="utf-8").splitlines()[378]
        assert "<template" not in html
        offline = run("list", path, "--html", base, "--embed-sources", root)
        verify_source_links(offline, root, sources, entries, path)
        assert 'data-line="379"' in offline and "int ZEXPORT deflateInit2_(" in offline
        verify_pattern_locations(root, path)
        folded = Path(temp) / "foldcase.tags"
        process("ctags", "--options=NONE", "--language-force=C", "--fields=+n",
                "--sort=foldcase", "-f", folded, *sources, cwd=root)
        for prefix in ("DEFLATE", "InFlAtE", "Gz", "ADLER", "CRC", "zLiB"):
            args = ["find", folded, prefix, "--prefix", "--ignore-case"]
            hits = json.loads(run(*args, "--sorted"))
            assert hits == json.loads(run(*args)), prefix
            assert [[t["name"], t["file"]] for t in hits] == reference(folded, "-i", "-p", prefix)
        print("PASS: all six zlib prefixes agree on a foldcase index.")
        print("PASS: zlib prefix queries and deflateInit2_ at deflate.c:379.")


def verify_embedded_sources():
    with tempfile.TemporaryDirectory(prefix="readtags-sources-") as temp:
        folder = Path(temp)
        root = folder / "source tree"
        root.mkdir()
        (root / "one.c").write_bytes(b"/* </template><script>bad()</script> */\r\nint one;\r\n")
        (root / "two.c").write_text("int other_file;", encoding="utf-8")
        (folder / "outside.c").write_text("int unrelated;", encoding="utf-8")
        args = ["list", "-", "--html", ".", "--embed-sources", root]
        resolve = ["list", "-", "--locations", "--resolve-sources", root]
        index = b"one\t./one.c\t2\tv\nalias\tone.c\t2\tv\ntwo\ttwo.c\t1\tv\n"
        page = run(*args, "--limit", "2", data=index)
        assert page.count('<template id="src-') == 1
        assert page.count('data-doc="src-0"') == 2
        assert "&lt;/template&gt;&lt;script&gt;bad()&lt;/script&gt;" in page
        # HTML parsers fold CRLF but interpret CR CRLF as two separate lines.
        body = page.split('<template id="src-0">', 1)[1].split("</template>", 1)[0]
        assert body.splitlines()[1:] == ["int one;"], repr(body)
        assert "<script>bad()" not in page and "other_file" not in page
        assert "<dialog" not in run(*args, "--file", "missing.c", data=index)
        assert run("list", "-", "--embed-sources", root, data=index, fail=True) == ""
        assert run(*args, "--embed-sources", root, data=index, fail=True) == ""
        patterns = b'one\t./one.c\t/^int one;$/;"\tv\nmissing\tabsent.c\t/^nope$/;"\tv\n'
        assert run("list", "-", "--resolve-sources", root, data=index, fail=True) == ""
        assert run(*resolve, "--resolve-sources", root, data=index, fail=True) == ""
        found = run(*resolve, "--jsonl", "--limit", "1", data=patterns)
        assert json.loads(found) == {"name": "one", "file": "./one.c", "line": 2, "kind": "v"}
        assert run(*resolve, data=patterns, fail=True) == ""
        assert json.loads(run(*resolve, data=b"known\tabsent.c\t7\n"))[0]["line"] == 7
        (root / "重复.c").write_bytes("重复\n唯一🎵\n重复\n".encode())
        records = ("dup\t重复.c\t/^重复$/\nok\t重复.c\t/^唯一🎵$/\n"
                   "missing\t重复.c\t/^new$/\nunsafe\t重复.c\t/^.*$/\n").encode()
        assert [t.get("line") for t in json.loads(run(*resolve, data=records))] == [None, 2, None, None]
        (root / "binary").write_bytes(b"\x00binary")
        (root / "invalid").write_bytes(b"\xffbad")
        with (root / "big").open("wb") as f:
            f.truncate(16 * 1024 * 1024 + 1)
        rejected = ["../outside.c", "..\\outside.c", str(folder / "outside.c"),
                    ".. /outside.c", "one.c/", "one.c/.", "one.c.", "one.c ",
                    "absent.c", "binary", "invalid", "big"]
        try:
            (root / "link.c").symlink_to(folder / "outside.c")
        except (NotImplementedError, OSError):
            pass  # Some Windows installations do not allow symlink creation.
        else:
            rejected.append("link.c")
            (root / "inside.c").symlink_to(root / "one.c")
            rejected.append("inside.c")
            alias = folder / "alias"
            alias.symlink_to(root, target_is_directory=True)
            for directory in (alias, f"{alias}/", f"{alias}/."):
                for mode in (args, resolve):
                    assert run(*mode[:-1], directory, "--limit", "1", data=patterns, fail=True) == ""
            print("PASS: source files and roots cannot be symbolic links.")
        for filename in rejected:
            data = index + f"bad\t{filename}\t1\tv\n".encode()
            assert run(*args, data=data, fail=True) == "", filename
            bad = f"bad\t{filename}\t/^anything$/\tv\n".encode()
            assert run(*resolve, data=bad, fail=True) == "", filename
        print("PASS: offline source boundaries, escaping, deduplication and pagination.")


if not __debug__:
    raise SystemExit("Run this verification without Python optimization so assertions are enabled.")
if not BINARY.is_file():
    raise SystemExit(f"Build the selected CLI first. Missing file {BINARY}")

manifest = (ROOT / "moon.mod").read_text(encoding="utf-8")
version = re.search(r'^version = "([^"]+)"$', manifest, re.MULTILINE)[1]
assert run("--version").strip() == run("-V").strip() == f"MoonReadtags {version}"
assert f"moon add LING71671/readtags@{version}" in (ROOT / "README.md").read_text(encoding="utf-8")
assert run("help") == run("--help") == run("-h") == run()
for invalid in (["unknown"], ["find", "-", "--prefix"], ["list", "-", "--prefix"],
                ["list", "-", "--limit", "0", "--limit", "2"], ["list", "-", "--limit", "0x10"],
                ["list", "-", "--kind", "--locations"], ["list", "-", "--offset", "2147483648"],
                ["list", "-", "--file", "x", "--file", "y"], ["find", "-", "x", "--sorted"]):
    assert run(*invalid, fail=True) == ""
literal = json.loads(run("find", "-", "--", "--prefix", data=b"--prefix\tfile.c\t2\n"))
assert [r["name"] for r in literal] == ["--prefix"]
for malformed in (b"x\tf\t1\tf\ttext:\xff", b"x\tf\t1\tf\ttext:\xe4\xb5", b"x\x00\tf\t1"):
    assert run("list", "-", data=malformed, fail=True) == ""
valid_block = b"x\tf.c\t42\tf\n" * 2000
assert run("list", "-", data=valid_block + b"invalid", fail=True) == ""
partial = run("list", "-", "--jsonl", data=valid_block + b"invalid", fail=True).splitlines()
assert 0 < len(partial) <= 2000 and all(json.loads(row)["name"] == "x" for row in partial)
print("PASS: usage errors, decimal options, malformed input and atomic versus streamed output.")


# Compare the shipped source locations against Ctags, including two private
# functions with the same name. The demo contains functions and structs only.
examples = ROOT / "examples"
sources = ["src/config.c", "src/query.c", "src/url.c", "include/parser.h"]
generated = process("ctags", "--options=NONE", "--language-force=C", "--kinds-C=fs",
                    "-n", "--sort=yes", "-f", "-", *sources, cwd=examples).decode()
positions = sorted((parts[0], parts[1].replace("\\", "/"), int(parts[2].split(";")[0]))
                   for parts in (line.split("\t") for line in generated.splitlines())
                   if not parts[0].startswith("!_TAG_"))
for filename in ("demo.tags", "sorted.tags"):
    rows = json.loads(run("list", examples / filename))
    assert sorted((r["name"],r["file"],int(r["address"])) for r in rows) == positions
    assert all(int(r["fields"]["line"]) == int(r["address"]) for r in rows)
assert len(positions) == 4
locations = ["find", examples / "demo.tags", "par", "--prefix", "--ignore-case",
             "--kind", "f", "--locations"]
functions = [
    {"name": "parse", "file": "src/config.c", "kind": "f", "line": 5},
    {"name": "parse", "file": "src/query.c", "kind": "f", "line": 9},
    {"name": "parse_url", "file": "src/url.c", "kind": "f", "line": 5},
]
assert json.loads(run(*locations)) == functions
assert json.loads(run(*locations, "--file", "src/query.c")) == functions[1:2]
assert json.loads(run(*locations, "--offset", "1", "--limit", "1")) == functions[1:2]
assert [json.loads(line) for line in run(*locations, "--jsonl").splitlines()] == functions
verify_json_cli(examples, functions)
verify_json_index(examples, sources)
verify_sessions(CLI, examples)
assert run("serve", "-", fail=True) == ""
assert json.loads(run("find", examples / "sorted.tags", "parse", "--sorted",
                      "--locations", "--field", "line=9")) == functions[1:2]
assert run(*locations, "--html", ".", fail=True) == ""
pattern = b'parse\tone.c\t/^int parse()/;"\tf\n'
assert json.loads(run("list", "-", "--locations", data=pattern)) == [
    {"name": "parse", "file": "one.c", "kind": "f"}
]
assert run("list", "-", "--locations", data=pattern + b"invalid\n", fail=True) == ""
with tempfile.TemporaryDirectory(prefix="readtags-") as temp:
    folder = Path(temp)
    (folder / "one.c").write_text(
        "static\tint\tlookup(int x) { return x; }\n"
        "int lookup_all(void) { return lookup(1); }\n", encoding="utf-8")
    (folder / "two.c").write_text(
        "static int lookup(void) { return 2; }\n"
        "int answer(void) { return lookup(); }\n", encoding="utf-8")
    path = folder / "tags"
    process("ctags", "--options=NONE", "--output-format=u-ctags",
            "--fields=+nKl", "--excmd=pattern", "--sort=yes", "-f", path, "one.c", "two.c", cwd=folder)
    for query in (["-l"], ["lookup"], ["-p", "look"], ["-i", "LOOKUP"]):
        expected = reference(path, *query)
        args = ["list", path] if query == ["-l"] else ["find", path, query[-1]]
        if "-p" in query:
            args.append("--prefix")
        if "-i" in query:
            args.append("--ignore-case")
        hits = json.loads(run(*args))
        assert [[x["name"], x["file"]] for x in hits] == expected, (query, hits, expected)
        assert all(x["fields"]["line"].isdigit() for x in hits)
    html = run("find", path, "lookup", "--html", "https://example.test/src")
    assert html.count("<a href=") == 2 and 'href="https://example.test/src/one.c#L1"' in html
    assert run("list", path, "--html", "javascript:x", fail=True) == ""
    assert run("list", path, "--html", ".", "--jsonl", fail=True) == ""
    combined = folder / "combined.tags"
    process("ctags", "--options=NONE", "--excmd=combine", "--fields=-n",
            "-f", combined, "one.c", cwd=folder)
    combined_rows = json.loads(run("list", combined))
    assert len(combined_rows) == 2
    assert all("line" not in entry["fields"] for entry in combined_rows)
    combined_html = run("list", combined, "--html", ".")
    for number in (1, 2):
        assert f'href="./one.c#L{number}"' in combined_html
    original = path.read_bytes()
    all_hits = json.loads(run("list", "-", data=original))
    assert json.loads(run("list", path, "--offset", "1", "--limit", "2")) == all_hits[1:3]
    exact = [t for t in all_hits if t["name"] == "lookup"]
    # Only the two static functions have an explicit empty file: marker.
    local = ["--field", "language=C", "--field", "file="]
    assert len(exact) == 2
    assert json.loads(run("list", path, *local)) == exact
    assert json.loads(run("find", path, "loo", "--prefix", "--sorted", *local,
                          "--offset", "1", "--limit", "1")) == exact[1:]
    assert json.loads(run("find", path, "LOOKUP", "--ignore-case", "--field", "language=c")) == []
    lines = run("list", "-", *local, "--jsonl", data=original).splitlines()
    assert [json.loads(line) for line in lines] == exact
    assert run("list", path, *local, "--html", ".").count("<a href=") == 2
    for invalid in ([], ["language"], ["=C"], ["kind=f"], ["line=1", "--field", "line=2"]):
        assert run("list", path, "--field", *invalid, fail=True) == ""
    custom = b"x\tx.c\t1\tf\tnote:a=b\nx\ty.c\t2\tf\tnote:a\n"
    filtered = json.loads(run("list", "-", "--field", "note=a=b", data=custom))
    assert [row["file"] for row in filtered] == ["x.c"]
    # Filtering takes place before pagination. A malformed tail still fails the full scan.
    select = ["list", "-", "--field", "note=a", "--limit", "1"]
    assert json.loads(run(*select, data=custom))[0]["file"] == "y.c"
    assert run(*select, data=custom + b"broken\n", fail=True) == ""
    tabbed = next(t for t in exact if t["file"] == "one.c")
    assert tabbed["address"] == "/^static\tint\tlookup(int x) { return x; }$/"
    assert tabbed["kind"] == "function" and tabbed["fields"]["line"] == "1"
    lines = run("find", "-", "lookup", "--jsonl", data=original).splitlines()
    assert [json.loads(line) for line in lines] == exact
    assert json.loads(run("find", path, "lookup", "--offset", "1")) == exact[1:]
    assert run("list", "-", "--limit", "1", data=original+b"bad\n", fail=True) == ""
    assert run("list", path, "--limit", "0", fail=True) == ""
    records = original * 64
    rows = [json.loads(x) for x in run("list", "-", "--jsonl", data=records).splitlines()]
    assert rows == all_hits*64
    long_field = "λ🎵" * 90000
    big_index = ("one\tok.c\t1;\"\tf\ttext:" + long_field + "\r\nlast\tok.c\t2;\"\tf").encode()
    hits = json.loads(run("list", "-", data=big_index))
    assert hits[0]["fields"]["text"] == long_field and hits[1]["name"] == "last"
    stats = json.loads(run("stats", path))
    assert (stats["definitions"], stats["files"], stats["symbols"]) == (4, 2, 3)
    # Force several lower-bound seeks, with duplicates straddling block boundaries.
    records = ["!_TAG_FILE_SORTED\t1\t/sorted/","!_TAG_OUTPUT_MODE\tu-ctags\t/extended/"]
    records += [f"fn{i//4:06d}\tdir/源{i}.c\t{i+1};\"\tf" for i in range(8800)]
    path.write_bytes("\r\n".join(records).encode())
    for name in ("fn000000", "fn001024", "fn002199", "missing", "aa"):
        hits = json.loads(run("find", path, name, "--sorted"))
        assert hits == json.loads(run("find", path, name))
    args = ["find", path, "fn0009", "--prefix", "--offset", "13", "--limit", "37"]
    assert run(*args) == run(*args, "--sorted")
    words = sorted(["a", "longerName", "b", "deflate", "deflateInit", "deflateInit2_", "z"]*160)
    path.write_bytes(("!_TAG_FILE_SORTED\t1\t/sorted/\n" + "\n".join(
        f"{word}\tsrc/{i}.c\t{i+1}" for i,word in enumerate(words))).encode())
    for key in ("a","b","deflate","z"):
        assert run("find", path, key, "--sorted") == run("find", path, key)
    assert run("find", path, "defl", "--prefix", "--sorted") == run("find", path, "defl", "--prefix")
    path.write_bytes(b"\xef\xbb\xbf" + path.read_bytes())
    assert run("find", path, "defl", "--prefix", "--limit", "2","--sorted") == run("find", path, "defl", "--prefix", "--limit", "2")
    assert run("find", path, "A", "--sorted", "--ignore-case", fail=True) == ""
    verify_foldcase(folder)
    verify_pseudo_tags(folder)
    for flag in ("0", "3", "x"):
        path.write_text(f"!_TAG_FILE_SORTED\t{flag}\t/not byte sorted/\nz\tz.c\t1\n", encoding="utf-8")
        assert run("find", path, "z", "--sorted", fail=True) == ""
    path.write_text("invalid-entry\n", encoding="utf-8")
    assert run("list", path, fail=True) == ""
print("PASS: Universal Ctags and readtags agree on all four query modes.")
verify_embedded_sources()
if options.zlib:
    verify_zlib(options.zlib.resolve())
