///|
let viewer_style =
  #|button{font:600 13px/1.4 system-ui,sans-serif;color:#065f54;border:1px solid #9bc6be;background:#f4fcfa;border-radius:6px;padding:5px 10px;cursor:pointer}
  #|button:hover:enabled{background:#d9f4ed}button:focus-visible{outline:3px solid #2b7bca;outline-offset:2px}
  #|button:disabled{opacity:.48;cursor:default}.code{float:right;margin-left:6px;padding:2px 9px}
  #|dialog{width:min(940px,94vw);max-width:94vw;max-height:92vh;padding:0;border:0;border-radius:12px;color:inherit;box-shadow:0 24px 80px #08142455}
  #|dialog::backdrop{background:#0d2334aa}dialog header,dialog footer{display:flex;align-items:center;gap:12px;margin:0;padding:16px 20px}
  #|dialog header{background:#183246;color:white;flex-wrap:nowrap}dialog h2{margin:0 0 3px;font:600 19px/1.4 ui-monospace,Consolas,monospace;overflow-wrap:anywhere}
  #|#path{color:#beded9;overflow-wrap:anywhere}#code{margin:0;max-height:60vh;overflow:auto;tab-size:4;font:14px/1.65 ui-monospace,Consolas,monospace;background:#fbfcfd}
  #|#code>code{display:block;font:inherit;width:max-content;min-width:100%}#code span{display:block;padding:0 22px 0 0}
  #|#code span::before{position:sticky;left:0;display:inline-block;width:5em;content:attr(data-n);color:#607386;background:#eef2f5;padding-right:12px;text-align:right;margin-right:16px;user-select:none}
  #|#code .hit{background:#fff1b8;color:#352a04}#code .hit::before{background:#ffdb69;color:#493200;font-weight:700}
  #|dialog footer{flex-wrap:wrap;border-top:1px solid #dee5e9}#range{margin-right:auto;font-variant-numeric:tabular-nums;color:#41556a}
  #|@media(max-width:650px){.code{display:block;float:none;margin:5px 0 0}dialog header,dialog footer{gap:8px;padding:12px}#range{width:100%}#code{font-size:12px}#code span::before{width:4em;margin-right:10px}}

///|
/// Source text lives in escaped, inert templates outside the rows. Bound the
/// number of DOM nodes even when the selected file has many thousands of lines.
let viewer_panel =
  #|<dialog id="viewer" aria-labelledby="symbol">
  #| <header><div><h2 id="symbol"></h2><div id="path"></div></div><form method="dialog"><button autofocus>Close</button></form></header>
  #| <pre id="code" tabindex="0" aria-label="Source code"><code></code></pre>
  #| <footer><span id="range" aria-live="polite"></span><button id="earlier">Earlier</button><button id="definition">Definition</button><button id="later">Later</button></footer>
  #|</dialog>
  #|<script>
  #|(()=>{
  #| const byId=id=>document.getElementById(id);
  #| const viewer=byId('viewer'), code=byId('code'), lines=code.firstElementChild;
  #| const earlier=byId('earlier'), later=byId('later'), definition=byId('definition');
  #| const pageSize=100;
  #| let source=[], target=0, start=0;
  #| function show(first,focusLine){
  #|   start=Math.max(0,Math.min(first,source.length-1));
  #|   const end=Math.min(source.length,start+pageSize);
  #|   lines.replaceChildren();
  #|   for(let i=start;i<end;i++){
  #|     const row=document.createElement('span');
  #|     row.dataset.n=i+1;
  #|     row.textContent=source[i]||' ';
  #|     if(i+1===target)row.className='hit';
  #|     lines.append(row);
  #|   }
  #|   earlier.disabled=start===0;
  #|   later.disabled=end===source.length;
  #|   const note=target>source.length?' · Line outside this file':target===0?' · No line number':'';
  #|   byId('range').textContent=(source.length?(start+1)+'–'+end+' of '+source.length:'Empty file')+note;
  #|   const hit=lines.querySelector('.hit');
  #|   code.scrollTop=focusLine&&hit?hit.getBoundingClientRect().top-code.getBoundingClientRect().top+code.scrollTop-code.clientHeight/2:0;
  #|   code.scrollLeft=0;
  #| }
  #| const locate=()=>show(definition.disabled?0:Math.floor((target-1)/pageSize)*pageSize,true);
  #| earlier.onclick=()=>show(start-pageSize,false);
  #| later.onclick=()=>show(start+pageSize,false);
  #| definition.onclick=locate;
  #| document.querySelector('tbody').addEventListener('click',event=>{
  #|   const button=event.target.closest('button.code');
  #|   if(!button)return;
  #|   const cells=button.closest('tr').cells;
  #|   byId('symbol').textContent=cells[0].textContent;
  #|   byId('path').textContent=cells[2].querySelector('a').textContent;
  #|   source=byId(button.dataset.doc).content.textContent.split('\n');
  #|   if(source[source.length-1]==='')source.pop();
  #|   target=Number(button.dataset.line);
  #|   definition.disabled=target===0||target>source.length;
  #|   viewer.showModal();
  #|   locate();
  #| });
  #| viewer.addEventListener('close',()=>{source=[];lines.replaceChildren()});
  #|})();
  #|</script>
