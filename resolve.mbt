///|
/// Source text for one file, used to resolve Ctags search addresses without
/// running Ex commands or a regular expression engine. Zero marks duplicates.
struct Source {
  lines : Map[String, Int32]
  mut ordered : Array[String]?
}

///|
/// Match HTML's newline handling. A lone CR must count as a newline both
/// when recovering positions and when viewing the corresponding source.
fn source_text(text : String) -> String {
  let body = text.strip_prefix("\uFEFF").unwrap_or(text[:])
  if body.contains_char('\r') {
    body
    .to_owned()
    .replace_all(old="\r\n", new="\n")
    .replace_all(old="\r", new="\n")
  } else {
    body.to_owned()
  }
}

///|
/// Index a UTF-8 source file after decoding. Blank lines count towards line
/// numbers but cannot identify a definition.
pub fn Source::Source(text : String) -> Source {
  let lines : Map[String, Int32] = Map([])
  let mut number = 0
  let body = source_text(text)
  for line in body.split("\n") {
    number += 1
    if line.is_empty() {
      continue
    }
    let key = line.to_owned()
    lines[key] = if lines.contains(key) { 0 } else { number }
  }
  { lines, ordered: None, }
}

///|
/// Ctags quotes the delimiter, literal backslashes and a trailing literal
/// dollar. An unescaped final dollar marks a full line; otherwise the producer
/// may have truncated the line. All other characters are literal text.
fn literal_pattern(address : String) -> (String, Bool)? {
  let (delimiter, body) = if address.has_prefix("/^") && address.has_suffix("/") {
    ('/', address[2:address.length() - 1])
  } else if address.has_prefix("?^") && address.has_suffix("?") {
    ('?', address[2:address.length() - 1])
  } else {
    return None
  }
  let result = StringBuilder()
  let mut escaped = false
  let mut exact = false
  for ch in body {
    // Delay a dollar until we know if it was the last character. Character
    // offsets and UTF-16 code unit offsets differ for non-BMP identifiers.
    if exact {
      result.write_char('$')
      exact = false
    }
    if escaped {
      guard ch == delimiter || ch == '\\' || ch == '$' else { return None }
      result.write_char(ch)
      escaped = false
    } else if ch == '\\' {
      escaped = true
    } else if ch == '$' {
      exact = true
    } else if ch == delimiter || ch == '\n' || ch == '\r' || ch == '\u0000' {
      return None
    } else {
      result.write_char(ch)
    }
  }
  let literal = result.to_string()
  if escaped || literal.is_empty() {
    None
  } else {
    Some((literal, exact))
  }
}

///|
fn Source::prefix_line(self : Source, prefix : String) -> Int32? {
  let keys = match self.ordered {
    Some(keys) => keys
    None => {
      let keys = self.lines.keys().to_array()
      keys.sort_by((a, b) => a.lexical_compare(b))
      self.ordered = Some(keys)
      keys
    }
  }
  let mut lo = 0
  let mut hi = keys.length()
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    if keys[mid].lexical_compare(prefix) < 0 {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  guard lo < keys.length() && keys[lo].has_prefix(prefix) else { return None }
  if lo + 1 < keys.length() && keys[lo + 1].has_prefix(prefix) {
    return None
  }
  self.lines.get(keys[lo])
}

///|
/// Keep explicit positions. For a pattern-only tag, fill in the line only
/// when a literal anchored line or prefix identifies exactly one source line.
/// The caller supplies the Source corresponding to tag.file.
pub fn Source::locate(self : Source, tag : Tag) -> Location {
  let location = tag.location()
  if location.line is Some(_) {
    return location
  }
  guard literal_pattern(tag.address) is Some((literal, exact)) else {
    return location
  }
  let match_line = if exact {
    self.lines.get(literal)
  } else {
    self.prefix_line(literal)
  }
  match match_line {
    Some(n) if n > 0 => { ..location, line: Some(n), }
    _ => location
  }
}
