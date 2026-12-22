///|
test "untrusted symbols, kinds and file names remain inert text" {
  let rows = @readtags.parse(
    "a</td><script>bad()</script>\tsrc/x & y.c\t7\t<x>\nunsafe\t../outside.c\t1\tf",
  )
  let html = @readtags.html_index(rows, "https://example.org/src")
  assert_true(html.contains("&lt;script&gt;bad()&lt;/script&gt;"))
  assert_false(html.contains("<script>bad()"))
  assert_true(html.contains("https://example.org/src/src/x%20%26%20y.c#L7"))
  assert_true(html.contains("src/x &amp; y.c:7"))
  assert_false(html.contains("href=\"../outside.c"))
  assert_true(
    (Some(@readtags.html_index([], "javascript:x")) catch { _ => None }) is None,
  )
}

///|
test "offline source is escaped and only included for matched project paths" {
  let tags = @readtags.parse(
    "one\t./src/a.c\t1\tf\ntwo\tsrc\\a.c\t2\tf\nthree\t../outer.c\t3\tf\nfour\tb.c\t4\tf",
  )
  let sources : Map[String, String] = {
    "src/a.c": "</template><script>bad()</script>\nif (x < 1 && y > 0) {}",
    "private.c": "NOT_REQUESTED",
    "../outer.c": "OUTSIDE",
  }
  let html = @readtags.html_index(tags, ".", sources~)
  assert_eq(html.split("<template id=").count(), 2)
  assert_eq(html.split("data-doc=\"src-0\"").count(), 3)
  assert_true(html.contains("data-line=\"2\""))
  assert_true(html.contains("&lt;/template&gt;&lt;script&gt;bad()"))
  assert_true(html.contains("x &lt; 1 &amp;&amp; y &gt; 0"))
  assert_false(html.contains("NOT_REQUESTED"))
  assert_false(html.contains("OUTSIDE"))
  assert_false(html.contains("<script>bad()"))
  let plain = @readtags.html_index(tags, ".")
  assert_false(plain.contains("<template"))
  assert_false(plain.contains("<dialog"))
}

///|
test "HTML exposes escaped signatures, qualified scopes and language" {
  let traditional = @readtags.parse(
    "open\tfile.cc\t9;\"\tm\tclass:IO<File>\tsignature:(int flags)\tlanguage:C++\nclose\tfile.cc\t18;\"\tm\tscope:class:File",
  )
  let html = @readtags.html_index(traditional, ".")
  assert_true(html.contains("C++ · class IO&lt;File&gt;"))
  assert_true(html.contains("class:File"))
  assert_true(html.contains("<span class=\"signature\">(int flags)</span>"))
  let json =
    #|{"_type":"tag","name":"open","path":"file.cc","kind":"method","scopeKind":"class","scope":"IO","signature":"()</span><script>bad()</script>"}
  let page = @readtags.html_index(@readtags.parse_jsonl(json), ".")
  assert_true(page.contains("class IO"))
  assert_true(page.contains("()&lt;/span&gt;&lt;script&gt;bad()"))
  assert_false(page.contains("<script>bad()"))
}

///|
test "source line numbers survive native text mode newline translation" {
  let tags = @readtags.parse("second\tx.c\t2\tv")
  let page = @readtags.html_index(tags, ".", sources={
    "x.c": "first\r\nsecond\r\n\r\nfourth\n",
  })
  assert_true(page.contains(">first\nsecond\n\nfourth\n</template>"))
}
