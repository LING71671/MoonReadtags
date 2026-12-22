///|
let version = "0.2.0"

///|
let usage =
  #|MoonReadtags — query Universal Ctags indexes
  #|  list    TAGS [OPTIONS]
  #|  find    TAGS NAME [--prefix] [--ignore-case] [--sorted] [OPTIONS]
  #|  stats   TAGS [--input-format tags|json]
  #|  serve   TAGS [--input-format tags|json] [--resolve-sources DIR]
  #|  --version
  #|serve loads a file once. Send find, stats or reload requests as JSON lines on stdin.
  #|--input-format tags|json reads traditional tags (default) or Ctags JSON Lines.
  #|Options: --kind KIND --file PATH --offset N --limit N --jsonl --locations
  #|--locations emits name, file, kind and a one-based line when known.
  #|--resolve-sources DIR fills unique pattern positions for --locations or serve from trusted sources.
  #|--field KEY=VALUE matches an extension field exactly. Repeat with different keys to require all.
  #|--sorted trusts byte (1) or foldcase (2) sorting. --ignore-case needs foldcase for binary search.
  #|--html ROOT generates a searchable index. ROOT is an HTTPS source root or . for relative links.
  #|--embed-sources DIR includes complete UTF-8 files in the HTML. Use only with a trusted index and folder.
  #|Use "-" as TAGS to read stdin. Matching definitions stay in source order.

///|
async fn run(args : ArrayView[String]) -> Unit {
  match args {
    [] | ["--help"] | ["-h"] | ["help"] => println(usage)
    ["--version"] | ["-V"] => println("MoonReadtags \{version}")
    ["stats", path, .. options] => scan(path, input_options(options), None)
    ["serve", path, .. options] => serve(path, options)
    ["list", path, .. options] => {
      let (format, search) = parse_options("", true, options)
      scan(path, format, Some(search))
    }
    ["find", path, name, .. options] => {
      let (format, search) = parse_options(name, false, options)
      scan(path, format, Some(search))
    }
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
