///|
let usage =
  #|MoonReadtags — query a traditional Universal Ctags index
  #|  list    TAGS [OPTIONS]
  #|  find    TAGS NAME [--prefix] [--ignore-case] [--sorted] [OPTIONS]
  #|  stats   TAGS
  #|Options: --kind KIND --file PATH --offset N --limit N --jsonl --locations
  #|--locations emits name, file, kind and a one-based line when known.
  #|--field KEY=VALUE matches an extension field exactly. Repeat with different keys to require all.
  #|--sorted trusts a byte-sorted file header and skips unrelated ranges.
  #|--html ROOT generates a searchable index. ROOT is an HTTPS source root or . for relative links.
  #|--embed-sources DIR includes complete UTF-8 files in the HTML. Use only with a trusted index and folder.
  #|Use "-" as TAGS to read stdin. Matching definitions stay in source order.

///|
async fn run(args : ArrayView[String]) -> Unit {
  match args {
    [] | ["--help"] | ["-h"] | ["help"] => println(usage)
    ["stats", path] => scan(path, None)
    ["list", path, .. options] =>
      scan(path, Some(parse_options("", true, options)))
    ["find", path, name, .. options] =>
      scan(path, Some(parse_options(name, false, options)))
    _ => {
      @stdio.stderr.text.write(usage + "\n")
      @env.exit(2)
    }
  }
}

///|
async fn main {
  run(@env.args()[1:]) catch {
    err => {
      @stdio.stderr.text.write("\{err}\n")
      @env.exit(1)
    }
  }
}
