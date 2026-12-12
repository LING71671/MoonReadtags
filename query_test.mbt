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
