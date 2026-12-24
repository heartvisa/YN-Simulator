# The full guide: guide.md, with the lists that come out of the app itself (settings, what gets set up, credits).
import subprocess,json,base64,html,re,sys,markdown
from playwright.sync_api import sync_playwright
run=lambda *a:json.loads(subprocess.check_output(a))
INFO,SHARE=run('node','-e',"const f=require('fs');console.log(JSON.stringify(new Function(f.readFileSync('info.js','utf8')+';return [INFO,SHARE]')()))")
C=run('go','run','../cmd/names'); SET=json.loads(subprocess.check_output(['go','run','./cmd/sets'],cwd='..'))
PS={'A':'Cross','B':'Circle','X':'Square','Y':'Triangle','LB':'L1','RB':'R1','LT':'L2','RT':'R2'}
def k(t,pad=True):
    def f(m):
        v=m[1]
        return (PS.get(v,('D-pad '+v) if v in('Up','Down','Left','Right') else v)) if pad else v
    return re.sub(r'\{([^}]+)\}',f,t)
nice=lambda t:re.sub(r"(?<=\w)'|'(?=\w)|'(?=\s|$)",'’',t)
def val(s,v):
    if s['kind']=='bool': return 'On' if v else 'Off'
    n=round(v*s['scale'],4); n=int(n) if n==int(n) else n
    u=s.get('unit') or ''
    return (s.get('pre') or '')+f'{n:,}'+(u if u in('%','x') else ' '+{'s':'seconds','h':'hours'}.get(u,u) if u else '')
def rng(s):
    if s['kind']=='bool': return 'On or off'
    f=lambda v:(s.get('pre') or '')+f'{v:,}'
    lo,hi=s.get('min',0),s['max']; u=s.get('unit') or ''
    return f"{f(lo)} to {f(hi)}"+(u if u in('%','x') else ' '+{'s':'seconds','h':'hours'}.get(u,u) if u else '')
sets=''
for m in C:
    x=SET[m['id']]
    if m.get('settings') and m['page']=='mine':
        sets+=f"\n### {nice(m['name'])} settings\n\n| Setting | Starts at | You can set |\n|---|---|---|\n"
        for s in m['settings']:
            if not s.get('test'): sets+=f"| {nice(s['label'])} | {val(s,x['def'][s['key']])} | {rng(s)} |\n"
        if m['id']=='beef': sets+='\nThe rest are in the Opps app on your in-game phone.\n'
same='| Mod | What it sets |\n|---|---|\n'+''.join(f"| {nice(m['name'])} | {nice(m['sameText'])} |\n" for m in C if m.get('sameText') and not m.get('hidden'))
share='| Button | What shares it | What to do |\n|---|---|---|\n'+''.join(f'| {k(nice(a))} | {k(nice(b))} | {k(nice(c))} |\n' for a,b,c in SHARE)
cred='| Mod | Made by |\n|---|---|\n| '+', '.join(nice(m['name']) for m in C if m['page']=='mine')+' | Heartvisa |\n'+''.join(f"| {nice(m['name'])} | {m['by']} |\n" for m in C if m['page']!='mine' and not m.get('hidden') and m.get('by'))+'| ViceHook | Ethan Aldrich |\n| ViseLoader | sylvester, VICEHUSTLING |\n| Controller helper | Drug Dealer mod, comes with The Contractor |\n'
t=open('guide.md').read()
for a,b in(('SETTINGS',sets),('SAME',same),('SHARE',share),('CREDITS',cred)):
    assert t.count(f'[[{a}]]')==1,a; t=t.replace(f'[[{a}]]',b)
slug=lambda x,sep='-':re.sub(r'[^a-z0-9]+','-',x.lower().replace('’','')).strip('-')
md=markdown.Markdown(extensions=['tables','toc','sane_lists'],extension_configs={'toc':{'slugify':slug,'toc_depth':'2-3'}})
h=md.convert(t)
ids=set(re.findall(r'id="([^"]+)"',h)); 
for a in re.findall(r'href="#([^"]+)"',h): assert a in ids,('no such part',a)
top={x['name']:x for x in md.toc_tokens}; allt=[(x['name'],x['id']) for x in md.toc_tokens]
E=html.escape; L=lambda n,i:f'<a href="#{i}">{n}</a>'
fast=[('Install it','Install it'),('Get the ones the app can’t download','The ones you get yourself'),('Know what to do first','Your first hour'),('See the buttons','Every button'),('Understand the money','How money works'),('Add my own music','Our Radio: play your own music'),('Change how hard it is','Every setting in the app'),('Fix something','If something’s wrong'),('Take it out','Turn it off or take it out'),('Back up my progress','Where your progress is saved'),('See who made what','Credits')]
find={}
for x in md.toc_tokens:
    find[x['name']]=x['id']
    for c in x['children']: find.setdefault(c['name'],c['id'])
G=[('Start here',['New in 0.9','Install it','Your first hour','Every button']),('By Heartvisa',['Opps','I’m Bleeding','Real Consequences','Robbery','Self Defense','Speed Limit Sign','Franklin’s Driving Ability','House Safe','Repair Bill','Fair Fight','Total Pain Fix','How money works']),('Street',['ZoeLife','ZoeLife: the trap phone','ZoeLife: building it up','The Contractor','Underground Arms Dealer','Bounty Hunters']),('Fights',['Agii’s Euphoria','Total Pain','Slide','Selector','GunEcho','Prone Firing']),('Cars',['Sorry Officer','Realistic Damage','Real Car Logos','VIbrant','Back Seat Bags']),('Your life',['Homestead','ModMee','Extended Shops','Kingy’s Functional Backpack','TAMED','Our Radio: play your own music','VarIable Weather','Load Where Saved','Better Money Transfer']),('Everything else',['VISE and ViceHook','How the mods affect each other','Every setting in the app','If something’s wrong','Turn it off or take it out','Where your progress is saved','Credits'])]
T={x['name']:x for x in md.toc_tokens[0]['children']} if len(md.toc_tokens)==1 else top
used={n for _,l in G for n in l}; miss=set(T)-used; assert not miss,miss
def idx(n):
    kids=[] if n in('Every setting in the app','New in 0.9') else [c for c in T[n]['children']]
    return f'<li><b>{L(n,T[n]["id"])}</b>'+(': '+', '.join(L(c['name'],c['id']) for c in kids) if kids else '')+'</li>'
def rows(l):
    solo=[n for n in l if '<a' not in idx(n).split('</b>')[1]]; out=''
    for n in l:
        if n not in solo: out+=idx(n)
    return out+('<li>'+', '.join(f'<b>{L(n,T[n]["id"])}</b>' for n in solo)+'</li>' if solo else '')
def gid(n): 
    return T[n]['id'] if n in T else next(c['id'] for x in T.values() for c in x['children'] if c['name']==n)
key='<div class="key"><table><tr><th>I want to</th><th>Go to</th></tr>'+''.join(f'<tr><td>{a}</td><td>{L(b,gid(b))}</td></tr>' for a,b in fast)+'</table>'+''.join(f'<h3 class="g">{E(a)}</h3><ul>{rows(l)}</ul>' for a,l in G)+'</div>'
assert h.count('[[KEY]]')==1; h=h.replace('<p>[[KEY]]</p>',key)
font=base64.b64encode(open('bowlby.woff2','rb').read()).decode()
css=f'''@font-face{{font-family:Bowlby;src:url(data:font/woff2;base64,{font})}}
@page{{size:letter;margin:17mm 17mm 18mm}}*{{box-sizing:border-box}}body{{font:11pt/1.5 Inter,"Segoe UI",Arial,sans-serif;color:#201a2e;margin:0}}a{{color:#6a2bb5;text-decoration:none}}
h1{{font:400 26pt/1.1 Bowlby;margin:0 0 8pt}}h2{{font:400 20pt/1.2 Bowlby;margin:26pt 0 8pt;padding-top:12pt;border-top:2.5pt solid #ffa62e;break-after:avoid}}h2.pg{{break-before:page;margin-top:0}}h3{{font-size:13pt;line-height:1.3;margin:16pt 0 5pt;break-after:avoid}}
h2+p{{break-after:avoid}}p{{margin:6pt 0;orphans:3;widows:3}}ul,ol{{margin:6pt 0;padding-left:18pt}}li{{margin:2.5pt 0;break-inside:avoid}}h3+p,h3+ul,h3+ol{{break-before:avoid}}
table{{border-collapse:collapse;width:100%;margin:8pt 0 10pt}}thead{{display:table-header-group}}tr{{break-inside:avoid}}th{{text-align:left;color:#6d6383;font-size:9.5pt;padding:3pt 8pt 3pt 0;vertical-align:bottom}}td{{border-top:.6pt solid #d8d0e4;padding:4pt 8pt 4pt 0;font-size:10.5pt;line-height:1.4;vertical-align:top}}
code{{font:9.5pt/1.3 "DejaVu Sans Mono",Consolas,monospace;background:#f1ecf8;border-radius:2pt;padding:0 3pt}}.key h3.g{{margin:12pt 0 2pt;font-size:12pt}}.key ul{{list-style:none;padding:0;margin:0}}.key li{{font-size:10pt;line-height:1.45;margin:2pt 0}}'''
# big parts start on their own page
for n in('New in 0.9','Your first hour','Every button','Opps','ZoeLife','The Contractor','Homestead','Agii’s Euphoria','Every setting in the app'):
    i=T[n]['id']; assert h.count(f'<h2 id="{i}">')==1,n; h=h.replace(f'<h2 id="{i}">',f'<h2 class="pg" id="{i}">')
page=f'<!doctype html><html lang=en><meta charset=utf-8><title>YN Simulator - The Full Guide</title><style>{css}</style>{h}'
open('guide.html','w').write(page)
with sync_playwright() as p:
    b=p.chromium.launch(); g=b.new_page(); g.set_content(page); g.wait_for_timeout(400)
    g.pdf(path='../guide.pdf',prefer_css_page_size=True,outline=True,tagged=True,display_header_footer=True,header_template='<span></span>',footer_template='<div style="font:8px Arial;color:#6d6383;width:100%;padding:0 17mm;text-align:right"><span class=pageNumber></span> / <span class=totalPages></span></div>'); b.close()
from pypdf import PdfReader,PdfWriter
w=PdfWriter(clone_from='../guide.pdf'); w.add_metadata({'/Title':'YN Simulator - The Full Guide','/Author':'Heartvisa'}); w.write('../guide.pdf'); print(len(w.pages),'pages')
