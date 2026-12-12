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
/// A single pass through the index, including producer metadata.
struct Reader {
  mut number : Int32
  mut universal : Bool
  mut slash : Bool
}

///|
pub fn Reader::Reader() -> Reader {
  { number: 0, universal: false, slash: true, }
}

///|
/// Read one physical line without its LF. Metadata applies to following rows.
pub fn Reader::line(self : Reader, raw : StringView) -> Tag? raise {
  self.number += 1
  let raw = if self.number == 1 {
    raw.strip_prefix("\uFEFF").unwrap_or(raw)
  } else {
    raw
  }
  let line = raw.trim_end(chars="\r")
  if line.is_empty() {
    return None
  }
  if line.has_prefix("!_TAG_") {
    if line.has_prefix("!_TAG_OUTPUT_MODE\t") {
      self.universal = line.has_prefix("!_TAG_OUTPUT_MODE\tu-ctags\t")
    }
    if line.has_prefix("!_TAG_OUTPUT_FILESEP\t") {
      self.slash = line.has_prefix("!_TAG_OUTPUT_FILESEP\tslash\t")
    }
    return None
  }
  let tag = parse_entry(line, self.universal, self.slash) catch {
    err => fail("tags line \{self.number}: \{err}")
  }
  Some(tag)
}

///|
/// Read sorted or unsorted tags. Keep duplicate names in their original order.
pub fn parse(text : String) -> Array[Tag] raise {
  let reader = Reader()
  let result = []
  for raw in text.split("\n") {
    if reader.line(raw) is Some(tag) {
      result.push(tag)
    }
  }
  result
}
