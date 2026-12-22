"""Run a generated single-file index in local Chromium with no test framework."""
from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WASM = ROOT / "_build/wasm/debug/build/cmd/main/main.wasm"


def browser_path():
    for name in ("google-chrome", "chromium", "chromium-browser", "chrome", "msedge"):
        if path := shutil.which(name):
            return path
    for path in (Path("C:/Program Files/Google/Chrome/Application/chrome.exe"),
                 Path("C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe")):
        if path.is_file():
            return str(path)
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--browser", default=browser_path(), help="Chrome or Chromium executable")
    options = parser.parse_args()
    if not options.browser:
        parser.error("Pass --browser with the path to a Chromium-based browser.")
    with tempfile.TemporaryDirectory(prefix="readtags-page-") as tmp:
        folder = Path(tmp)
        source = ["// sample"] * 240
        source[1] = "</template><script>window.injected = true</script>"
        source[119] = "int parse(int input);"
        (folder / "example.c").write_bytes("\r\n".join(source).encode())
        common = {"_type": "tag", "path": "example.c", "language": "C", "scopeKind": "class"}
        entries = [
            dict(common, name="parse", kind="method", scope="Query", signature="(int input)",
                 pattern="/^int parse(int input);$/"),
            dict(common, name="parse", kind="method", scope="Config", signature="(char* s)", line=5),
            dict(common, name="ambiguous", kind="variable", pattern="/^\\/\\/ sample$/"),
            dict(common, name="stale", kind="variable", line=999),
        ]
        lines = "\n".join(json.dumps(entry) for entry in entries).encode()
        page = subprocess.check_output(
            ["moonrun", WASM, "--", "list", "-", "--input-format", "json",
             "--html", ".", "--embed-sources", folder],
            input=lines, timeout=30,
        )
        # Add assertions only to this temporary copy of the generated artifact.
        checks = (ROOT / "tests/browser_checks.js").read_bytes()
        target = folder / "symbols.html"
        target.write_bytes(page.replace(b"</body>", b"<script>" + checks + b"</script></body>"))
        for width in (390, 1250):
            result = subprocess.run([
                options.browser, "--headless", "--no-first-run", "--no-default-browser-check",
                "--disable-background-networking", f"--user-data-dir={folder / 'profile'}",
                f"--window-size={width},820", "--dump-dom", target.as_uri(),
            ], capture_output=True, timeout=45, check=True)
            if b'<body data-result="pass"' not in result.stdout:
                output = result.stdout.decode("utf-8", "replace")
                start = output.find("<body")
                raise AssertionError((width, output[start:start+300], result.stderr[-350:]))
            print(f"PASS: offline search, unique source positions and navigation at {width}px.")


if __name__ == "__main__":
    main()
