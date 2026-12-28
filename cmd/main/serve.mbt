///|
/// One process, one explicitly selected index. No request can change the
/// input file. A failed reload leaves the previous snapshot available.
priv struct Session {
  path : String
  format : InputFormat
  directory : String?
  mut resolver : Resolver?
  mut index : @readtags.Index
}

///|
async fn read_index(path : String, format : InputFormat) -> @readtags.Index {
  let file = @fs.open(path, mode=ReadOnly)
  defer file.close()
  let input = @io.Utf8Reader(file.at(0))
  let reader = format.reader()
  let index = @readtags.Index([])
  while input.read_line() is Some(raw) {
    if reader.line(raw) is Some(tag) {
      index.add(tag)
    }
  }
  index
}

///|
fn[T : @json.FromJson] option(
  request : Map[String, Json],
  key : String,
) -> T? raise {
  match request.get(key) {
    Some(value) =>
      Some(@json.from_json(value)) catch {
        err => raise Failure("invalid \{key}: \{err}")
      }
    None => None
  }
}

///|
fn request_number(
  request : Map[String, Json],
  key : String,
  fallback : Int32,
) -> Int32 raise {
  match request.get(key) {
    None => fallback
    Some(Number(_, repr=Some(value))) => page_number(value, key)
    _ => raise Failure("\{key} expects an integer")
  }
}

///|
async fn Session::find_page(
  self : Session,
  request : Map[String, Json],
) -> Map[String, Json] {
  guard option(request, "name") is Some(name) else {
    raise Failure("find requires a name")
  }
  let prefix = option(request, "prefix").unwrap_or(false)
  let ignore_case = option(request, "ignore_case").unwrap_or(false)
  let kind : String? = option(request, "kind")
  let file : String? = option(request, "file")
  let fields : Map[String, String]? = option(request, "fields")
  if fields is Some(values) && (values.contains("") || values.contains("kind")) {
    raise Failure("use nonempty field keys and pass kind separately")
  }
  let offset = request_number(request, "offset", 0)
  let limit = request_number(request, "limit", 50)
  let full = option(request, "full").unwrap_or(false)
  guard 1 <= limit && limit <= 1000 else {
    raise Failure("limit must be between 1 and 1000")
  }
  let filter = @readtags.Filter(
    name,
    prefix~,
    ignore_case~,
    kind?,
    file?,
    fields?,
  )
  let page = self.index.search(filter, offset~, limit~)
  let items = if full {
    ToJson::to_json(page.items)
  } else {
    let positions = []
    for tag in page.items {
      positions.push(locate(tag, self.resolver))
    }
    ToJson::to_json(positions)
  }
  { "items": items, "has_more": Json::boolean(page.has_more) }
}

///|
async fn Session::respond(self : Session, bytes : Bytes) -> Json {
  let mut id : Json = Json::null()
  let reply : Map[String, Json] = try {
    let line = @utf8.decode(bytes)
    let value = @json.parse(
      line,
      reject_duplicate_keys=true,
      preserve_number_repr=true,
    )
    guard value is Object(request) else {
      raise Failure("expected a JSON object")
    }
    match request.get("id") {
      None | Some(Null) => ()
      Some(String(_) as token) | Some(Number(_, ..) as token) => id = token
      _ => raise Failure("id must be a string, number or null")
    }
    let op = option(request, "op").unwrap_or("find")
    for key, _ in request {
      match key {
        "op" | "id" => ()
        "name"
        | "prefix"
        | "ignore_case"
        | "kind"
        | "file"
        | "fields"
        | "offset"
        | "limit"
        | "full" if op == "find" => ()
        _ => raise Failure("unexpected field \{key} for \{op}")
      }
    }
    match op {
      "find" => self.find_page(request)
      "stats" => { "stats": ToJson::to_json(self.index.stats()) }
      "reload" => {
        let next = read_index(self.path, self.format)
        let resolver = resolver_for(self.directory)
        self.index = next
        self.resolver = resolver
        { "definitions": ToJson::to_json(next.length()) }
      }
      _ => raise Failure("expected op find, stats or reload")
    }
  } catch {
    Failure(message) => { "error": Json::string(message) }
    err => { "error": Json::string("\{err}") }
  }
  reply["id"] = id
  Json::object(reply)
}

///|
async fn Streams::serve(
  self : Streams,
  path : String,
  options : ArrayView[String],
) -> Unit {
  guard path != "-" else {
    fail("serve needs a file, stdin is reserved for requests")
  }
  let (format, directory) = match options {
    ["--resolve-sources", path, .. rest] => (input_options(rest), Some(path))
    ["--input-format", value, "--resolve-sources", path] =>
      (input_format(value), Some(path))
    _ => (input_options(options), None)
  }
  let session = Session::{
    path,
    format,
    directory,
    index: read_index(path, format),
    resolver: resolver_for(directory),
  }
  while self.input.read_until(b"\n") is Some(bytes) {
    let response = session.respond(bytes)
    self.output.write(response.stringify() + "\n")
  }
}
