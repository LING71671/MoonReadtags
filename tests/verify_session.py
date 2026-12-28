"""Interactive checks for the newline-delimited MoonReadtags protocol."""
from __future__ import annotations

import json
import re
import subprocess
import tempfile
from pathlib import Path
from queue import Empty, Queue
from threading import Thread


class Session:
    """Require an answer before sending the next request or closing stdin."""

    def __init__(self, command, path, *options):
        self.child = subprocess.Popen(
            [*command, "serve", path, *options],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        )
        self.lines = Queue()
        self.reader = Thread(target=self._read, daemon=True)
        self.reader.start()

    def _read(self):
        for line in self.child.stdout:
            self.lines.put(line)
        self.lines.put(None)

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc_value, traceback):
        try:
            self.child.stdin.close()
            self.child.wait(timeout=10)
        finally:
            if self.child.poll() is None:
                self.child.kill()
                self.child.wait()
            self.reader.join(timeout=5)
            self.child.stdout.close()
            stderr = self.child.stderr.read()
            self.child.stderr.close()
        if exc_type is None:
            assert self.child.returncode == 0 and not stderr, stderr[:500]
            assert self.lines.get(timeout=2) is None, "unexpected extra response"

    def request(self, request):
        data = request if isinstance(request, bytes) else json.dumps(request, ensure_ascii=False).encode()
        self.child.stdin.write(data + b"\n")
        self.child.stdin.flush()
        try:
            line = self.lines.get(timeout=30)
        except Empty as exc:
            raise TimeoutError("serve did not respond with stdin still open") from exc
        if line is None:
            raise RuntimeError(f"serve closed the connection: {self.child.stderr.read()[:500]}")
        response = json.loads(line)
        if isinstance(request, dict):
            assert response["id"] == request.get("id"), response
        return response


def verify_sessions(command, examples):
    guide = (examples.parent / "PROTOCOL.md").read_text(encoding="utf-8")
    requests, replies, maintenance = re.findall(r"^```jsonl\n(.*?)^```", guide, re.MULTILINE | re.DOTALL)
    # A pipe can deliver multiple requests at once and end without a final LF.
    data = (requests + maintenance).rstrip().replace("\n", "\r\n").encode()
    output = subprocess.check_output([*command, "serve", examples / "demo.tags"],
                                     input=data, timeout=30)
    responses = [json.loads(line) for line in output.splitlines()]
    assert responses[:-2] == [json.loads(line) for line in replies.splitlines()]
    assert responses[-2]["stats"]["symbols"] == 3
    assert responses[-1] == {"id": "refresh", "definitions": 4}
    with tempfile.TemporaryDirectory(prefix="readtags-session-") as tmp:
        path = Path(tmp) / "test tags"
        path.write_bytes((examples / "demo.tags").read_bytes())
        with Session(command, path) as service:
            ask = service.request
            query = {"name": "PaR", "ignore_case": True, "prefix": True, "kind": "f"}
            first = ask(dict(query, id=1, limit=2))
            assert first["has_more"] and [t["line"] for t in first["items"]] == [5, 9]
            last = ask(dict(query, id="末页", offset=2, limit=1))
            assert not last["has_more"] and last["items"][0]["name"] == "parse_url"
            details = ask({"name": "parse", "full": True, "fields": {"line": "9"}})
            assert details["items"][0]["fields"]["language"] == "C"
            assert ask({"name": "parse", "file": "src/config.c"})["items"] == first["items"][:1]
            assert ask({"op": "stats"})["stats"]["definitions"] == 4
            for bad in (b"not JSON", b"", b"[]", b"\xff", b'{"name":"a","name":"b"}',
                        b'{"id":[]}', b'{"op":"reload","path":"another"}'):
                assert "error" in ask(bad)
            for number in (b"1.0", b"1e0", b"1.00000000000000001", b"2147483648", b'"1"', b"null"):
                reply = ask(b'{"id":23,"name":"parse","offset":' + number + b'}')
                assert reply["id"] == 23 and "error" in reply, (number, reply)
            huge_id = 123456789012345678901
            assert ask({"name": "parse", "id": huge_id, "offset": 2147483647}) == {
                "items": [], "has_more": False, "id": huge_id
            }
            for bad in ({"limit": 0}, {"limit": 1001}, {"limit": 1.5}, {"offset": -1},
                        {"prefix": 1}, {"fields": {"line": 9}}, {"extra": True},
                        {"fields": {"kind": "f"}}, {"op": "other"}, {"op": "stats"},
                        {"fields": {"": "f"}}, {"limit": None}, {"full": 1}):
                assert "error" in ask(dict(bad, id="bad", name="parse")), bad
            # A failed reload must never publish a partially parsed replacement.
            path.write_bytes(b"replacement\tnew.c\t1\tf\ninvalid\n")
            assert "error" in ask({"op": "reload", "id": 2})
            assert ask({"name": "parse"})["items"] == first["items"]
            path.unlink()
            assert "error" in ask({"op": "reload", "id": "missing"})
            assert ask({"name": "parse"})["items"] == first["items"]
            path.write_bytes("查询\t代码.c\t7\tf".encode())
            assert ask({"name": "查询"})["items"] == []
            assert ask({"op": "reload", "id": 3}) == {"id": 3, "definitions": 1}
            assert ask({"name": "parse"})["items"] == []
            assert ask({"name": "查询"})["items"][0]["line"] == 7
        with Session(command, examples / "demo.jsonl", "--input-format", "json") as service:
            reply = service.request({"id": "json", "name": "parse", "fields": {"file": ""}})
            assert [t["kind"] for t in reply["items"]] == ["function", "function"]
        path.write_bytes(b'{"_type":"tag","name":"test","path":"file.c","pattern":"/^test$/"}\n')
        source = Path(tmp) / "file.c"
        source.write_bytes(b"test\n")
        with Session(command, path, "--input-format", "json", "--resolve-sources", tmp) as service:
            request = {"name": "test"}
            assert service.request(request)["items"][0]["line"] == 1
            source.write_bytes(b"\r\ntest\r\n")
            assert service.request(request)["items"][0]["line"] == 1
            assert service.request({"op": "reload"})["definitions"] == 1
            assert service.request(request)["items"][0]["line"] == 2
            assert service.request(dict(request, full=True))["items"][0]["fields"] == {}
        path.write_bytes(b"".join(f"x\t{i}.c\t{i}\tf\n".encode() for i in range(1, 1120)))
        with Session(command, path) as service:
            reply = service.request({"name": "x"})
            assert len(reply["items"]) == 50 and reply["has_more"]
            page = service.request({"name": "x", "offset": 119, "limit": 1000})
            assert [t["line"] for t in page["items"]] == list(range(120, 1120))
            assert not page["has_more"]
    print("PASS: persistent lookups, pagination, request recovery and atomic reload.")
