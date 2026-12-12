///|
let usage =
  #|MoonReadtags — query a traditional Universal Ctags index
  #|  list    TAGS [OPTIONS]
  #|  find    TAGS NAME [--prefix] [--ignore-case] [--sorted] [OPTIONS]
  #|  stats   TAGS
  #|Options: --kind KIND --file PATH --offset N --limit N --jsonl
  #|--sorted trusts a byte-sorted file header and skips unrelated ranges.
  #|Use --html HTTPS_SOURCE_ROOT instead of JSON to generate an offline index.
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
