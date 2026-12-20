///|
/// Read only distinct files represented on the requested page. Embedding is
/// explicit because the HTML will contain the entire text of each source.
async fn load_sources(
  directory : String,
  tags : Array[@readtags.Tag],
) -> Map[String, String] {
  let root = @fs.realpath(directory)
  guard @fs.kind(root) is Directory else { fail("expected a source directory") }
  let boundary = root
    .replace_all(old="\\", new="/")
    .trim_end(chars="/")
    .to_owned() +
    "/"
  let sources : Map[String, String] = Map([])
  let mut remaining = 16777216L
  for tag in tags {
    guard tag.project_path() is Some(relative) else {
      fail("cannot embed a non-project path: \{tag.file}")
    }
    if sources.contains(relative) {
      continue
    }
    let mut path = root
    for part in relative.split("/") {
      path = path + "/" + part.to_owned()
      if @fs.kind(path, follow_symlink=false) is SymLink {
        fail("cannot embed a symbolic link: \{relative}")
      }
    }
    let resolved = @fs.realpath(path)
    guard resolved.replace_all(old="\\", new="/").has_prefix(boundary) &&
      @fs.kind(resolved) is Regular else {
      fail("expected a regular file under the source root: \{relative}")
    }
    let file = @fs.open(resolved, mode=ReadOnly)
    defer file.close()
    let size = file.size()
    guard size <= remaining else { fail("embedded sources exceed 16 MiB") }
    let bytes = file.read_exactly(size.to_int())
    if bytes.find(b"\x00") is Some(_) {
      fail("cannot embed a binary file: \{relative}")
    }
    sources[relative] = @utf8.decode(bytes)
    remaining -= size
  }
  sources
}
