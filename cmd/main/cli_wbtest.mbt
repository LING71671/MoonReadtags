///|
/// Exercise the real command parser and both byte streams without spawning a
/// process. Files needed for random access and reload live in a fresh directory.
async fn capture(args : Array[String], data~ : String = "") -> String {
  let input = @io.MemoryReader() <| writer => {
    if !data.is_empty() {
      writer.write(@utf8.encode(data))
    }
  }
  defer input.close()
  let output = @io.MemoryReader() <| writer => {
    let streams = Streams::{ input, output: @io.Utf8Writer(writer), }
    streams.run(args[:])
  }
  defer output.close()
  @utf8.decode(output.read_all())
}

///|
async test "dispatch, filter, then paginate streamed records" {
  assert_eq(capture(["--version"]), "MoonReadtags \{version}\n")
  assert_eq(capture(["help"]), usage + "\n")
  let data = "\uFEFFa\ta.c\t1\tf\r\nAlpha\tb.c\t2\tf\tlanguage:C\nalpha\ta.c\t3\tf\tlanguage:C\nalone\ta.c\t4\tf\tlanguage:C\nlast\ta.c\t5\tv"
  let result = capture(
    [
      "find", "-", "AL", "--prefix", "--ignore-case", "--file", "a.c", "--kind",
      "f", "--field", "language=C", "--offset", "1", "--limit", "1", "--locations",
      "--jsonl",
    ],
    data~,
  )
  assert_true(
    @json.parse(result) ==
    { "name": "alone", "file": "a.c", "kind": "f", "line": 4 },
  )
  assert_eq(result.split("\n").count(), 2)
  assert_true(
    @json.parse(capture(["stats", "-"], data~)) ==
    {
      "files": 2,
      "symbols": 5,
      "definitions": 5,
      "by_kind": { "f": 4, "v": 1 },
    },
  )
  assert_eq(capture(["find", "-", "x", "--jsonl"], data~), "")
  let dash = capture(
    ["find", "-", "--", "--prefix", "--locations"],
    data="--prefix\tf.c\t1",
  )
  assert_true(
    @json.parse(dash) ==
    [{ "name": "--prefix", "kind": "", "file": "f.c", "line": 1 }],
  )
}

///|
async test "JSON input spans buffers and JSON Lines flushes long fields once" {
  let note = "中文🎵".repeat(12000)
  let record = "{\"_type\":\"tag\",\"name\":\"Straße\",\"path\":\"a.c\",\"note\":\"\{note}\"}"
  let lines = capture(
    ["list", "-", "--input-format", "json", "--jsonl"],
    data=record + "\r\n" + record,
  )
  let parts = lines.split("\n").to_array()
  assert_eq(parts.length(), 3)
  assert_eq(parts[0], parts[1])
  assert_true(parts[2].is_empty())
  let expected = @readtags.parse_jsonl(record)[0]
  assert_true(@json.parse(parts[0]) == ToJson::to_json(expected))
}

///|
test "argument validation rejects ignored switches, duplicate values and non-decimal pages" {
  for
    opts in [
      ["--limit", "0"],
      ["--limit", "0", "--limit", "1"],
      ["--limit", "0x2"],
      ["--offset", "-1"],
      ["--offset", "2147483648"],
      ["--offset", "1_0"],
      ["--file", "--locations"],
      ["--kind", "f", "--kind", "f"],
      ["--field", "x"],
      ["--field", "kind=x"],
      ["--field", "key=", "--field", "key=y"],
      ["--html", ".", "--jsonl"],
      ["--html", ".", "--locations"],
      ["--embed-sources", "."],
      ["--resolve-sources", "."],
      ["--html", ".", "--embed-sources", ""],
      ["--locations", "--resolve-sources", ""],
      ["--input-format", "unknown"],
      ["--input-format", "json", "--sorted"],
      ["--kind"],
      ["--other"],
    ] {
    assert_true(
      (Some(parse_options("x", false, opts[:])) catch { _ => None }) is None,
    )
  }
  for flag in ["--prefix", "--sorted", "--ignore-case"] {
    assert_true(
      (Some(parse_options("", true, [flag])) catch { _ => None }) is None,
    )
  }
  assert_eq(page_number("2147483647", "offset"), 2147483647)
  assert_true(
    (Some(input_options(["--limit", "1"])) catch { _ => None }) is None,
  )
  assert_true(input_format("jsonl") is JsonLines)
  for query in ["", "路径", "a*"] {
    assert_true(
      (Some(sorted_query(query, true, false)) catch { _ => None }) is None,
    )
  }
}
