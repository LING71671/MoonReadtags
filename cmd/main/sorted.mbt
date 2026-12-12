///|
/// Read the leading metadata once, then binary-search complete line boundaries
/// in a byte-sorted tags file. Only advance lo past entries smaller than key.
/// hi can itself be the first match, so the subsequent scan starts at lo.
async fn lower_bound(
  file : @fs.File,
  key : Bytes,
  decoder : @readtags.Reader,
) -> Int64 {
  let stream = file.at(0)
  let mut sorted = false
  let mut lo = 0L
  while stream.read_until(b"\n", include_delimiter=true) is Some(line) {
    let raw = @utf8.decode(line).trim_end(chars="\r\n")
    let text = if lo == 0L {
      raw.strip_prefix("\uFEFF").unwrap_or(raw)
    } else {
      raw
    }
    if !text.has_prefix("!_TAG_") && !text.is_empty() {
      break
    }
    if text.has_prefix("!_TAG_FILE_SORTED\t") {
      sorted = text.has_prefix("!_TAG_FILE_SORTED\t1\t")
    }
    ignore(decoder.line(text))
    lo += line.length().to_int64()
  }
  guard sorted else {
    fail(
      "--sorted requires !_TAG_FILE_SORTED set to 1. Omit --sorted to scan the entire file",
    )
  }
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
    // Ctags sorts by unsigned bytes. Bytes.compare orders by length first.
    if line[:end].lexical_compare(key[:]) < 0 {
      lo = start + line.length().to_int64()
    } else {
      hi = start
    }
  }
  lo
}

///|
fn search_key(name : String) -> Bytes raise {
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
  @utf8.encode(name)
}

///|
fn past_matches(line : StringView, key : Bytes, prefix : Bool) -> Bool {
  guard line.split_once("\t") is Some((name, _)) else { return false }
  let bytes = @utf8.encode(name)
  bytes.lexical_compare(key) > 0 && !(prefix && bytes.has_prefix(key))
}
