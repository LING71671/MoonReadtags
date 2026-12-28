///|
async test "seek within byte and foldcase files, including a long run of duplicate keys" {
  let dir = @fs.tmpdir(prefix="readtags-lookup")
  defer @fs.remove(dir)
  let path = dir + "/sorted.tags"
  defer @fs.remove(path, allow_missing=true)
  for order in ["1", "2"] {
    let body = StringBuilder()
    body.write_string(
      "\uFEFF!_JSON_OUTPUT_VERSION\t1.0\t//\r\n!_TAG_FILE_SORTED\t\{order}\t//\r\n",
    )
    for name in ["aa", "foo", "foobar", "zz"] {
      for i in 1..<=640 {
        body.write_string("\{name}\tf.c\t\{i}\tf\tgroup:\{i % 2}\r\n")
      }
    }
    @fs.write_text(path, body.to_string())
    let args = [
      "find",
      path,
      if order == "2" {
        "FO"
      } else {
        "fo"
      },
      "--prefix",
      "--field",
      "group=1",
      "--offset",
      "319",
      "--limit",
      "2",
      "--locations",
    ]
    if order == "2" {
      args.push("--ignore-case")
    }
    let page = capture(args)
    assert_true(
      @json.parse(page) ==
      [
        { "name": "foo", "file": "f.c", "kind": "f", "line": 639 },
        { "name": "foobar", "file": "f.c", "kind": "f", "line": 1 },
      ],
    )
    args.push("--sorted")
    assert_eq(capture(args), page)
    for missing in ["a", "foo0", "zzz"] {
      let hits = capture(["find", path, missing, "--sorted"])
      assert_true(@json.parse(hits) == [])
    }
  }
}

///|
async test "only selected source files are loaded once for positions and HTML" {
  let dir = @fs.tmpdir(prefix="readtags-source")
  defer @fs.remove(dir)
  let path = dir + "/one.c"
  defer @fs.remove(path, allow_missing=true)
  @fs.write_text(path, "first\r\nsecond\n")
  let data = "one\t./one.c\t/^second$/\nv\tone.c\t1\nbad\tmissing.c\t/^unknown$/"
  let result = capture(
    ["list", "-", "--locations", "--limit", "2", "--resolve-sources", dir],
    data~,
  )
  assert_true(
    @json.parse(result) ==
    [
      { "name": "one", "file": "./one.c", "line": 2, "kind": "" },
      { "name": "v", "file": "one.c", "line": 1, "kind": "" },
    ],
  )
  let page = capture(
    ["list", "-", "--html", ".", "--embed-sources", dir, "--limit", "2"],
    data~,
  )
  assert_eq(page.split("<template id=").count(), 2)
  assert_true(page.contains("href=\"./one.c#L2\""))
  assert_false(page.contains("missing.c"))
  let plain = capture(["list", "-", "--html", "."], data~)
  assert_false(plain.contains("<template"))
  assert_true(plain.contains("missing.c"))
}

///|
async test "serve answers complete lines, recovers from bad input and reloads on demand" {
  let dir = @fs.tmpdir(prefix="readtags-session")
  defer @fs.remove(dir)
  let path = dir + "/input"
  defer @fs.remove(path, allow_missing=true)
  let entry =
    #|{"_type":"tag","name":"Straße","path":"a.c","line":8,"kind":"function"}
  @fs.write_text(path, entry)
  let data =
    #|{"id":"1","name":"STRASSE","ignore_case":true}
    #|{"id":2,"name":"skip","offset":1.00000000000000001}
    #|{"id":3,"op":"stats"}
    #|{"id":4,"op":"reload"}
    #|{"id":5,"name":"Straße","full":true,"fields":{"line":"8"}}
    #|{"id":6,"name":123}
    #|not json
    #|{"id":7,"name":"Straße","limit":1,"offset":1}
  let output = capture(["serve", path, "--input-format", "json"], data~)
  let replies = []
  for raw in output.split("\n") {
    if !raw.is_empty() {
      replies.push(@json.parse(raw))
    }
  }
  assert_eq(replies.length(), 8)
  assert_true(
    replies[0] ==
    {
      "id": "1",
      "items": [
        { "name": "Straße", "file": "a.c", "kind": "function", "line": 8 },
      ],
      "has_more": false,
    },
  )
  assert_true(replies[1] is Object(err) && err.contains("error"))
  assert_true(
    replies[2] ==
    {
      "id": 3,
      "stats": {
        "definitions": 1,
        "symbols": 1,
        "files": 1,
        "by_kind": { "function": 1 },
      },
    },
  )
  assert_true(replies[3] == { "id": 4, "definitions": 1 })
  assert_true(
    replies[4] ==
    {
      "id": 5,
      "items": ToJson::to_json(@readtags.parse_jsonl(entry)),
      "has_more": false,
    },
  )
  assert_true(replies[5] is Object(err) && err.contains("error"))
  assert_true(replies[6] is Object(err) && err.get("id") is Some(Null))
  assert_true(replies[7] == { "id": 7, "items": [], "has_more": false })
}

///|
async test "bad requests leave the next source lookup usable" {
  let dir = @fs.tmpdir(prefix="readtags-recover")
  defer @fs.remove(dir)
  let path = dir + "/tags"
  defer @fs.remove(path, allow_missing=true)
  @fs.write_text(path, "x\ttags\t/^x/")
  let data =
    #|[]
    #|{}
    #|{"id":true,"name":"x"}
    #|{"op":"unknown"}
    #|{"op":"stats","file":"a"}
    #|{"name":"x","fields":{"kind":"f"}}
    #|{"name":"x","offset":"0"}
    #|{"name":"x","limit":1001}
    #|{"id":null,"name":"x"}
  let args = [
    "serve",
    path,
    "--resolve-sources",
    dir + "/./",
    "--input-format",
    "tags",
  ]
  let output = capture(args, data~)
  let lines = output.split("\n").to_array()
  assert_eq(lines.length(), 10)
  for raw in lines[:8] {
    assert_true(
      @json.parse(raw) is Object(err) &&
      err.contains("error") &&
      err.get("id") is Some(Null),
    )
  }
  assert_true(
    @json.parse(lines[8]) ==
    {
      "id": null,
      "has_more": false,
      "items": [{ "name": "x", "file": "tags", "kind": "", "line": 1 }],
    },
  )
  assert_eq(
    capture(
      ["serve", path, "--input-format", "tags", "--resolve-sources", dir],
      data~,
    ),
    output,
  )
  for invalid in [["serve", "-"], ["find", path, "--limit", "1"]] {
    assert_true((Some(capture(invalid)) catch { _ => None }) is None)
  }
}

///|
async test "binary contents count against the per-snapshot source budget" {
  let dir = @fs.tmpdir(prefix="readtags-bytes")
  defer @fs.remove(dir)
  let path = dir + "/file"
  defer @fs.remove(path, allow_missing=true)
  @fs.write_text(path, "a\u0000b")
  let root = open_root(dir)
  root.remaining = 4L
  assert_true((Some(root.read("file")) catch { _ => None }) is None)
  assert_eq(root.remaining, 1L)
  @fs.write_text(path, "ok")
  assert_true((Some(root.read("file")) catch { _ => None }) is None)
  assert_true((Some(open_root(path)) catch { _ => None }) is None)
  assert_true((Some(root.read(".")) catch { _ => None }) is None)
  let unsafe_tag = @readtags.parse("x\t../file\t1")[0]
  assert_true((Some(checked_path(unsafe_tag)) catch { _ => None }) is None)
  assert_eq(open_root(dir).read("file"), "ok")
}

///|
async test "binary search needs compatible metadata and complete records" {
  let dir = @fs.tmpdir(prefix="readtags-sort")
  defer @fs.remove(dir)
  let path = dir + "/index"
  defer @fs.remove(path, allow_missing=true)
  let args = ["find", path, "Z_", "--sorted", "--ignore-case"]
  for order in ["0", "1", "bad"] {
    @fs.write_text(path, "!_TAG_FILE_SORTED\t\{order}\t//\nz_\ta.c\t1\n")
    assert_true((Some(capture(args)) catch { _ => None }) is None)
  }
  let header = "!_TAG_FILE_SORTED\t2\t//\n"
  @fs.write_text(path, header + "malformed\n".repeat(1500))
  assert_true((Some(capture(args)) catch { _ => None }) is None)
  let long = "Z_\ta.c\t1\tf\tnote:" + "a".repeat(12000)
  for end in ["", "\n"] {
    @fs.write_text(path, header + long + end)
    assert_true(
      @json.parse(capture(args)) == ToJson::to_json(@readtags.parse(long)),
    )
  }
}
