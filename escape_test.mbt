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
  assert_eq(@readtags.parse(row)[0].file, "C:\\new\\tables.c")
  assert_true(
    (Some(@readtags.parse(head + "\\xZZ\tf\t1")) catch { _ => None }) is None,
  )
}
