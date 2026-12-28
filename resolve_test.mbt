///|
test "source matches exact and shortened Ctags patterns without regex evaluation" {
  let source = @readtags.Source(
    "\uFEFFfirst\r\n\r\nfn(input) { a / b }\r\n# define ADD(x,y) x+y\nx?y\n\t含有🎵\na.*b\nabc\n",
  )
  for
    (address, expected) in [
      ("/^first$/", 1),
      ("/^fn(input) { a \\/ b }$/", 3),
      ("/^# define ADD(/", 4),
      ("?^x\\?y$?", 5),
      ("/^\t含有🎵$/", 6),
      ("/^a.*b$/", 7),
      ("?^ab?", 8),
    ] {
    let tag = @readtags.parse("name\tf.c\t\{address};\"\tf")[0]
    assert_eq(source.locate(tag).line, Some(expected))
    assert_eq(tag.location().line, None)
  }
}

///|
test "literal dollars and backslashes are decoded once" {
  let source = @readtags.Source("ends$\nendsExtra\npath\\\n$start\n")
  for
    (address, expected) in [
      ("/^ends\\$$/", 1),
      ("/^path\\\\$/", 3),
      ("/^$start$/", 4),
    ] {
    let tag = @readtags.parse("x\tf.c\t\{address}")[0]
    assert_eq(source.locate(tag).line, Some(expected))
  }
}

///|
test "ambiguous, stale or unsupported patterns do not select an arbitrary definition" {
  let source = @readtags.Source("foo\nfoo\nabc\nabcd\nx / y\n")
  for
    address in [
      "/^foo$/", "?^fo?", "/^abc/", "/^missing$/", "/foo/", "/^/", "/^$/", "/^abc$/;print",
      "/^x / y$/", "/^ab\\c$/", "/^abc\\/", "/^.*$/", ":3",
    ] {
    let tag = @readtags.parse("x\tf.c\t\{address}")[0]
    assert_eq(source.locate(tag).line, None)
  }
  let rows = @readtags.parse(
    "x\tf.c\t/^abc$/\nx\tf.c\t2;/^abc$/\nx\tf.c\t/^abc$/;\"\tf\tline:7",
  )
  assert_eq(source.locate(rows[0]).line, Some(3))
  assert_eq(source.locate(rows[1]).line, Some(2))
  assert_eq(source.locate(rows[2]).line, Some(7))
}

///|
test "offline link, button and label use the same recovered position" {
  let tags = @readtags.parse("x\t./a.c\t/^exact$/\ny\ta.c\t/^same$/")
  let html = @readtags.html_index(tags, ".", sources={
    "a.c": "same\nexact\nsame",
  })
  assert_true(html.contains("href=\"./a.c#L2\""))
  assert_true(html.contains(">./a.c:2</a>"))
  assert_true(html.contains("data-line=\"2\""))
  assert_true(html.contains("href=\"./a.c\""))
  assert_true(html.contains(">a.c</a>"))
  assert_true(html.contains("data-line=\"0\""))
  assert_false(@readtags.html_index(tags, ".").contains("#L2"))
}

///|
test "mixed source line endings agree in the resolver and offline viewer" {
  let text = "\uFEFFfirst\rsecond\r\nthird\nfourth"
  let tags = @readtags.parse("x\ts.c\t/^third$/")
  assert_eq(@readtags.Source(text).locate(tags[0]).line, Some(3))
  let page = @readtags.html_index(tags, ".", sources={ "s.c": text })
  assert_true(page.contains("data-line=\"3\""))
  assert_true(page.contains(">first\nsecond\nthird\nfourth</template>"))
}
