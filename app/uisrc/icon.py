from playwright.sync_api import sync_playwright
import base64
f=base64.b64encode(open('anton.ttf','rb').read()).decode()
h=lambda n,t,w:f'''<style>@font-face{{font-family:A;src:url(data:font/ttf;base64,{f})}}body{{margin:0;background:transparent}}</style><svg xmlns="http://www.w3.org/2000/svg" width="{n}" height="{n}" viewBox="0 0 256 256"><defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2a2560"/><stop offset=".5" stop-color="#b03f86"/><stop offset=".78" stop-color="#ff5f86"/><stop offset="1" stop-color="#ffa552"/></linearGradient><clipPath id="c"><rect x="8" y="8" width="240" height="240" rx="52"/></clipPath></defs><g clip-path="url(#c)"><rect width="256" height="256" fill="url(#g)"/>{w}</g><text x="128" y="{t[1]}" font-family="A" font-size="{t[0]}" fill="#fff8ef" text-anchor="middle">YN</text></svg>'''
sky='<path d="M0 256V196h26v-30h30v44h22v-62h34v50h30v-72h30v60h26v-34h30v46h28v58z" fill="#15183a"/><path d="M36 178h6v6h-6zM90 162h6v6h-6zM90 178h6v6h-6zM152 140h6v6h-6zM152 156h6v6h-6zM206 180h6v6h-6z" fill="#ffd08a"/>'
with sync_playwright() as p:
    b=p.chromium.launch(executable_path='/usr/bin/google-chrome')
    for n in (256,48,32,16):
        g=b.new_page(viewport={'width':n,'height':n}); g.set_content(h(n,(150,170) if n>32 else (190,202),sky if n>32 else '')); g.wait_for_timeout(200); g.screenshot(path=f'../winres/i{n}.png',omit_background=True)
    b.close()
