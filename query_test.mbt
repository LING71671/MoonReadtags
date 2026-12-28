///|
test "filter conjunction retains all definitions" {
  let tags = @readtags.parse(
    "Run\tlib/a.c\t4\tf\nrun_all\tb.c\t8\tf\nRun\tb.c\t3\tv",
  )
  assert_eq(@readtags.query(tags, "Run").length(), 2)
  assert_eq(
    @readtags.query(tags, "run", prefix=true, ignore_case=true, kind="f").length(),
    2,
  )
  assert_eq(@readtags.query(tags, "Run", file="b.c")[0].kind, "v")
  assert_eq(@readtags.query(tags, "run").length(), 0)
  let report = @readtags.stats(tags)
  assert_eq(report.files, 2)
  assert_eq(report.definitions, 3)
  assert_eq(report.symbols, 2)
  assert_eq(report.by_kind["f"], 2)
}

///|
test "Unicode default folding agrees in filters, linear scans and both index paths" {
  let input = "Straße\ta.c\t1\tf\nSTRASSE\tb.c\t2\tf\nÄbc\tc.c\t3\tv\nΟΣ\td.c\t4\tv\nİ\te.c\t5\tf\n𐐀\tx.c\t6\tf\n東京🎵\tz.c\t7\tf\n"
  let tags = @readtags.parse(input)
  let index = @readtags.Index(tags)
  for
    (name, expected) in [
      ("strasse", ["Straße", "STRASSE"]),
      ("äbc", ["Äbc"]),
      ("ος", ["ΟΣ"]),
      ("οσ", ["ΟΣ"]),
      ("i\u0307", ["İ"]),
      ("i", []),
      ("𐐨", ["𐐀"]),
      ("東京🎵", ["東京🎵"]),
    ] {
    let filter = @readtags.Filter(name, ignore_case=true)
    let matches = @readtags.query(tags, name, ignore_case=true)
    assert_eq(matches.map(tag => tag.name), expected)
    assert_true(index.search(filter).items == matches)
  }
  let prefix = @readtags.Filter("stras", prefix=true, ignore_case=true)
  let first = index.search(prefix, limit=1)
  assert_true(first.has_more)
  assert_eq(first.items[0].name, "Straße")
  assert_eq(index.search(prefix, offset=1).items[0].file, "b.c")
  assert_eq(@readtags.query(tags, "Straße").length(), 1)
  assert_true(
    @readtags.query(tags, "äbc", ignore_case=true, file="C.C").is_empty(),
  )
}

///|
test "require all extension fields and distinguish empty values from missing fields" {
  let tags = @readtags.parse(
    "Run\ta.c\t1\tf\tlanguage:C\tfile:\nrun\tb.c\t2\tf\tlanguage:C\nRun\tc.cc\t3\tf\tlanguage:C++\tfile:\nRun\td.c\t4\tv\tlanguage:C\tfile:",
  )
  let fields : Map[String, String] = { "language": "C", "file": "" }
  let selected = @readtags.query(
    tags,
    "run",
    ignore_case=true,
    kind="f",
    fields~,
  )
  assert_eq(selected.length(), 1)
  assert_eq(selected[0].file, "a.c")
  let filter = @readtags.Filter("run", ignore_case=true, fields~)
  fields["language"] = "C++"
  assert_true(filter.matches(tags[0]))
  assert_false(filter.matches(tags[1]))
  assert_false(filter.matches(tags[2]))
  assert_true(filter.matches(tags[3]))
  assert_eq(@readtags.query(tags, "Run", fields~)[0].file, "c.cc")
  assert_true(
    @readtags.query(tags, "Run", fields={ "language": "c" }).is_empty(),
  )
}
