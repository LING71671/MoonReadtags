///|
fn escape_markup(text : String) -> String {
  text
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
  .replace_all(old="'", new="&#39;")
}

///|
/// Emit a standalone document. Only the fixed script can change the DOM.
/// Pass optional source text keyed by Tag::project_path() for offline reading.
/// Only files with a matching tag are included. Each file is embedded once.
pub fn html_index(
  tags : Array[Tag],
  base : String,
  sources? : Map[String, String],
) -> String raise {
  let root = source_base(base)
  let body = StringBuilder()
  body.write_string(
    (
      #|<!doctype html>
      #|<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
      #|<title>Symbol index · MoonReadtags</title>
      #|<style>
      #|*{box-sizing:border-box}body{margin:0;background:#f5f7fa;color:#152537;font:15px/1.5 system-ui,sans-serif}
      #|main{width:min(1060px,94%);margin:36px auto 56px}header,section{display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:14px}
      #|header{margin-bottom:16px}h1{font-size:clamp(26px,4vw,40px);letter-spacing:-.04em;margin:2px 0}
      #|small{color:#186052;font-weight:700;letter-spacing:.1em;text-transform:uppercase}
      #|section{position:sticky;top:0;padding:14px 0;background:#f5f7fa}
      #|input,select{font:inherit;color:inherit;background:white;padding:10px 14px;border:1px solid #9baabe;border-radius:8px}
      #|input{min-width:190px;flex:1}select{max-width:210px}
      #|input:focus-visible,select:focus-visible,a:focus-visible{outline:3px solid #2b7bca;outline-offset:2px}
      #|output{color:#385066;font-variant-numeric:tabular-nums}table{width:100%;table-layout:fixed;border-collapse:collapse;background:white}
      #|td,th{text-align:left;padding:11px 16px;border-bottom:1px solid #dee5e9;overflow-wrap:anywhere}
      #|th{color:#f4f8fa;background:#183246;font-size:13px;font-weight:600}th:first-child{width:38%}th:nth-child(2){width:19%}
      #|td:first-child,td:last-child{font:14px/1.5 ui-monospace,Consolas,monospace}td:nth-child(2){color:#526678}
      #|tr:hover td{background:#edf7f5}a{color:#006758;text-decoration:underline;text-underline-offset:3px}
      #|a:hover{color:#00332b}#none{text-align:center;padding:18px;color:#536b7a}
      #|@media(max-width:650px){section{gap:10px}input{flex-basis:100%}select{max-width:50%;padding:7px}td,th{padding:9px 6px}td,td:first-child,td:last-child{font-size:12px}main{margin-top:20px}output{font-size:13px}}
    ),
  )
  if sources is Some(_) {
    body.write_string(viewer_style)
  }
  body.write_string(
    "</style></head><body><main><header><div><small>MoonReadtags</small><h1>Symbol index</h1></div>",
  )
  let report = stats(tags)
  body.write_string(
    "<span>\{report.symbols} unique names · \{report.files} files</span></header>",
  )
  body.write_string(
    "<section><input id=\"filter\" type=\"search\" aria-label=\"Filter symbols\" aria-keyshortcuts=\"/\" placeholder=\"Search symbols and files…  /\"><select id=\"kind\" aria-label=\"Filter by kind\"><option value=\"\">All kinds</option></select><output id=\"count\" aria-live=\"polite\">\{report.definitions} definitions</output></section>",
  )
  body.write_string(
    "<table><thead><tr><th>Symbol</th><th>Kind</th><th>Source</th></tr></thead><tbody>",
  )
  let files : Map[String, Int32] = Map([])
  let indexes : Map[String, Source] = Map([])
  let templates = StringBuilder()
  for tag in tags {
    let name = escape_markup(tag.name)
    let kind = escape_markup(tag.kind)
    let document = if sources is Some(texts) &&
      tag.project_path() is Some(path) &&
      texts.get(path) is Some(text) {
      Some((path, text))
    } else {
      None
    }
    let mut line = tag.source_line()
    if line is None && document is Some((path, text)) {
      if !indexes.contains(path) {
        indexes[path] = Source(text)
      }
      line = indexes[path].locate(tag).line
    }
    let label = escape_markup(tag.file) +
      (match line {
        None => ""
        Some(n) => ":\{n}"
      })
    let source = match tag.link(root, line) {
      None => label
      Some(url) =>
        "<a href=\"\{escape_markup(url)}\" rel=\"noreferrer\">\{label}</a>"
    }
    body.write_string("<tr><td>\{name}</td><td>\{kind}</td><td>\{source}")
    if document is Some((path, text)) {
      let id = match files.get(path) {
        Some(id) => id
        None => {
          let id = files.length()
          files[path] = id
          // Native text output on Windows expands LF to CRLF. An existing
          // CRLF would become CR CRLF and add a line in the HTML parser.
          let lines = text.replace_all(old="\r\n", new="\n")
          templates.write_string(
            "<template id=\"src-\{id}\">\{escape_markup(lines)}</template>",
          )
          id
        }
      }
      let pos = line.unwrap_or(0)
      body.write_string(
        "<button class=\"code\" data-doc=\"src-\{id}\" data-line=\"\{pos}\" aria-label=\"View \{name} in \{label} offline\">Code</button>",
      )
    }
    body.write_string("</td></tr>\n")
  }
  body.write_string(
    "</tbody></table><p id=\"none\" hidden>No definitions match your search.</p></main>",
  )
  if !files.is_empty() {
    body.write_string(templates.to_string())
    body.write_string(viewer_panel)
  }
  body.write_string(
    (
      #|<script>
      #|const input=document.getElementById('filter'), count=document.getElementById('count');
      #|const kind=document.getElementById('kind');
      #|const entries=Array.from(document.querySelectorAll('tbody tr'),row=>{
      #| const [symbol,type,source]=row.cells;
      #| const label=source.querySelector('a')||source;
      #| return [row,[symbol,type,label].map(c=>c.textContent).join(' ').toLowerCase(),type.textContent];
      #|});
      #|for(const value of [...new Set(entries.map(row=>row[2]))].sort())if(value)kind.add(new Option(value,value));
      #|function filterRows(){
      #| const terms=input.value.toLowerCase().split(/\s+/).filter(Boolean); let matches=0;
      #| for(const [row,text,type] of entries){row.hidden=!!(kind.value&&type!==kind.value)||!terms.every(term=>text.includes(term)); if(!row.hidden)matches++}
      #| count.textContent=matches+' of '+entries.length+' definitions';
      #| document.getElementById('none').hidden=matches!==0;
      #|}
      #|input.addEventListener('input',filterRows);
      #|kind.addEventListener('change',filterRows);
      #|document.addEventListener('keydown',event=>{
      #| if(event.ctrlKey||event.altKey||event.metaKey||event.isComposing||document.querySelector('dialog[open]'))return;
      #| if(event.key==='/'&&event.target!==input&&event.target!==kind){event.preventDefault();input.focus();input.select()}
      #| if(event.key==='Escape'&&event.target===input){event.preventDefault();input.value='';kind.value='';filterRows()}
      #|});
      #|filterRows();
      #|</script></body></html>
    ),
  )
  body.to_string()
}
