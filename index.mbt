///|
/// One page in input order. has_more describes matches after every filter,
/// not just the number of entries with the same name.
#derive(Eq, ToJson)
pub struct Page {
  items : Array[Tag]
  has_more : Bool
}

///|
/// A reusable index for repeated queries. It owns its records, including the
/// mutable extension maps. Each case mode builds a name order on first use.
struct Index {
  records : Array[Tag]
  mut sensitive : NameOrder?
  mut folded : NameOrder?
}

///|
priv struct NameOrder {
  keys : Array[String]
  rows : Array[Int32]
}

///|
fn Tag::snapshot(self : Tag) -> Tag {
  { ..self, fields: self.fields.copy(), }
}

///|
/// Copy the given records. Use add() to load more definitions incrementally.
pub fn Index::Index(tags : Array[Tag]) -> Index {
  { records: tags.map(tag => tag.snapshot()), sensitive: None, folded: None, }
}

///|
/// Append one definition in source order. Existing pages remain independent.
pub fn Index::add(self : Index, tag : Tag) -> Unit {
  self.records.push(tag.snapshot())
  self.sensitive = None
  self.folded = None
}

///|
pub fn Index::length(self : Index) -> Int32 {
  self.records.length()
}

///|
pub fn Index::stats(self : Index) -> Report {
  stats(self.records)
}

///|
fn Index::order(self : Index, fold : Bool) -> NameOrder {
  let cached = if fold { self.folded } else { self.sensitive }
  if cached is Some(order) {
    return order
  }
  let keys = self.records.map(tag => {
    if fold {
      tag.name.to_lower()
    } else {
      tag.name
    }
  })
  let rows = Array::makei(keys.length(), i => i)
  // Use lexical order so every prefix is a contiguous range. Ties retain
  // their original order even on backends with an unstable array sort.
  rows.sort_by((a, b) => {
    let cmp = keys[a].lexical_compare(keys[b])
    if cmp == 0 {
      a - b
    } else {
      cmp
    }
  })
  let order = NameOrder::{ keys, rows, }
  if fold {
    self.folded = Some(order)
  } else {
    self.sensitive = Some(order)
  }
  order
}

///|
/// Find both ends without manufacturing a sentinel character beyond the
/// prefix. This also works for empty prefixes and non-BMP names.
fn NameOrder::bounds(self : NameOrder, filter : Filter) -> (Int32, Int32) {
  let mut lo = 0
  let mut hi = self.rows.length()
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    if self.keys[self.rows[mid]].lexical_compare(filter.needle) < 0 {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  let first = lo
  hi = self.rows.length()
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    let name = self.keys[self.rows[mid]]
    if name == filter.needle ||
      (filter.prefix && name.has_prefix(filter.needle)) {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  (first, lo)
}

///|
/// A range of identical keys is already in source order. For a narrow prefix
/// sort only the matching row numbers. For broad prefixes walk the original
/// rows, stopping as soon as the next page is known to exist.
fn NameOrder::candidates(
  self : NameOrder,
  filter : Filter,
) -> ArrayView[Int32]? {
  let (start, end) = self.bounds(filter)
  let matches = self.rows[start:end]
  if start == end ||
    self.keys[self.rows[start]] == self.keys[self.rows[end - 1]] {
    return Some(matches)
  }
  if matches.length() > self.rows.length() / 8 {
    return None
  }
  let rows = matches.to_owned()
  rows.sort()
  Some(rows[:])
}

///|
/// Search a snapshot with the same matching rules as query(). Skip offset
/// matching records, then return at most limit results. Omit limit for all.
pub fn Index::search(
  self : Index,
  filter : Filter,
  offset~ : Int32 = 0,
  limit? : Int32,
) -> Page raise {
  guard offset >= 0 && limit.unwrap_or(1) > 0 else {
    fail("offset must be nonnegative and limit must be positive")
  }
  let order = self.order(filter.ignore_case)
  let candidates = order.candidates(filter)
  let count = match candidates {
    Some(rows) => rows.length()
    None => self.length()
  }
  let mut skip = offset
  let items = []
  for i in 0..<count {
    let row = match candidates {
      Some(rows) => rows[i]
      None => {
        if !order.keys[i].has_prefix(filter.needle) {
          continue
        }
        i
      }
    }
    let tag = self.records[row]
    if filter.file is Some(path) && tag.file != path {
      continue
    }
    if !filter.accepts_fields(tag.kind, tag.fields) {
      continue
    }
    if skip > 0 {
      skip -= 1
      continue
    }
    if limit is Some(maximum) && items.length() >= maximum {
      return { items, has_more: true, }
    }
    items.push(tag.snapshot())
  }
  { items, has_more: false, }
}
