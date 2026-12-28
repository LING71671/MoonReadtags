///|
priv struct SortedQuery {
  name : String
  prefix : Bool
  ignore_case : Bool
}

///|
/// The physical sort order is independent of the caller's match rule.
/// In a foldcase index, even an exact-case search must seek in folded order.
priv struct SortKey {
  key : Bytes
  prefix : Bool
  folded : Bool
}

///|
fn SortKey::compare_name(self : SortKey, name : BytesView) -> Int32 {
  if !self.folded {
    if self.prefix && name.has_prefix(self.key) {
      return 0
    }
    return name.lexical_compare(self.key[:])
  }
  // Universal Ctags compares uppercase ASCII bytes. Lowercasing changes
  // where '_' sorts relative to letters. Leave non-ASCII bytes unchanged.
  for i in 0..<name.length().min(self.key.length()) {
    let c = name[i]
    let folded = if c >= b'a' && c <= b'z' {
      c.to_int() - 32
    } else {
      c.to_int()
    }
    let diff = folded - self.key[i].to_int()
    if diff != 0 {
      return diff
    }
  }
  if self.prefix && name.length() >= self.key.length() {
    0
  } else {
    name.length() - self.key.length()
  }
}

///|
/// Read the leading metadata once, then binary-search complete line boundaries
/// in a sorted tags file. Only advance lo past entries smaller than key.
/// hi can itself be the first match, so the subsequent scan starts at lo.
async fn lower_bound(
  file : @fs.File,
  query : SortedQuery,
  decoder : @readtags.Reader,
) -> (Int64, SortKey) {
  let stream = file.at(0)
  let mut foldcase = None
  let mut lo = 0L
  while stream.read_until(b"\n", include_delimiter=true) is Some(line) {
    let raw = @utf8.decode(line, ignore_bom=false).trim_end(chars="\r\n")
    let text = if lo == 0L {
      raw.strip_prefix("\uFEFF").unwrap_or(raw)
    } else {
      raw
    }
    if !text.has_prefix("!_") && !text.is_empty() {
      break
    }
    if text.has_prefix("!_TAG_FILE_SORTED\t") {
      foldcase = if text.has_prefix("!_TAG_FILE_SORTED\t1\t") {
        Some(false)
      } else if text.has_prefix("!_TAG_FILE_SORTED\t2\t") {
        Some(true)
      } else {
        None
      }
    }
    ignore(decoder.line(text))
    lo += line.length().to_int64()
  }
  guard foldcase is Some(folded) else {
    fail(
      "--sorted requires !_TAG_FILE_SORTED set to 1 or 2. Omit --sorted for a full scan",
    )
  }
  guard folded || !query.ignore_case else {
    fail(
      "--sorted --ignore-case requires a foldcase index with !_TAG_FILE_SORTED set to 2",
    )
  }
  let name = if folded { query.name.to_upper() } else { query.name }
  let key = SortKey::{ key: @utf8.encode(name), prefix: query.prefix, folded, }
  let mut hi = file.size()
  while hi - lo > 8192L {
    let middle = lo + (hi - lo) / 2L
    let probe = file.at(middle - 1L)
    guard probe.read_until(b"\n", include_delimiter=true) is Some(tail) else {
      break
    }
    let start = middle - 1L + tail.length().to_int64()
    if start >= hi {
      break
    }
    guard probe.read_until(b"\n", include_delimiter=true) is Some(line) else {
      break
    }
    guard line.find(b"\t") is Some(end) else {
      fail("invalid sorted index at byte \{start}")
    }
    if key.compare_name(line[:end]) < 0 {
      lo = start + line.length().to_int64()
    } else {
      hi = start
    }
  }
  (lo, key)
}

///|
fn sorted_query(
  name : String,
  prefix : Bool,
  ignore_case : Bool,
) -> SortedQuery raise {
  guard !name.is_empty() else { fail("--sorted requires a nonempty name") }
  for ch in name {
    guard ch.is_ascii_alphabetic() ||
      ch.is_ascii_digit() ||
      "_.$:-".contains_char(ch) else {
      fail(
        "use a plain identifier with --sorted, or omit --sorted for a full scan",
      )
    }
  }
  { name, prefix, ignore_case, }
}

///|
fn SortKey::past_matches(self : SortKey, line : StringView) -> Bool {
  guard line.split_once("\t") is Some((name, _)) else { return false }
  let bytes = @utf8.encode(name)
  self.compare_name(bytes[:]) > 0
}
