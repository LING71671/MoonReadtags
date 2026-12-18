///|
/// A compiled filter can be reused for every record of an unsorted index.
struct Filter {
  needle : String
  prefix : Bool
  ignore_case : Bool
  kind : String?
  file : String?
  fields : Map[String, String]?
}

///|
/// Match the symbol name and optionally require a file, kind and extension
/// fields. Field values are case-sensitive even when the name is not.
pub fn Filter::Filter(
  name : String,
  prefix~ : Bool = false,
  ignore_case~ : Bool = false,
  kind? : String,
  file? : String,
  fields? : Map[String, String],
) -> Filter {
  let needle = if ignore_case { name.to_lower() } else { name }
  let fields = fields.map(values => values.copy())
  { needle, prefix, ignore_case, kind, file, fields, }
}

///|
fn Filter::accepts(self : Filter, name : StringView, file : StringView) -> Bool {
  if self.file is Some(path) && file != path[:] {
    return false
  }
  let symbol = if self.ignore_case {
    name.to_owned().to_lower()[:]
  } else {
    name
  }
  if self.prefix {
    symbol.has_prefix(self.needle)
  } else {
    symbol == self.needle[:]
  }
}

///|
fn Filter::accepts_fields(
  self : Filter,
  kind : StringView,
  fields : Map[String, String],
) -> Bool {
  if self.kind is Some(k) && kind != k[:] {
    return false
  }
  if self.fields is Some(required) {
    for key, value in required {
      // In particular, a file-local marker (file:) differs from an absent key.
      if fields.get(key) != Some(value) {
        return false
      }
    }
  }
  true
}

///|
pub fn Filter::matches(self : Filter, tag : Tag) -> Bool {
  self.accepts(tag.name, tag.file) && self.accepts_fields(tag.kind, tag.fields)
}

///|
/// Select matching definitions in input order. Every requested extension
/// field must be present and its decoded value must match exactly.
pub fn query(
  tags : Array[Tag],
  name : String,
  prefix~ : Bool = false,
  ignore_case~ : Bool = false,
  kind? : String,
  file? : String,
  fields? : Map[String, String],
) -> Array[Tag] {
  let filter = Filter(name, prefix~, ignore_case~, kind?, file?, fields?)
  tags.filter(tag => filter.matches(tag))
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
/// Count unique names and paths without retaining every full definition.
struct Counter {
  mut definitions : Int32
  files : Map[String, Bool]
  symbols : Map[String, Bool]
  kinds : Map[String, Int32]
}

///|
pub fn Counter::Counter() -> Counter {
  { definitions: 0, files: Map([]), symbols: Map([]), kinds: Map([]), }
}

///|
pub fn Counter::add(self : Counter, tag : Tag) -> Unit {
  self.definitions += 1
  self.files[tag.file] = true
  self.symbols[tag.name] = true
  self.kinds[tag.kind] = self.kinds.get(tag.kind).unwrap_or(0) + 1
}

///|
pub fn Counter::report(self : Counter) -> Report {
  {
    definitions: self.definitions,
    files: self.files.length(),
    symbols: self.symbols.length(),
    by_kind: self.kinds.copy(),
  }
}

///|
pub fn stats(tags : Array[Tag]) -> Report {
  let counter = Counter()
  for tag in tags {
    counter.add(tag)
  }
  counter.report()
}
