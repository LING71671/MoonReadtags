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
