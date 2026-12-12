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
fn parse_entry(line : StringView, universal : Bool, slash : Bool) -> Tag raise {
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
          fields[key.to_owned()] = decode_field(value, universal)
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
    name: decode_field(parts[0], universal),
    file: decode_field(parts[1], universal && slash),
    address: address.to_owned(),
    kind,
    fields,
  }
}

///|
/// Read sorted or unsorted tags. Keep duplicate names in their original order.
pub fn parse(text : String) -> Array[Tag] raise {
  let result : Array[Tag] = []
  let mut universal = false
  let mut slash = true
  let mut first = true
  let mut i = 0
  for raw in text.split("\n") {
    i += 1
    let raw = if first {
      raw.strip_prefix("\uFEFF").unwrap_or(raw)
    } else {
      raw
    }
    first = false
    let line = raw.trim_end(chars="\r")
    if line.has_prefix("!_TAG_OUTPUT_MODE\t") {
      universal = line.has_prefix("!_TAG_OUTPUT_MODE\tu-ctags\t")
    }
    if line.has_prefix("!_TAG_OUTPUT_FILESEP\t") {
      slash = line.has_prefix("!_TAG_OUTPUT_FILESEP\tslash\t")
    }
    if line.is_empty() || line.has_prefix("!_TAG_") {
      continue
    }
    let entry = parse_entry(line, universal, slash) catch {
      err => fail("tags line \{i}: \{err}")
    }
    result.push(entry)
  }
  result
}
