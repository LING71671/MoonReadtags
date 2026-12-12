///|
let usage =
  #|MoonReadtags — query a traditional Universal Ctags index
  #|  list    TAGS [--kind KIND] [--file PATH]
  #|  find    TAGS NAME [--prefix] [--ignore-case] [--kind KIND] [--file PATH]
  #|  stats   TAGS
  #|All commands return JSON. Symbol matches keep source order.

///|
async fn run(args : ArrayView[String]) -> Unit {
  match args {
    [] | ["--help"] | ["-h"] | ["help"] => println(usage)
    ["stats", path] => {
      let tags = @readtags.parse(@fs.read_text(path))
      println(ToJson::to_json(@readtags.stats(tags)).stringify(indent=2))
    }
    ["list", path, .. options] => search(path, "", true, options)
    ["find", path, name, .. options] => search(path, name, false, options)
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

///|
async fn search(
  path : String,
  name : String,
  all : Bool,
  options : ArrayView[String],
) -> Unit {
  let mut opts = options
  let mut prefix = all
  let mut ignore_case = false
  let mut kind = None
  let mut file = None
  while !opts.is_empty() {
    match opts {
      ["--prefix", .. rest] => {
        prefix = true
        opts = rest
      }
      ["--ignore-case", .. rest] => {
        ignore_case = true
        opts = rest
      }
      ["--kind", v, .. rest] => {
        kind = Some(v)
        opts = rest
      }
      ["--file", v, .. rest] => {
        file = Some(v)
        opts = rest
      }
      _ => fail("invalid or incomplete option: \{opts[0]}")
    }
  }
  let tags = @readtags.parse(@fs.read_text(path))
  let hits = @readtags.query(tags, name, prefix~, ignore_case~, kind?, file?)
  println(ToJson::to_json(hits).stringify(indent=2))
}
