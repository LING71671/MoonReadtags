///|
fn positive(text : StringView) -> Int32? {
  for c in text {
    if !c.is_ascii_digit() {
      return None
    }
  }
  let n = @string.parse_int(text) catch { _ => return None }
  if n > 0 {
    Some(n)
  } else {
    None
  }
}

///|
/// Compact definition or completion candidate. Lines are one-based and
/// remain absent when the entry only provides an Ex search pattern.
#derive(Eq, ToJson)
pub struct Location {
  name : String
  file : String
  kind : String
  line : Int32?
}

///|
/// Preserve the stored path and resolve the line once for editor clients.
pub fn Tag::location(self : Tag) -> Location {
  {
    name: self.name,
    file: self.file,
    kind: self.kind,
    line: self.source_line(),
  }
}

///|
/// Prefer the explicit line field, then a numeric address or the line number
/// in a Ctags --excmd=combine address. Never evaluate the search pattern.
pub fn Tag::source_line(self : Tag) -> Int32? {
  if self.fields.get("line") is Some(line) && positive(line[:]) is Some(n) {
    return Some(n)
  }
  lexmatch self.address[:] {
    re"^" + (re"[0-9]+" as number) + re";" + EX_PATTERN + re"$" =>
      positive(number)
    _ => positive(self.address[:])
  }
}

///|
fn encode_segment(value : StringView) -> String {
  let result = StringBuilder()
  for b in @utf8.encode(value) {
    let ch = b.to_int().to_char().unwrap()
    if ch.is_ascii_alphabetic() ||
      ch.is_ascii_digit() ||
      "-._~".contains_char(ch) {
      result.write_char(ch)
    } else {
      let digits = b.to_string(radix=16).to_upper()
      result.write_string(if digits.length() == 1 { "%0" } else { "%" })
      result.write_string(digits)
    }
  }
  result.to_string()
}

///|
fn source_base(base : String) -> String raise {
  if base == "." || base == "./" {
    return "."
  }
  guard base.has_prefix("https://") else {
    fail("expected an HTTPS source root or '.'")
  }
  // Check the whole authority (including IPv6 and ports) and the percent
  // escapes. Keep the caller's spelling of an already encoded path.
  let wire = if base.find_by(c => !c.is_ascii()) is Some(_) {
    let encoded = StringBuilder()
    for c in base {
      if c.is_control() || c.is_whitespace() {
        fail("invalid character in source root")
      } else if c.is_ascii() {
        encoded.write_char(c)
      } else {
        encoded.write_string(encode_segment(c.to_string()[:]))
      }
    }
    encoded.to_string()
  } else {
    base
  }
  let parsed = @url.parse(wire)
  guard parsed.host is Some(host) &&
    !host.is_empty() &&
    parsed.userinfo is None &&
    parsed.query is None &&
    parsed.fragment is None else {
    fail(
      "expected an HTTPS host and path without credentials, query or fragment",
    )
  }
  base.trim_end(chars="/").to_owned()
}

///|
/// Return the slash-separated project-relative path for this entry. This
/// checks path syntax only. File readers must also check filesystem boundaries.
pub fn Tag::project_path(self : Tag) -> String? {
  let normalized = self.file.replace_all(old="\\", new="/")
  if normalized.has_prefix("/") ||
    normalized.contains_char(':') ||
    normalized.has_suffix("/") ||
    normalized.has_suffix("/.") {
    return None
  }
  for ch in normalized {
    if ch.is_control() {
      return None
    }
  }
  let segments = []
  for segment in normalized.split("/") {
    if segment.is_empty() || segment == "." {
      continue
    }
    // Reject aliases that a Windows filesystem may silently trim.
    if segment.has_suffix(".") || segment.has_suffix(" ") {
      return None
    }
    segments.push(segment.to_owned())
  }
  if segments.is_empty() {
    return None
  }
  Some(segments.join("/"))
}

///|
fn Tag::link(self : Tag, base : String, line : Int32?) -> String? {
  guard self.project_path() is Some(path) else { return None }
  let segments = path.split("/").map(encode_segment).to_array()
  let hint = match line {
    None => ""
    Some(n) => "#L\{n}"
  }
  Some(base + "/" + segments.join("/") + hint)
}

///|
/// Create a source-browser link under a project root. Paths outside that root
/// deliberately have no link.
pub fn Tag::source_url(self : Tag, base : String) -> String? raise {
  self.link(source_base(base), self.source_line())
}
