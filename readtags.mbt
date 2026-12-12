///|
/// Portable fields from a traditional tags entry. Treat the Ex address as data.
#derive(Eq, ToJson)
pub struct Tag {
  name : String
  file : String
  address : String
  kind : String
  fields : Map[String, String]
}

///|
fn parse_entry(line : StringView) -> Tag raise {
  let parts = line.split("\t").to_array()
  guard parts.length() >= 3 && !parts[0].is_empty() && !parts[1].is_empty() else {
    fail("expected nonempty name, file and address separated by tabs")
  }
  let address = parts[2].strip_suffix(";\"").unwrap_or(parts[2])
  guard !address.is_empty() else { fail("missing tag address") }
  let mut kind = ""
  let fields : Map[String, String] = Map([])
  for part in parts[3:] {
    if part.is_empty() {
      continue
    }
    match part.split_once(":") {
      Some((key, value)) =>
        if key == "kind" {
          kind = value.to_owned()
        } else {
          fields[key.to_owned()] = value.to_owned()
        }
      None =>
        if kind.is_empty() {
          kind = part.to_owned()
        } else {
          fail("unexpected field without a key")
        }
    }
  }
  {
    name: parts[0].to_owned(),
    file: parts[1].to_owned(),
    address: address.to_owned(),
    kind,
    fields,
  }
}

///|
/// Read sorted or unsorted tags. Keep duplicate names in their original order.
pub fn parse(text : String) -> Array[Tag] raise {
  let result : Array[Tag] = []
  for i, raw in text.split("\n").to_array() {
    let line = raw.trim_end(chars="\r")
    if line.is_empty() || line.has_prefix("!_TAG_") {
      continue
    }
    let entry = parse_entry(line) catch {
      err => fail("tags line \{i+1}: \{err}")
    }
    result.push(entry)
  }
  result
}
