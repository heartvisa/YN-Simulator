# The front page picture: a corner store at night, under the street lights. All drawn here.
import random
random.seed(7)
W,H=1280,380; G=300
o=[];a=o.append
a(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" preserveAspectRatio="xMaxYMax slice" aria-hidden="true"><defs>'
'<linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1a1526"/><stop offset=".6" stop-color="#3a2450"/><stop offset="1" stop-color="#8a3f55"/></linearGradient>'
'<linearGradient id="c" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffb347" stop-opacity=".55"/><stop offset="1" stop-color="#ffb347" stop-opacity="0"/></linearGradient>'
'<linearGradient id="r" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2a2138"/><stop offset="1" stop-color="#15101f"/></linearGradient>'
'<linearGradient id="f" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#1a1526"/><stop offset=".55" stop-color="#1a1526" stop-opacity=".78"/><stop offset="1" stop-color="#1a1526" stop-opacity="0"/></linearGradient>'
'<linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff3cf"/><stop offset="1" stop-color="#ffc561"/></linearGradient></defs>')
a(f'<rect width="{W}" height="{G}" fill="url(#s)"/>')
a('<path d="M668 56a30 30 0 1 0 26 42a25 25 0 1 1-26-42z" fill="#ffe9c4"/>')
# far roofs and trees
x=0
while x<W:
    w=random.randint(50,110);h=random.randint(26,62);a(f'<path d="M{x} {G}V{G-h}h{w}V{G}z" fill="#2b1e3d"/>')
    for k in range(random.randint(0,3)): a(f'<rect x="{x+8+k*20}" y="{G-h+10}" width="8" height="10" fill="#ffb347" opacity=".5"/>')
    x+=w+random.randint(0,16)
# power poles and lines
P=[470,760,1060,1340]
for i,x in enumerate(P):
    a(f'<path d="M{x} {G}V70M{x-34} 86h68M{x-24} 104h48" stroke="#120d1b" stroke-width="7" fill="none"/>')
for p,q in zip([160]+P,P):
    for y in(84,84,102):
        d=random.randint(16,34); a(f'<path d="M{p} {y}Q{(p+q)//2} {y+d*2} {q} {y}" stroke="#120d1b" stroke-width="2" fill="none"/>')
# the store
X,Y,WW=770,150,360
a(f'<path d="M{X} {G}V{Y}h{WW}V{G}z" fill="#3b2947"/><path d="M{X-8} {Y-14}h{WW+16}v18H{X-8}z" fill="#241a30"/>')
a(f'<rect x="{X+30}" y="{Y-54}" width="230" height="44" rx="4" fill="#e23b4e"/><rect x="{X+34}" y="{Y-50}" width="222" height="36" rx="2" fill="none" stroke="#ffd9a0" stroke-width="2"/>')
a(f'<text x="{X+145}" y="{Y-24}" text-anchor="middle" font-family="Bowlby,sans-serif" font-size="23" fill="#fff3d6">BODEGA 24/7</text>')
for k in range(12): a(f'<path d="M{X+10+k*28} {Y+18}h28v22a14 14 0 0 1-28 0z" fill="{"#e23b4e" if k%2 else "#fff0d8"}"/>')
for x,w in((X+24,104),(X+224,112)):
    a(f'<rect x="{x}" y="{Y+58}" width="{w}" height="66" fill="url(#g)"/>')
    for r in range(3):
        y=Y+78+r*20; a(f'<path d="M{x} {y}h{w}" stroke="#a35a2a" stroke-width="2"/>')
        for k in range(int(w/11)): 
            hh=random.randint(7,13); a(f'<rect x="{x+3+k*11}" y="{y-hh}" width="7" height="{hh}" fill="{random.choice(["#d8434f","#3f8f7a","#e7a23a","#5d4b9a","#c96f3a"])}"/>')
a(f'<rect x="{X+146}" y="{Y+56}" width="60" height="{G-Y-56}" fill="#ffd584"/><path d="M{X+176} {Y+56}V{G}" stroke="#8a4a2a" stroke-width="3"/><rect x="{X+150}" y="{Y+64}" width="22" height="13" fill="#3fbf8f"/>')
# ice box, cart
a(f'<rect x="{X+300}" y="{G-48}" width="52" height="48" fill="#d9e6f2"/><rect x="{X+305}" y="{G-42}" width="42" height="15" fill="#3a7fc4"/>')
a(f'<rect y="{G}" width="{W}" height="{H-G}" fill="url(#r)"/><rect y="{G}" width="{W}" height="9" fill="#54415f"/>')
for x in range(20,W,150): a(f'<rect x="{x}" y="348" width="78" height="5" fill="#ffb347" opacity=".55"/>')
a(f'<path d="M{X+24} {G+9}h{WW-24}l60 70H{X-40}z" fill="#ffc561" opacity=".16"/>')
# street lights
for x in(706,1190):
    a(f'<path d="M{x} {G+4}V64q0-14 14-14h34" stroke="#120d1b" stroke-width="7" fill="none"/><path d="M{x+40} 46h34l6 10h-46z" fill="#120d1b"/><rect x="{x+42}" y="56" width="32" height="4" fill="#ffe0a3"/><path d="M{x+42} 60h32l74 {G-50}h-180z" fill="url(#c)"/>')
# two cars at the curb
def car(x,c,flip=1,s=1.0):
    a(f'<g transform="translate({x} {G+34}) scale({flip*s} {s})"><ellipse cx="0" cy="3" rx="94" ry="6" fill="#0c0812" opacity=".6"/>'
      f'<path d="M-90-8q-2-20 14-24l34-4 22-20q4-4 12-4h34q8 0 12 5l16 19 26 6q12 3 12 16v6q0 4-5 4H-85q-5 0-5-4z" fill="{c}"/>'
      '<path d="M-28-36l15-14q3-3 8-3h9v17zM9-53h16q6 0 9 4l10 13H9z" fill="#1c1430"/><path d="M-90-16h12v6h-12z" fill="#ff5a4d"/><path d="M80-20h11v8H82z" fill="#fff1c9"/>'
      '<circle cx="-52" cy="-5" r="15" fill="#0f0a17"/><circle cx="-52" cy="-5" r="9" fill="#d7d0e2"/><circle cx="52" cy="-5" r="15" fill="#0f0a17"/><circle cx="52" cy="-5" r="9" fill="#d7d0e2"/><circle cx="-52" cy="-5" r="3" fill="#6b6080"/><circle cx="52" cy="-5" r="3" fill="#6b6080"/></g>')
car(676,'#3f9d86',-1,1.02); car(1130,'#7a3fb0',1,1.05)
# palms by the lot
def palm(x,h,s):
    a(f'<path d="M{x} {G+6}q8-{h//2} -4-{h}" stroke="#0f0a17" stroke-width="{8*s}" fill="none"/>')
    X,Y=x-4,G+6-h
    for dx,dy in((-62,20),(-54,-8),(-30,-28),(4,-34),(36,-24),(58,-4),(60,24)):
        dx*=s;dy*=s; a(f'<path d="M{X} {Y}q{dx*.5:.0f} {dy-14*s:.0f} {dx:.0f} {dy+16*s:.0f}q{-dx*.35:.0f} {-20*s:.0f} {-dx:.0f} {-dy-16*s:.0f}z" fill="#0f0a17"/>')
palm(1246,226,1.15)
a(f'<rect width="640" height="{H}" fill="url(#f)"/>')
a('</svg>')
s=''.join(o); open('art.svg','w').write(s); print(len(s))
