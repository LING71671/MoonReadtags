///|
test "links preserve non-ASCII file names and prefer explicit source lines" {
  let tags = @readtags.parse(
    "foo\t./目录/a #1%.c\t/^foo()$/;\"\tf\tline:27\nbar\tsrc\\a.c\t17;\"\tf",
  )
  assert_eq(
    tags[0].source_url("https://example.org/team/repo/blob/main/"),
    Some(
      "https://example.org/team/repo/blob/main/%E7%9B%AE%E5%BD%95/a%20%231%25.c#L27",
    ),
  )
  assert_eq(tags[1].source_url("."), Some("./src/a.c#L17"))
}

///|
test "non-project paths stay unlinked" {
  for
    file in [
      "../outside.c", "sub/../../outside.c", "/tmp/file", "D:\\dir\\file", "//example.test/evil",
      "data:text/html,test",
    ] {
    let t = @readtags.parse("foo\t\{file}\t12")[0]
    assert_eq(t.source_url("."), None)
  }
  let item = @readtags.parse("name\tsrc/my.c\t/^name$/;\"\tf\tline:0")[0]
  assert_eq(item.source_url("."), Some("./src/my.c"))
  for
    base in [
      "javascript:invalid", "http://a", "https://", "https://a/b?q", "https://x@y",
    ] {
    assert_true((Some(item.source_url(base)) catch { _ => None }) is None)
  }
}
