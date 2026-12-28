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
test "editor locations preserve duplicate names and never guess a line" {
  let tags = @readtags.parse(
    "parse\tsrc/config.c\t5;\"\tf\nparse\tsrc/query.c\t9;/^parse/;\"\tf\nparse\tpat.c\t/^parse/;\"\tf\nparse\tn.c\t11;\"\tf\tline:12",
  )
  let locations = tags.map(tag => tag.location())
  assert_eq(locations.length(), 4)
  assert_eq(locations[0].line, Some(5))
  assert_eq(locations[1].name, "parse")
  assert_eq(locations[1].file, "src/query.c")
  assert_eq(locations[1].kind, "f")
  assert_eq(locations[1].line, Some(9))
  assert_eq(locations[2].line, None)
  assert_eq(locations[3].line, Some(12))
}

///|
test "combined Ex addresses supply a fallback source line" {
  let tags = @readtags.parse(
    "foo\tlib.c\t12;/^foo\tbar$/;\"\tf\nbar\tlib.c\t23;?^a\\?b$?;\"\tf\tline:0\nbaz\tlib.c\t34;/^baz$/;\"\tf\tline:45",
  )
  assert_eq(tags[0].source_url("."), Some("./lib.c#L12"))
  assert_eq(tags[1].source_line(), Some(23))
  assert_eq(tags[2].source_line(), Some(45))
  assert_eq(tags[0].address, "12;/^foo\tbar$/")
}

///|
test "only complete search patterns can follow a combined line number" {
  for
    address in [
      "0;/foo/", "2147483648;/foo/", "-3;/foo/", "12;", "12;print", "12;/foo?", "12;?foo\\?",
      "12;/foo/extra", "/^12;foo$/",
    ] {
    let tag = @readtags.parse("foo\tlib.c\t\{address};\"\tf")[0]
    assert_eq(tag.source_line(), None)
    assert_eq(tag.source_url("."), Some("./lib.c"))
  }
}

///|
test "non-project paths stay unlinked" {
  for
    file in [
      "../outside.c", "sub/../../outside.c", "/tmp/file", "D:\\dir\\file", "//example.test/evil",
      "data:text/html,test", ".", "./.", "name.c/", "name.c/.", ".. /file.c", "a./b.c",
      "name.c ", "dir/line\u0007break",
    ] {
    let t = @readtags.parse("foo\t\{file}\t12")[0]
    assert_eq(t.project_path(), None)
    assert_eq(t.source_url("."), None)
  }
  let item = @readtags.parse("name\tsrc/my.c\t/^name$/;\"\tf\tline:0")[0]
  assert_eq(item.source_url("."), Some("./src/my.c"))
  for
    base in [
      "javascript:invalid", "http://a", "https://", "https://a/b?q", "https://x@y",
      "https://:443", "https://a:99999", "https://a:port", "https://[", "https://%00/",
      "https://a/%xx", "https://user:pass@host/path", "https://a/#fragment", "https://a\\b",
      "https://a/b c",
    ] {
    assert_true((Some(item.source_url(base)) catch { _ => None }) is None)
  }
}

///|
test "HTTPS roots preserve encoded paths, IPv6 hosts and ports" {
  let tag = @readtags.parse("foo\t./a?b.c\t9")[0]
  assert_eq(
    tag.source_url("https://[::1]:8443/r%20x/"),
    Some("https://[::1]:8443/r%20x/a%3Fb.c#L9"),
  )
  assert_eq(tag.source_url("./"), Some("./a%3Fb.c#L9"))
  assert_eq(
    tag.source_url("https://example.org/目录"),
    Some("https://example.org/目录/a%3Fb.c#L9"),
  )
  assert_true(
    (Some(tag.source_url("https://x/不 合法")) catch { _ => None }) is None,
  )
}

///|
test "project paths normalize separators without URL encoding" {
  let tag = @readtags.parse("foo\t.\\目录//./a #1.c\t11")[0]
  assert_eq(tag.project_path(), Some("目录/a #1.c"))
  assert_eq(tag.source_url("."), Some("./%E7%9B%AE%E5%BD%95/a%20%231.c#L11"))
}
