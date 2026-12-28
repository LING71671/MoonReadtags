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
/// Ctags keeps literal tabs in search patterns. A backslash quotes the next
/// character, including a delimiter or another backslash.
const EX_PATTERN = re"(/([^/\\]|\\.)*/|\?([^?\\]|\\.)*\?)"

///|
fn split_address(text : StringView) -> (StringView, StringView) {
  lexmatch text {
    (
      re"^" +
      ((re"([0-9]+;)?" + EX_PATTERN) as address) +
      re"(;\")?(\t|$)",
      after=fields,
    ) => (address, fields)
    _ => {
      let (raw, fields) = text.split_once("\t").unwrap_or((text, ""))
      (raw.strip_suffix(";\"").unwrap_or(raw), fields)
    }
  }
}

///|
fn parse_entry(
  line : StringView,
  universal : Bool,
  slash : Bool,
  filter : Filter?,
) -> Tag? raise {
  guard line.split_once("\t") is Some((name, rest)) &&
    !name.is_empty() &&
    rest.split_once("\t") is Some((path, tail)) &&
    !path.is_empty() else {
    fail("expected nonempty name, file and address separated by tabs")
  }
  let (address, extensions) = split_address(tail)
  guard !address.is_empty() else { fail("missing tag address") }
  // Compare views before allocating the full tag. Escapes still need validation,
  // even in records excluded by the query.
  let name = if universal && name.contains("\\") {
    decode_field(name, true)[:]
  } else {
    name
  }
  let path = if universal && slash && path.contains("\\") {
    decode_field(path, true)[:]
  } else {
    path
  }
  let keep = match filter {
    None => true
    Some(f) => f.accepts(name, path)
  }
  let mut kind : StringView = ""
  let fields : Map[String, String]? = if keep { Some(Map([])) } else { None }
  for part in extensions.split("\t") {
    if part.is_empty() {
      continue
    }
    match part.split_once(":") {
      Some((key, value)) => {
        guard !key.is_empty() else { fail("missing extension field name") }
        if key == "kind" {
          kind = decoded_kind(value, universal)
        } else if fields is Some(map) {
          map[key.to_owned()] = decode_field(value, universal)
        } else if universal && value.contains("\\") {
          ignore(decode_field(value, true))
        }
      }
      None =>
        if kind.is_empty() {
          kind = decoded_kind(part, universal)
        } else {
          fail("unexpected field without a key")
        }
    }
  }
  guard fields is Some(extras) else { return None }
  if filter is Some(f) && !f.accepts_fields(kind, extras) {
    return None
  }
  Some({
    name: name.to_owned(),
    file: path.to_owned(),
    address: address.to_owned(),
    kind: kind.to_owned(),
    fields: extras,
  })
}

///|
/// A single pass through the index, including producer metadata.
struct Reader {
  mut number : Int32
  mut universal : Bool
  mut slash : Bool
  json_lines : Bool
}

///|
pub fn Reader::Reader() -> Reader {
  // A lone OUTPUT_MODE does not establish whether a backslash in a path
  // is a Windows separator. Only decode filenames when both markers agree.
  { number: 0, universal: false, slash: false, json_lines: false, }
}

///|
/// Read one physical line without its LF. Metadata applies to following rows.
pub fn Reader::line(
  self : Reader,
  raw : StringView,
  filter? : Filter,
) -> Tag? raise {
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
  if self.json_lines {
    return parse_json_entry(line, filter) catch {
      err => fail("JSON tags line \{self.number}: \{err}")
    }
  }
  if line.contains_char('\u0000') {
    fail("tags line \{self.number}: unexpected NUL")
  }
  // --pseudo-tags=* can put !_JSON_OUTPUT_VERSION before !_TAG_FILE_SORTED.
  // Universal Ctags escapes a literal initial '!' in a regular tag name.
  if line.has_prefix("!_") {
    if line.has_prefix("!_TAG_OUTPUT_MODE\t") {
      self.universal = line.has_prefix("!_TAG_OUTPUT_MODE\tu-ctags\t")
    }
    if line.has_prefix("!_TAG_OUTPUT_FILESEP\t") {
      self.slash = line.has_prefix("!_TAG_OUTPUT_FILESEP\tslash\t")
    }
    return None
  }
  let tag = parse_entry(line, self.universal, self.slash, filter) catch {
    err => fail("tags line \{self.number}: \{err}")
  }
  tag
}

///|
/// Read sorted or unsorted tags. Keep duplicate names in their original order.
pub fn parse(text : String) -> Array[Tag] raise {
  Reader().collect(text)
}

///|
fn Reader::collect(reader : Reader, text : String) -> Array[Tag] raise {
  let result = []
  for raw in text.split("\n") {
    if reader.line(raw) is Some(tag) {
      result.push(tag)
    }
  }
  result
}
