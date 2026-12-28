///|
/// Read Universal Ctags --output-format=json, one object per physical line.
/// Pseudo-tags do not produce a definition. JSON strings are decoded only once.
pub fn Reader::json_lines() -> Reader {
  { ..Reader(), json_lines: true, }
}

///|
/// Read a complete Universal Ctags JSON Lines index in its original order.
pub fn parse_jsonl(text : String) -> Array[Tag] raise {
  Reader::json_lines().collect(text)
}

///|
fn required_text(row : Map[String, Json], key : String) -> String raise {
  guard row.get(key) is Some(String(value)) && !value.is_empty() else {
    fail("expected a nonempty string for \{key}")
  }
  value
}

///|
/// Preserve the original spelling of integer fields, including values which
/// cannot be represented exactly as doubles.
fn json_field(key : String, value : Json) -> String raise {
  match value {
    String(s) => s
    True => "true"
    False => "false"
    Number(_, repr=Some(raw)) =>
      lexmatch raw[:] {
        re"^-?[0-9]+$" => raw
        _ => fail("expected an integer for \{key}")
      }
    _ => fail("expected a string, integer or boolean for \{key}")
  }
}

///|
fn parse_json_entry(line : StringView, filter : Filter?) -> Tag? raise {
  if line.trim().is_empty() {
    return None
  }
  let record = @json.parse(
    line,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  )
  guard record is Object(row) else { fail("expected a Ctags JSON object") }
  match required_text(row, "_type") {
    "ptag" => return None
    "tag" => ()
    _ => fail("expected _type tag or ptag")
  }
  let name = required_text(row, "name")
  let file = required_text(row, "path")
  let kind = match row.get("kind") {
    Some(String(s)) => s
    None => ""
    _ => fail("expected a string for kind")
  }
  let fields : Map[String, String] = Map([])
  for key, value in row {
    if key.has_prefix("_") {
      continue
    }
    if key.is_empty() || key.contains_char('\u0000') {
      fail("expected a nonempty field name without NUL")
    }
    if value is String(s) && s.contains_char('\u0000') {
      fail("unexpected NUL in \{key}")
    }
    match key {
      "name" | "path" | "kind" | "pattern" => ()
      "file" =>
        match value {
          True => fields["file"] = ""
          False => ()
          _ => fail("expected a boolean for file")
        }
      "line" => {
        let number = json_field(key, value)
        guard positive(number[:]) is Some(_) else {
          fail("expected a positive line number")
        }
        fields["line"] = number
      }
      _ => fields[key] = json_field(key, value)
    }
  }
  let address = match row.get("pattern") {
    Some(String(s)) => s
    Some(False) | None => fields.get("line").unwrap_or("")
    _ => fail("expected a string or false for pattern")
  }
  let tag = Tag::{ name, file, kind, address, fields, }
  if filter is Some(f) && !f.matches(tag) {
    return None
  }
  Some(tag)
}
