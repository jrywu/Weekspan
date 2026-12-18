from pathlib import Path
from html import escape
from urllib.parse import quote
from os.path import relpath
root=Path(__file__).resolve().parent.parent/'docs'
root.mkdir(exist_ok=True)
(root/'.nojekyll').touch()
paths=['index.html','pages/index.html','pages/quick-start.html','pages/widgets.html','support/index.html','privacy/index.html']
lines=Path(__file__).with_name('content.txt').read_text().splitlines()
data={}
for i in range(0,len(lines),14):
 fields=[list(map(escape,line.split('|'))) for line in lines[i:i+14]]
 assert list(map(len,fields))==[2,6,3,3,3,3,3,4,2,5,1,1,1,1],i
 data[fields[0][0]]=fields
def folder(code):return root if code=='en' else root/code
assert len(data)==9
for lang,fields in data.items():
 (_,language),titles,hero,views,blurbs,start,widgets,faq,contact,topics,*policy=fields
 base=folder(lang)
 for n,path in enumerate(paths):
  file=base/path
  file.parent.mkdir(exist_ok=True,parents=True)
  def link(f):return relpath(f,file.parent)
  def url(i):return link(base/paths[i])
  def a(i):return f'<a href="{url(i)}"'+(' aria-current="page"' if i==n else '')+'>'+titles[i]+'</a>'
  def mail(topic):return f'<a href="mailto:limeimetw@gmail.com?subject={quote("[Weekspan] "+topic+" ("+lang+")")}">limeimetw@gmail.com</a>'
  menu='\n'.join(f'<a lang="{k}" hreflang="{k}" href="{link(folder(k)/path)}"'+(' aria-current="page"' if k==lang else '')+'>'+v[0][1]+'</a>' for k,v in data.items())
  nav=a(1)+a(4)+a(5)
  top=f'''<!doctype html>
<html lang="{lang}"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{titles[n]} · Weekspan</title>
<link rel="stylesheet" href="{link(root/'site.css')}">
<link rel="icon" href="{link(root/'icon.png')}"></head>
<body><header><nav>
<a class="brand" href="{url(0)}"><img width="42" height="42" src="{link(root/'icon.png')}" alt="">Weekspan</a>
{nav}
<details><summary class="lang">{language} ▾</summary><div>{menu}</div></details>
</nav></header>'''
  cards='<div class="cards">'+''.join(f'<a class="card" href="{url(i)}"><small>0{i-1} →</small><h2>{titles[i]}</h2><p>{blurbs[i-2]}</p></a>' for i in [2,3,4])+'</div>'
  def image(device,view,label):
   src=link(root/'images'/lang/device/(view+'.png'))
   w,h=(1320,2868) if device=='phone' else (2064,2752)
   return f'<a class="{device}" href="{src}"><img width="{w}" height="{h}" alt="Weekspan · {label}" src="{src}"></a>'
  if n==0:
   body=f'''<main><section class="hero"><div>
<small class="tag">iPhone &amp; iPad · iOS 18+</small>
<h1>{hero[0]}<br><mark>{hero[1]}</mark></h1>
<p>{hero[2]}</p>
<div class="actions"><a class="pill" href="{url(1)}">{titles[1]} →</a><a class="pill" href="{url(5)}">{titles[5]}</a></div></div>
<div class="devices">{image('tablet','span','iPad · '+views[0])}{image('phone','threeDay','iPhone · '+views[1])}</div>
</section>{cards}</main>'''
  else:
   if n==1:content=cards+image("tablet","month","iPad · "+views[2])
   if n in (2,3):
    content='<ol>'+''.join('<li>'+p+'</li>' for p in (start if n==2 else widgets))+'</ol>'
   if n==2:content+=image("phone","span","iPhone · "+views[0])
   if n==4:
    content=f'<div class="note"><strong>{contact[0]}</strong><br>{mail("Support")}<p>{contact[1]}</p></div>'
    content+=''.join(f'<h2>{faq[i]}</h2><p>{faq[i+1]}</p>' for i in [0,2])
   if n==5:
    content=''.join(f'<h2>{topics[i]}</h2><p>{s[0]}</p>' for i,s in enumerate(policy))
    content=content.replace('Open-Meteo','<a href="https://open-meteo.com/en/terms">Open-Meteo</a>').replace('MET Norway','<a href="https://api.met.no/doc/TermsOfService">MET Norway</a>')
    content+=f'<div class="note">{topics[4]} · {mail("Privacy")}</div>'
   body='<main class="manual"><aside>'+''.join(a(i) for i in range(1,6))+'</aside><article><small>Weekspan · iPhone &amp; iPad</small><h1>'+titles[n]+'</h1>'+content+'</article></main>'
  license_url=link(root/'license.txt')
  file.write_text(top+'\n'+body+f'\n<footer><span>© 2026 Weekspan · <a href="{license_url}">BSD 3-Clause</a></span>'+nav+'</footer></body></html>\n')
for f in root.rglob('*.html'):
 import re
 for ref in re.findall('(?:href|src)="([^"]+)"',f.read_text()):
  if not ref.startswith(('https://','mailto:')):assert (f.parent/ref).is_file(),(f,ref)
print(len(list(root.rglob('*.html'))),'pages verified')
