///|
test "preserve duplicate symbols and extension fields" {
  let input = "!_TAG_FILE_FORMAT\t2\t/format/\r\nrun\tsrc/a.c\t42;\"\tf\tline:42\tsignature:(int x)\r\nrun\tb.c\t/^int run();$/;\"\tkind:function\n"
  let tags = @readtags.parse(input)
  assert_eq(tags.length(), 2)
  assert_eq(tags[0].file, "src/a.c")
  assert_eq(tags[0].fields.get("line"), Some("42"))
  assert_eq(tags[1].kind, "function")
  assert_eq(tags[1].address, "/^int run();$/")
}

///|
test "invalid records fail instead of producing broken links" {
  assert_true((Some(@readtags.parse("foo\tbad")) catch { _ => None }) is None)
  assert_true(
    (Some(@readtags.parse("name\tfile\t")) catch { _ => None }) is None,
  )
  for row in ["name\tfile\t3\t:value", "x\u0000\tfile\t3"] {
    assert_true((Some(@readtags.parse(row)) catch { _ => None }) is None)
  }
}

///|
test "all reserved pseudo-tags are skipped before decoding regular names" {
  let input = "\uFEFF!_JSON_OUTPUT_VERSION\t1.0\t/in development/\r\n!_TAG_FILE_SORTED\t1\t/sorted/\n!_TAG_OUTPUT_MODE\tu-ctags\t/mode/\n\\x21_TAG_TEST\tf.c\t5"
  let tags = @readtags.parse(input)
  assert_eq(tags.length(), 1)
  assert_eq(tags[0].name, "!_TAG_TEST")
}

///|
test "literal tabs in Ex patterns stay inside the address" {
  for
    address in [
      "/^static\tint\tlookup(void)$/", "?^a\\?\t中🎵\tb$?", "12;/^return a \\/\tb;\"\tmore$/",
      "7;?^name\tvalue\\\\?",
    ] {
    let row = "lookup\tone.c\t\{address};\"\tf\tline:12\tfile:"
    let tag = @readtags.parse(row)[0]
    assert_eq(tag.address, address)
    assert_eq(tag.kind, "f")
    assert_eq(tag.fields["line"], "12")
    assert_eq(tag.fields["file"], "")
    let legacy = @readtags.parse("lookup\tone.c\t\{address}")[0]
    assert_eq(legacy.address, address)
    assert_eq(legacy.kind, "")
  }
}
