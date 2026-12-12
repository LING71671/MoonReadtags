///|
/// Filter definitions without relying on the sort order advertised by a producer.
pub fn query(
  tags : Array[Tag],
  name : String,
  prefix~ : Bool = false,
  ignore_case~ : Bool = false,
  kind? : String,
  file? : String,
) -> Array[Tag] {
  let needle = if ignore_case { name.to_lower() } else { name }
  tags.filter(fn(tag) {
    if kind is Some(k) && tag.kind != k {
      return false
    }
    if file is Some(path) && tag.file != path {
      return false
    }
    let symbol = if ignore_case { tag.name.to_lower() } else { tag.name }
    if prefix {
      symbol.has_prefix(needle)
    } else {
      symbol == needle
    }
  })
}

///|
#derive(ToJson)
pub struct Report {
  definitions : Int32
  files : Int32
  symbols : Int32
  by_kind : Map[String, Int32]
}

///|
pub fn stats(tags : Array[Tag]) -> Report {
  let files = Map([])
  let symbols = Map([])
  let kinds = Map([])
  for tag in tags {
    files[tag.file] = true
    symbols[tag.name] = true
    kinds[tag.kind] = kinds.get(tag.kind).unwrap_or(0) + 1
  }
  {
    definitions: tags.length(),
    files: files.length(),
    symbols: symbols.length(),
    by_kind: kinds,
  }
}
