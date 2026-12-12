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
