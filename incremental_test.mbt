///|
test "an incremental read honors metadata and original line numbers" {
  let reader = @readtags.Reader()
  assert_true(
    reader.line("\uFEFF!_TAG_OUTPUT_MODE\tu-ctags\t/extended/\r") is None,
  )
  assert_true(reader.line("") is None)
  let tag = reader.line("\\x21ok\tfile.c\t4;\"\tf").unwrap()
  assert_eq(tag.name, "!ok")
  assert_true(@readtags.Filter("!OK", ignore_case=true, kind="f").matches(tag))
  let message = try {
    ignore(reader.line("invalid"))
    ""
  } catch {
    e => "\{e}"
  }
  assert_true(message.contains("tags line 4:"))
}

///|
test "report is independent of subsequent additions and preserves duplicates" {
  let tags = @readtags.parse("a\tf.c\t1\tf\na\tg.c\t2\tf\n")
  let counter = @readtags.Counter()
  counter.add(tags[0])
  let before = counter.report()
  counter.add(tags[1])
  assert_eq(before.by_kind["f"], 1)
  assert_eq(counter.report().by_kind["f"], 2)
  assert_eq(counter.report().symbols, 1)
  assert_eq(counter.report().files, 2)
}

///|
test "skipping nonmatches cannot conceal any malformed line" {
  let reader = @readtags.Reader()
  let filter = @readtags.Filter("main")
  ignore(reader.line("!_TAG_OUTPUT_MODE\tu-ctags\t/extended/"))
  ignore(reader.line("!_TAG_OUTPUT_FILESEP\tslash\t/separator/"))
  assert_true(reader.line("absent\ts.c\t1\tf", filter~) is None)
  assert_true(reader.line("main\ts.c\t3\tf", filter~) is Some(_))
  for
    input in [
      "absent\tbad", "absent\t\\xzz\t1", "absent\ts.c\t1\tf\textra:\\xzz", "absent\tf\t1\tf\tv",
    ] {
    assert_true((Some(reader.line(input, filter~)) catch { _ => None }) is None)
  }
}

///|
test "case-insensitive escaped prefix filters agree with materialized queries" {
  let input = "!_TAG_OUTPUT_MODE\tu-ctags\t/mode/\r\n\\x41bc\tfile.c\t1\tf\nabc\tother.c\t4\tf\nAbc\tfile.c\t5\tv"
  let all = @readtags.parse(input)
  let expected = @readtags.query(
    all,
    "ab",
    prefix=true,
    ignore_case=true,
    kind="f",
    file="file.c",
  )
  let filter = @readtags.Filter(
    "ab",
    prefix=true,
    ignore_case=true,
    kind="f",
    file="file.c",
  )
  let reader = @readtags.Reader()
  let selected = []
  for raw in input.split("\n") {
    if reader.line(raw, filter~) is Some(t) {
      selected.push(t)
    }
  }
  assert_eq(selected.length(), 1)
  assert_true(selected == expected)
}

///|
test "streaming field filters use decoded values and the last occurrence" {
  let input = "!_TAG_OUTPUT_MODE\tu-ctags\t/extended/\nmap\ta.c\t1\tf\tnote:a\\tb=c\nmap\tb.c\t2\tf\tnote:a\\tb=c\tnote:changed\nmap\tc.c\t3\tf\tnote:changed\tnote:a\\x09b=c"
  let fields : Map[String, String] = { "note": "a\tb=c" }
  let expected = @readtags.query(
    @readtags.parse(input),
    "ma",
    prefix=true,
    fields~,
  )
  assert_eq(expected.map(tag => tag.file), ["a.c", "c.c"])
  let filter = @readtags.Filter("ma", prefix=true, fields~)
  let reader = @readtags.Reader()
  let selected = []
  for line in input.split("\n") {
    if reader.line(line, filter~) is Some(tag) {
      selected.push(tag)
    }
  }
  assert_true(selected == expected)
  let invalid = "map\td.c\t4\tf\tnote:other\tbad:\\xzz"
  assert_true((Some(reader.line(invalid, filter~)) catch { _ => None }) is None)
}
