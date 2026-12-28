///|
test "honor Universal Ctags escape mode without altering Ex syntax" {
  let text = "\uFEFF!_TAG_OUTPUT_MODE\tu-ctags\t/extended/\n!_TAG_OUTPUT_FILESEP\tslash\t/separator/\n\\x21tag\tsrc/\\xe4\\xb8\\xad.c\t/^\\tfoo$/;\"\tf\tsignature:a\\tb"
  let tag = @readtags.parse(text)[0]
  assert_eq(tag.name, "!tag")
  assert_eq(tag.file, "src/中.c")
  assert_eq(tag.address, "/^\\tfoo$/")
  assert_eq(tag.fields["signature"], "a\tb")
}

///|
test "keep Windows backslash paths and legacy unmarked names" {
  let head = "!_TAG_OUTPUT_MODE\tu-ctags\t/extended/\n!_TAG_OUTPUT_FILESEP\tbackslash\t/windows/\n"
  let row = "n\tC:\\new\\tables.c\t7;\"\tf"
  assert_eq(@readtags.parse(head + row)[0].file, "C:\\new\\tables.c")
  let partial = "!_TAG_OUTPUT_MODE\tu-ctags\t/extended/\n"
  assert_eq(@readtags.parse(partial + row)[0].file, "C:\\new\\tables.c")
  assert_eq(@readtags.parse(row)[0].file, "C:\\new\\tables.c")
  assert_true(
    (Some(@readtags.parse(head + "\\xZZ\tf\t1")) catch { _ => None }) is None,
  )
}

///|
test "decode traditional fields and extended bytes without decoding them twice" {
  let plain = @readtags.parse(
      "x\tC:\\temp\\note.c\t1\tf\tsignature:a\\tb\\n\\r\\\\t\\x41",
    )[0]
  assert_eq(plain.fields["signature"], "a\tb\n\r\\t\\x41")
  let header = "!_TAG_OUTPUT_MODE\tu-ctags\t/mode/\n"
  let row = "\\x21_name\tfile.c\t5\tkind:\\x66\tnote:\\a\\b\\v\\f\\r\\t\\n\\\\\\q\\xE4\\xB8\\xAD"
  let extended = @readtags.parse(header + row)[0]
  assert_eq(extended.name, "!_name")
  assert_eq(extended.kind, "f")
  assert_eq(extended.fields["note"], "\u0007\u0008\u000B\u000C\r\t\n\\\\q中")
  let reader = @readtags.Reader()
  ignore(reader.line("!_TAG_OUTPUT_MODE\tu-ctags\t/mode/"))
  for bad in ["\\x", "\\xF", "\\xAC", "\\x00", "\\xXZ"] {
    let text = "x\tfile.c\t4\tkind:\{bad}"
    let filter = @readtags.Filter("absent")
    assert_true((Some(reader.line(text, filter~)) catch { _ => None }) is None)
  }
}
