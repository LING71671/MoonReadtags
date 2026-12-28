///|
/// All optional source reads, including editor lookups, share the same path
/// and size checks. Never infer a source directory from a tags file.
priv struct SourceRoot {
  root : String
  boundary : String
  mut remaining : Int64
}

///|
async fn open_root(directory : String) -> SourceRoot {
  guard !directory.is_empty() else { fail("expected a source directory") }
  // Inspect the selected directory before realpath follows a final link.
  // Trailing separators and '/.' would otherwise cause lstat to follow it.
  let mut entry = directory[:]
  while true {
    let trimmed = entry.trim_end(chars="/\\")
    if trimmed.is_empty() || trimmed.has_suffix(":") {
      break
    }
    if trimmed.has_suffix("/.") || trimmed.has_suffix("\\.") {
      entry = trimmed[:trimmed.length() - 1]
    } else {
      entry = trimmed
      break
    }
  }
  guard @fs.kind(entry, follow_symlink=false) is Directory else {
    fail("expected a source directory, not a symbolic link")
  }
  let root = @fs.realpath(directory)
  guard @fs.kind(root) is Directory else { fail("expected a source directory") }
  let boundary = root
    .replace_all(old="\\", new="/")
    .trim_end(chars="/")
    .to_owned() +
    "/"
  { root, boundary, remaining: 16777216L, }
}

///|
fn checked_path(tag : @readtags.Tag) -> String raise {
  guard tag.project_path() is Some(relative) else {
    fail("cannot read a non-project path: \{tag.file}")
  }
  relative
}

///|
async fn SourceRoot::read(self : SourceRoot, relative : String) -> String {
  let mut path = self.root
  for part in relative.split("/") {
    path = path + "/" + part.to_owned()
    if @fs.kind(path, follow_symlink=false) is SymLink {
      fail("cannot read a symbolic link: \{relative}")
    }
  }
  let resolved = @fs.realpath(path)
  guard resolved.replace_all(old="\\", new="/").has_prefix(self.boundary) &&
    @fs.kind(resolved) is Regular else {
    fail("expected a regular file under the source root: \{relative}")
  }
  let file = @fs.open(resolved, mode=ReadOnly)
  defer file.close()
  let size = file.size()
  guard size <= self.remaining else { fail("source files exceed 16 MiB") }
  let bytes = file.read_exactly(size.to_int())
  // A session survives individual request errors. Charge bytes already
  // read even when the file turns out to be binary or invalid UTF-8.
  self.remaining -= size
  if bytes.find(b"\x00") is Some(_) {
    fail("cannot read a binary file: \{relative}")
  }
  @utf8.decode(bytes)
}

///|
/// Read only distinct files represented on the requested HTML page.
async fn load_sources(
  directory : String,
  tags : Array[@readtags.Tag],
) -> Map[String, String] {
  let root = open_root(directory)
  let sources : Map[String, String] = Map([])
  for tag in tags {
    let relative = checked_path(tag)
    if !sources.contains(relative) {
      sources[relative] = root.read(relative)
    }
  }
  sources
}

///|
priv struct Resolver {
  root : SourceRoot
  files : Map[String, @readtags.Source]
}

///|
async fn resolver_for(directory : String?) -> Resolver? {
  match directory {
    Some(path) => Some({ root: open_root(path), files: Map([]), })
    None => None
  }
}

///|
/// Source files are opened only for pattern-only hits on the requested page.
async fn locate(
  tag : @readtags.Tag,
  resolver : Resolver?,
) -> @readtags.Location {
  let position = tag.location()
  guard resolver is Some(cache) &&
    position.line is None &&
    (tag.address.has_prefix("/^") || tag.address.has_prefix("?^")) else {
    return position
  }
  let path = checked_path(tag)
  if !cache.files.contains(path) {
    cache.files[path] = @readtags.Source(cache.root.read(path))
  }
  cache.files[path].locate(tag)
}
