import base64
r=lambda p:open(p,encoding='utf8').read()
css=r('style.css').replace('{{FONT}}',base64.b64encode(open('bowlby.woff2','rb').read()).decode())
art=r('art.svg')
html=f'''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>YN Simulator</title><style>{css}</style></head><body>
<nav aria-label="Pages"><div class="mark">YN Simulator</div>
<button data-p="home">Home</button><button data-p="mods">Mods<span id="n1"></span></button><button data-p="buttons">Buttons</button><button data-p="help">Help</button>
<div class="where" id="where"></div></nav>
<main><div class="in" id="in"></div></main>
<div id="veil">Drop it</div><div id="say" role="status" aria-live="polite"></div>
<dialog id="ask"><h3></h3><p></p><div><button class="btn" value="no">Never mind</button><button class="btn go" value="yes"></button></div></dialog>
<input type="file" id="pick" hidden accept=".zip,.luau,.asi,.dll">
<script>
const ART=`{art}`
{r('info.js')}{r('app.js')}</script></body></html>'''
open('../ui/index.html','w',encoding='utf8').write(html);print(len(html))
