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
