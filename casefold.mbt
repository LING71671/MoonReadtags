///|
/// Unicode default full case folding (C + F), without normalization. The
/// same key must drive equality, prefix matches and the cached name order.
fn fold_name(name : String) -> String {
  if name.find_by(c => !c.is_ascii()) is None {
    return name.to_lower()
  }
  let out = StringBuilder(capacity=name.length())
  for c in name {
    if c.is_ascii() {
      out.write_char(c.to_ascii_lowercase())
    } else if fold_special.get(c.to_int()) is Some(expansion) {
      out.write_string(expansion)
    } else {
      out.write_char(fold_range(c))
    }
  }
  out.to_string()
}

///|
/// Find the first range ending at or after c. Alternating pairs of upper
/// and lower case letters are represented with a stride of two.
fn fold_range(c : Char) -> Char {
  let code = c.to_int()
  let mut lo = 0
  let mut hi = fold_ranges.length()
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    let (_, last, _, _) = fold_ranges[mid]
    if last < code {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  if lo < fold_ranges.length() {
    let (first, _, step, delta) = fold_ranges[lo]
    if code >= first && (code - first) % step == 0 {
      return (code + delta).to_char().unwrap_or(c)
    }
  }
  c
}
