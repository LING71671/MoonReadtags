///|
priv struct Search {
  filter : @readtags.Filter
  offset : Int32
  limit : Int32?
  jsonl : Bool
  html : String?
}

///|
fn parse_options(
  name : String,
  all : Bool,
  options : ArrayView[String],
) -> Search raise {
  let mut opts = options
  let mut prefix = all
  let mut ignore_case = false
  let mut kind = None
  let mut file = None
  let mut offset = 0
  let mut limit = None
  let mut jsonl = false
  let mut html = None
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
      ["--html", base, .. rest] => {
        html = Some(base)
        opts = rest
      }
      ["--jsonl", .. rest] => {
        jsonl = true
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
  {
    filter: @readtags.Filter(name, prefix~, ignore_case~, kind?, file?),
    offset,
    limit,
    jsonl,
    html,
  }
}

///|
async fn scan(path : String, search : Search?) -> Unit {
  if path == "-" {
    consume(@stdio.stdin.text, search)
  } else {
    let input = @fs.open(path, mode=ReadOnly)
    defer input.close()
    consume(@io.Utf8Reader(input), search)
  }
}

///|
/// Validate the tail even after the requested page has filled. JSON arrays are
/// written only after a clean EOF. JSONL is explicit, bounded streaming output.
async fn consume(input : @io.Utf8Reader, search : Search?) -> Unit {
  let reader = @readtags.Reader()
  let counts = @readtags.Counter()
  let results = []
  let mut skipped = 0
  let mut written = 0
  let block = StringBuilder()
  let mut size = 0
  let filter = search.map(options => options.filter)
  let carry = StringBuilder()
  let mut partial = false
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
            let encoded = ToJson::to_json(tag).stringify()
            block.write_string(encoded)
            size += encoded.length() + 1
            block.write_char('\n')
            if size >= 16384 {
              @stdio.stdout.text.write(block.to_string())
              block.reset()
              size = 0
            }
          } else {
            results.push(tag)
          }
          written += 1
        }
      }
    }
    if chunk is None {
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
    Some(options) =>
      match options.html {
        Some(base) => println(@readtags.html_index(results, base))
        None => println(ToJson::to_json(results).stringify(indent=2))
      }
  }
}
