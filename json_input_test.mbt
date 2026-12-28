///|
test "Ctags JSON lines preserve long kinds, scope and decoded text" {
  let input =
    #|{"_type":"ptag","name":"JSON_OUTPUT_VERSION","path":"1.0"}
    #|{"_type":"tag","name":"查询","path":"C:\\new\\x.c","pattern":"/^a\\tb$/","kind":"function","line":12,"file":true,"language":"C","scope":"Parser","scopeKind":"struct","epoch":9007199254740993,"_meta":"ignored"}
    #|{"_type":"tag","name":"查询","path":"b.c","line":2,"pattern":false,"kind":"member","file":false,"inherits":false}
  let tags = @readtags.parse_jsonl(
    "\uFEFF" + input.replace_all(old="\n", new="\r\n"),
  )
  assert_eq(tags.length(), 2)
  assert_eq(tags[0].file, "C:\\new\\x.c")
  assert_eq(tags[0].name, "查询")
  assert_eq(tags[0].address, "/^a\\tb$/")
  assert_eq(tags[0].kind, "function")
  assert_eq(tags[0].fields["scope"], "Parser")
  assert_eq(tags[0].fields["scopeKind"], "struct")
  assert_eq(tags[0].fields["epoch"], "9007199254740993")
  assert_eq(tags[0].fields.get("_meta"), None)
  assert_eq(tags[0].location().line, Some(12))
  assert_eq(tags[1].address, "2")
  assert_eq(tags[1].fields.get("file"), None)
  assert_eq(tags[1].fields.get("inherits"), Some("false"))
  assert_true(
    @readtags.query(tags, "查询", fields={ "file": "" }) == [tags[0]],
  )
}

///|
test "line-oriented JSON filters validate skipped records and report line numbers" {
  let reader = @readtags.Reader::json_lines()
  let filter = @readtags.Filter("RUN", ignore_case=true, kind="function")
  assert_true(reader.line("   \t") is None)
  assert_true(reader.line("{\"_type\":\"ptag\"}") is None)
  let record =
    #|{"_type":"tag","name":"run","path":"run.py","kind":"function"}
  let tag = reader.line(record, filter~).unwrap()
  assert_eq(tag.location().line, None)
  assert_eq(tag.address, "")
  let message = try {
    ignore(reader.line("{\"_type\":\"tag\",\"name\":\"skip\"}", filter~))
    ""
  } catch {
    err => "\{err}"
  }
  assert_true(message.contains("JSON tags line 4:"))
  assert_true(reader.line(record, filter~) is Some(_))
  let other =
    #|{"_type":"tag","name":"skip","path":"f.c","line":"12","custom":true}
  assert_true(reader.line(other, filter~) is None)
  let tag = reader.line(other).unwrap()
  assert_eq(tag.fields["custom"], "true")
  assert_eq(tag.source_line(), Some(12))
}

///|
test "reject malformed and ambiguous JSON records" {
  for
    line in [
      "[]", "false", "{}", "not-json", "{\"_type\":\"unrecognized\"}", "{\"_type\":\"tag\",\"name\":\"\",\"path\":\"x.c\"}",
      "{\"_type\":\"tag\",\"name\":\"x\",\"path\":\"\"}",
    ] {
    assert_true((Some(@readtags.parse_jsonl(line)) catch { _ => None }) is None)
  }
  for
    field in [
      "\"name\":\"duplicate\"", "\"line\":0", "\"line\":1.2", "\"line\":false", "\"file\":1",
      "\"pattern\":4", "\"foo\":null", "\"bar\":{}", "\"n\":[]", "\"kind\":false",
      "\"\":true", "\"a\\u0000b\":1", "\"kind\":\"f\\u0000\"", "\"line\":1e0", "\"line\":1.00000000000000001",
      "\"line\":\"2147483648\"",
    ] {
    let line = "{\"_type\":\"tag\",\"name\":\"x\",\"path\":\"f.c\",\{field}}"
    assert_true((Some(@readtags.parse_jsonl(line)) catch { _ => None }) is None)
  }
}
