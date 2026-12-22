///|
test "pages preserve duplicates, file-local fields and source order" {
  let input = "parse_url\tz.c\t8\tf\tfile:\nparse\ta.c\t3\tf\tfile:\nParser\tb.h\t4\ts\nPaRse\ta.c\t9\tf\tfile:\nparse\td.c\t5\tf"
  let tags = @readtags.parse(input)
  let index = @readtags.Index(tags)
  let filter = @readtags.Filter(
    "PAR",
    prefix=true,
    ignore_case=true,
    kind="f",
    fields={ "file": "" },
  )
  let first = index.search(filter, limit=2)
  assert_true(first.items == [tags[0], tags[1]])
  assert_true(first.has_more)
  let second = index.search(filter, offset=2, limit=1)
  assert_true(second.items == [tags[3]])
  assert_false(second.has_more)
  assert_true(
    index.search(@readtags.Filter("parse")).items == [tags[1], tags[4]],
  )
  assert_eq(index.stats().files, 4)
  assert_eq(index.length(), 5)
  let end = index.search(filter, offset=2147483647, limit=2147483647)
  assert_false(end.has_more)
  assert_true(end.items.is_empty())
  assert_true(
    (Some(index.search(filter, offset=-1)) catch { _ => None }) is None,
  )
  assert_true((Some(index.search(filter, limit=0)) catch { _ => None }) is None)
}

///|
test "external mutations never affect stored tags or issued pages" {
  let tags = @readtags.parse("ABC\tf.c\t1\tf\tline:2")
  let index = @readtags.Index(tags)
  let upper = @readtags.Filter("ABC")
  let folded = @readtags.Filter("abc", ignore_case=true)
  let page = index.search(upper)
  tags[0].fields["line"] = "5"
  tags.clear()
  assert_eq(page.items[0].source_line(), Some(2))
  page.items[0].fields["line"] = "17"
  assert_eq(index.search(folded).items[0].source_line(), Some(2))
  let tag = @readtags.parse("ABC\tg.c\t3\tf")[0]
  index.add(tag)
  tag.fields["line"] = "400"
  assert_eq(page.items.length(), 1)
  assert_eq(index.search(upper).items.length(), 2)
  assert_eq(index.search(folded).items[1].source_line(), Some(3))
}

///|
test "indexed and linear search agree for unsorted Unicode, rare and broad prefixes" {
  let names = [
    "a", "abcd", "🎵", "A", "a图", "Ab", "ä", "Ä", "abc长", "🎵谱", "ab",
    "z",
  ]
  let index = @readtags.Index([])
  let tags = []
  assert_true(index.search(@readtags.Filter("", prefix=true)).items.is_empty())
  for i in 0..<400 {
    let name = if i == 100 {
      "rare_z"
    } else if i == 271 {
      "rare_a"
    } else {
      names[(i * 7 + i / 13) % names.length()]
    }
    let kind = if i % 3 == 0 { "s" } else { "f" }
    let tag = @readtags.parse(
        "\{name}\t\{i % 5}.c\t\{i + 1}\t\{kind}\tgroup:\{i % 2}",
      )[0]
    tags.push(tag)
    index.add(tag)
  }
  for
    needle in [
      "", "a", "ab", "abc", "🎵", "ä", "Z", "rare", "unknown", "🤔",
    ] {
    for prefix in [false, true] {
      for ignore_case in [false, true] {
        for
          filter in [
            @readtags.Filter(needle, prefix~, ignore_case~),
            @readtags.Filter(
              needle,
              prefix~,
              ignore_case~,
              kind="f",
              file="2.c",
              fields={ "group": "1" },
            ),
          ] {
          let expected = tags.filter(tag => filter.matches(tag))
          assert_true(index.search(filter).items == expected)
          for offset in [0, 1, 7, 30, 401] {
            let page = index.search(filter, offset~, limit=7)
            let lo = offset.min(expected.length())
            let hi = (offset + 7).min(expected.length())
            assert_eq(page.has_more, hi < expected.length())
            assert_true(page.items == expected[lo:hi].to_owned())
          }
        }
      }
    }
  }
}
