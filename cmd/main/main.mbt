///|
let version = "0.2.1"

///|
let usage =
  #|MoonReadtags — query Universal Ctags indexes
  #|  list    TAGS [OPTIONS]
  #|  find    TAGS NAME [--prefix] [--ignore-case] [--sorted] [OPTIONS]
  #|          Use find TAGS -- NAME when the name begins with --.
  #|  stats   TAGS [--input-format tags|json]
  #|  serve   TAGS [--input-format tags|json] [--resolve-sources DIR]
  #|  --version
  #|serve loads a file once. Send find, stats or reload requests as JSON lines on stdin.
  #|--input-format tags|json reads traditional tags (default) or Ctags JSON Lines.
  #|Options: --kind KIND --file PATH --offset N --limit N --jsonl --locations
  #|--offset skips matches, --limit must be positive. Use decimal integers up to 2147483647.
  #|--locations emits name, file, kind and a one-based line when known.
  #|--resolve-sources DIR fills unique pattern positions for --locations or serve from trusted sources.
  #|--field KEY=VALUE matches an extension field exactly. Repeat with different keys to require all.
  #|--sorted trusts byte (1) or foldcase (2) sorting. --ignore-case needs foldcase for binary search.
  #|--html ROOT generates a searchable index. ROOT is an HTTPS source root or . for relative links.
  #|--embed-sources DIR includes complete UTF-8 files in the HTML. Use only with a trusted index and folder.
  #|Use "-" as TAGS for list, stats or unsorted find on stdin. Results stay in input order.

///|
/// Keep process I/O at the entry point. The same command dispatcher can
/// consume an in-memory byte stream or an interactive stdio pipe.
priv struct Streams {
  input : &@io.BinaryReader
  output : @io.Utf8Writer
}

///|
async fn Streams::run(self : Streams, args : ArrayView[String]) -> Unit {
  match args {
    [] | ["--help"] | ["-h"] | ["help"] => self.output.write(usage + "\n")
    ["--version"] | ["-V"] => self.output.write("MoonReadtags \{version}\n")
    ["stats", path, .. options] => self.scan(path, input_options(options), None)
    ["serve", path, .. options] => self.serve(path, options)
    ["list", path, .. options] => {
      let (format, search) = parse_options("", true, options)
      self.scan(path, format, Some(search))
    }
    ["find", path, .. rest] => {
      let (name, options) = match rest {
        ["--", name, .. opts] => (name, opts)
        [name, .. opts] if !name.has_prefix("--") => (name, opts)
        _ =>
          fail(
            "find requires a name. Use find TAGS -- NAME for names starting with --",
          )
      }
      let (format, search) = parse_options(name, false, options)
      self.scan(path, format, Some(search))
    }
    _ => {
      @stdio.stderr.text.write(usage + "\n")
      @env.exit(2)
    }
  }
}

///|
async fn main {
  let streams = Streams::{ input: @stdio.stdin, output: @stdio.stdout.text, }
  streams.run(@env.args()[1:]) catch {
    err => {
      @stdio.stderr.text.write("\{err}\n")
      @env.exit(1)
    }
  }
}
