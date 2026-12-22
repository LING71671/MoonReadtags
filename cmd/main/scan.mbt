///|
priv enum InputFormat {
  Tags
  JsonLines
}

///|
fn input_format(value : String) -> InputFormat raise {
  match value {
    "tags" => Tags
    "json" | "jsonl" => JsonLines
    _ => fail("--input-format expects tags or json")
  }
}

///|
fn input_options(options : ArrayView[String]) -> InputFormat raise {
  match options {
    [] => Tags
    ["--input-format", value] => input_format(value)
    _ => fail("expected --input-format tags|json")
  }
}

///|
fn InputFormat::reader(self : InputFormat) -> @readtags.Reader {
  match self {
    Tags => @readtags.Reader()
    JsonLines => @readtags.Reader::json_lines()
  }
}

///|
priv struct Search {
  filter : @readtags.Filter
  offset : Int32
  limit : Int32?
  jsonl : Bool
  locations : Bool
  html : String?
  embed : String?
  resolve : String?
  sorted : (Bytes, Bool)?
}

///|
fn parse_options(
  name : String,
  all : Bool,
  options : ArrayView[String],
) -> (InputFormat, Search) raise {
  let mut opts = options
  let mut format = None
  let mut prefix = all
  let mut ignore_case = false
  let mut kind = None
  let mut file = None
  let fields : Map[String, String] = Map([])
  let mut offset = 0
  let mut limit = None
  let mut jsonl = false
  let mut locations = false
  let mut html = None
  let mut embed = None
  let mut resolve = None
  let mut fast = false
  while !opts.is_empty() {
    match opts {
      ["--input-format", value, .. rest] => {
        guard format is None else { fail("duplicate --input-format") }
        format = Some(input_format(value))
        opts = rest
      }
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
      ["--field", v, .. rest] => {
        guard v.split_once("=") is Some((key, value)) && !key.is_empty() else {
          fail("--field expects KEY=VALUE")
        }
        guard key != "kind" else { fail("use --kind to match the tag kind") }
        let key = key.to_owned()
        guard !fields.contains(key) else {
          fail("duplicate --field key: \{key}")
        }
        fields[key] = value.to_owned()
        opts = rest
      }
      ["--sorted", .. rest] => {
        fast = true
        opts = rest
      }
      ["--html", base, .. rest] => {
        html = Some(base)
        opts = rest
      }
      ["--resolve-sources", directory, .. rest] => {
        guard !directory.is_empty() && resolve is None else {
          fail("--resolve-sources expects one source directory")
        }
        resolve = Some(directory)
        opts = rest
      }
      ["--embed-sources", directory, .. rest] => {
        guard !directory.is_empty() && embed is None else {
          fail("--embed-sources expects one source directory")
        }
        embed = Some(directory)
        opts = rest
      }
      ["--jsonl", .. rest] => {
        jsonl = true
        opts = rest
      }
      ["--locations", .. rest] => {
        locations = true
        opts = rest
      }
      ["--offset", v, .. rest] => {
        offset = @string.parse_int(v)
        opts = rest
      }
      ["--limit", v, .. rest] => {
        limit = Some(@string.parse_int(v))
        opts = rest
      }
      _ => fail("invalid or incomplete option: \{opts[0]}")
    }
  }
  guard offset >= 0 && limit.unwrap_or(1) > 0 else {
    fail("offset must be nonnegative and limit must be positive")
  }
  guard !jsonl || html is None else { fail("choose JSONL or HTML output") }
  guard embed is None || html is Some(_) else {
    fail("--embed-sources requires --html")
  }
  guard !locations || html is None else {
    fail("--locations requires JSON or JSONL output")
  }
  guard resolve is None || locations else {
    fail("--resolve-sources requires --locations or serve")
  }
  guard !fast || (!all && !ignore_case) else {
    fail("--sorted requires case-sensitive find")
  }
  if fast && format is Some(JsonLines) {
    fail("--sorted requires traditional tags input")
  }
  let sorted = if fast { Some((search_key(name), prefix)) } else { None }
  let fields = if fields.is_empty() { None } else { Some(fields) }
  (
    format.unwrap_or(Tags),
    {
      filter: @readtags.Filter(
        name,
        prefix~,
        ignore_case~,
        kind?,
        file?,
        fields?,
      ),
      offset,
      limit,
      jsonl,
      locations,
      html,
      embed,
      resolve,
      sorted,
    },
  )
}

///|
async fn scan(path : String, format : InputFormat, search : Search?) -> Unit {
  let reader = format.reader()
  let sorted = match search {
    Some(options) => options.sorted
    None => None
  }
  if path == "-" {
    guard sorted is None else { fail("--sorted needs a seekable file") }
    consume(@stdio.stdin.text, search, reader, sorted)
  } else {
    let input = @fs.open(path, mode=ReadOnly)
    defer input.close()
    match sorted {
      Some((key, _)) => {
        let offset = lower_bound(input, key, reader)
        consume(@io.Utf8Reader(input.at(offset)), search, reader, sorted)
      }
      None => consume(@io.Utf8Reader(input), search, reader, sorted)
    }
  }
}

///|
/// Validate the tail even after the requested page has filled. JSON arrays are
/// written only after a clean EOF. JSONL is explicit, bounded streaming output.
async fn consume(
  input : @io.Utf8Reader,
  search : Search?,
  reader : @readtags.Reader,
  sorted : (Bytes, Bool)?,
) -> Unit {
  let counts = @readtags.Counter()
  let results = []
  let locations = []
  let resolver = match search {
    Some(options) => resolver_for(options.resolve)
    None => None
  }
  let mut skipped = 0
  let mut written = 0
  let block = StringBuilder()
  let mut size = 0
  let filter = search.map(options => options.filter)
  let carry = StringBuilder()
  let mut partial = false
  let mut done = false
  while true {
    let chunk = input.read()
    let text = chunk.unwrap_or("\n")
    let lines = text.split("\n").to_array()
    for i in 0..<(lines.length() - 1) {
      let line = if partial {
        carry.write_string(lines[i].to_owned())
        let full = carry.to_string()
        carry.reset()
        partial = false
        full[:]
      } else {
        lines[i]
      }
      if sorted is Some((key, prefix)) && past_matches(line, key, prefix) {
        done = true
        break
      }
      guard reader.line(line, filter?) is Some(tag) else { continue }
      match search {
        None => counts.add(tag)
        Some(options) => {
          if options.limit is Some(limit) && written >= limit {
            continue
          }
          if skipped < options.offset {
            skipped += 1
            continue
          }
          if options.jsonl {
            let encoded = if options.locations {
              ToJson::to_json(locate(tag, resolver)).stringify()
            } else {
              ToJson::to_json(tag).stringify()
            }
            block.write_string(encoded)
            size += encoded.length() + 1
            block.write_char('\n')
            if size >= 16384 {
              @stdio.stdout.text.write(block.to_string())
              block.reset()
              size = 0
            }
          } else if options.locations {
            locations.push(locate(tag, resolver))
          } else {
            results.push(tag)
          }
          written += 1
          if sorted is Some(_) && options.limit is Some(n) && written == n {
            done = true
            break
          }
        }
      }
    }
    if done || chunk is None {
      break
    }
    let last = lines[lines.length() - 1]
    if !last.is_empty() {
      carry.write_string(last.to_owned())
      partial = true
    }
  }
  match search {
    None => println(ToJson::to_json(counts.report()).stringify(indent=2))
    Some(options) if options.jsonl =>
      if size > 0 {
        @stdio.stdout.text.write(block.to_string())
      }
    Some(options) if options.locations =>
      println(ToJson::to_json(locations).stringify(indent=2))
    Some(options) =>
      match options.html {
        Some(base) => {
          let sources = match options.embed {
            Some(directory) => Some(load_sources(directory, results))
            None => None
          }
          println(@readtags.html_index(results, base, sources?))
        }
        None => println(ToJson::to_json(results).stringify(indent=2))
      }
  }
}
