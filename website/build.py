from pathlib import Path
import re
from html import escape
from urllib.parse import quote
from os.path import relpath
import sys
# The public App Store page, in the form https://apps.apple.com/app/id<number>.
APP_STORE_URL='https://apps.apple.com/app/id6850118020'
if not re.fullmatch(r'https://apps\.apple\.com/app/id[0-9]+',APP_STORE_URL):
 sys.exit(f'APP_STORE_URL in website/build.py must look like https://apps.apple.com/app/id<number>, not {APP_STORE_URL!r}. Nothing was built.')
root=Path(__file__).resolve().parent.parent/'docs'
store_name='Weekspan – Weekly Planner'
root.mkdir(exist_ok=True)
(root/'.nojekyll').touch()
paths=['index.html','pages/index.html','pages/quick-start.html','pages/widgets.html','support/index.html','privacy/index.html','pages/calendars.html','pages/settings.html','pages/events.html']
lines=Path(__file__).with_name('content.txt').read_text(encoding='utf-8-sig').splitlines()
data={}
for i in range(0,len(lines),23):
 fields=[list(map(escape,line.split('|'))) for line in lines[i:i+23]]
 assert list(map(len,fields))==[2,7,4,3,2,12]+[2]*8+[3,6,4,2,4,2,1,1,1],i
 data[fields[0][0]]=fields
def folder(code):return root if code=='en' else root/code
assert len(data)==9
def icon(path):
 return f'<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="{path}"/></svg>'

symbols={
 1:icon('M12 6Q7 3 2 5v14q5-2 10 1 5-3 10-1V5q-5-2-10 1v14'),
 6:icon('M5 5h14q2 0 2 2v12q0 2-2 2H5q-2 0-2-2V7q0-2 2-2M7 3v4m10-4v4M3 10h18M8 15l3 3 5-5'),
 3:icon('M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h7v7h-7z'),
 4:icon('M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0M9 9a3 3 0 1 1 4 3q-1 .4-1 2m0 3v.1'),
 5:icon('M12 2l8 3v6q0 7-8 11-8-4-8-11V5zM9 12l2 2 4-4')
}
arrow=icon('M4 12h16m-7-7 7 7-7 7')
globe=icon('M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0M3 12h18M12 3q-8 9 0 18 8-9 0-18')
devices=icon('M3 4h8v16H3zM14 3h7v18h-7M6 17h2')
layout_copy={}
for block in Path(__file__).with_name('layouts.txt').read_text(encoding='utf-8-sig').strip().split('\n\n'):
 rows=[list(map(escape,line.split('|'))) for line in block.splitlines()]
 assert list(map(len,rows))==[3,2,6,14,5,4],rows[0]
 layout_copy[rows[0][0]]=rows
assert layout_copy.keys()==data.keys()
share_icon=icon('M8.5 9H7q-2 0-2 2v9q0 2 2 2h10q2 0 2-2v-9q0-2-2-2h-1.5M12 15V2M8.5 5.5L12 2l3.5 3.5')

modes=[
 ('day','Day','M3 4h18v16H3zM8 4v16m3-11h7m-7 4h5m-5 4h7'),
 ('threeDay','3 Days','M2 5h20v14H2zM9 5v14m6-14v14'),
 ('span','Week','M3 5h18v16H3zM3 10h18M7 3v4m10-4v4M7 14h1m3 0h1m3 0h1m-9 3h1m3 0h1m3 0h1'),
 ('month','Month',''.join(f'M{x} {y}h4v4h-4z' for y in (3,10,17) for x in (3,10,17))),
 ('year','Year',''.join(f'M{x} {y}h2v2h-2z' for y in (5,11,17) for x in (2,8,14,20))),
 ('agenda','Agenda','M3 5h.5m0 7H3m0 7h.5M8 5h13M8 12h13M8 19h13')
]
controls=[
 icon('M5 9l7 7 7-7'),
 icon('M2 4h20v16H2zM9 4v16M5 8h1m-1 4h1'),
 icon('M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M7 12l3 3 7-7'),
 None,icon(modes[3][2]),
 icon('M2 14l4-9h12l4 9v6H2zM2 14h6l2 3h4l2-3h6'),
 icon('M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0M15 15l6 6'),
 icon('M10 2h4l1 3 2 1 3-1 2 4-2 2v2l2 2-2 4-3-1-2 1-1 3h-4l-1-3-2-1-3 1-2-4 2-2v-2L2 9l2-4 3 1 2-1zM16 12a4 4 0 1 1-8 0 4 4 0 1 1 8 0'),
 icon('M12 3v18M3 12h18'),
 '<span class="today-key" aria-hidden="true">18</span>',
 '<span class="now-key" aria-hidden="true"><span>11:16</span></span>',
 icon('M3 11V9q0-3 3-3h14l-3-3m3 3-3 3m4 4v2q0 3-3 3H4l3 3m-3-3 3-3')+icon('M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M12 6v6l4 2')+icon('M12 20V9m4-4a4 4 0 1 1-8 0 4 4 0 1 1 8 0M8 16a9 3 0 1 0 8 0'),
 '+2',
 icon('M12 2a10 10 0 1 0 0 20c4 0-1-6 4-6h2q4 0 4-5c0-5-5-9-10-9zM6 12h1m1-4h1m3-2h1m3 3h1')
]

def illustrated_guide(lang,image,labels):
 (_,heading,key),device_notes,descriptions,hints,sharing,options=layout_copy[lang]
 html=f'<fieldset class="view-picker"><legend>{heading}</legend><div class="view-options">'
 for (mode,name,path),description in zip(modes,descriptions):
  title=escape(labels[name])
  checked=' checked' if mode=='span' else ''
  html+=f'<input type="radio" name="view" id="{mode}"{checked}><label for="{mode}">{icon(path)}{title}</label>'
  html+=f'<div class="comparison"><p>{description}</p><div class="pair">'
  for device,model in [('phone','iPhone'),('tablet','iPad')]:
   html+=f'<figure>{image(device,mode,model+" · "+title)}<figcaption>{model} · {title}</figcaption></figure>'
  html+='</div></div>\n'
 html+='</div></fieldset>'
 for model,note in zip(('iPhone','iPad'),device_notes):
  html+=f'<p><strong>{model}</strong> · {note}</p>'
 html+=f'<h2>{key}</h2><dl class="legend">'
 keys=['Calendar Views','Calendar Views','Calendar Views','Today','Month','Inbox','Search','Settings','Add event','Today','Now','Repeat',None,'Calendar Color']
 share_title,*share_notes=sharing
 # The name of the button is in layouts.txt until the app's translations have it. Then both must match.
 assert labels.get('Share Availability',share_title)==share_title,(lang,share_title)
 for symbol,hint,key in zip(controls,hints,keys):
  if key=='Settings':
   html+=f'<dt><span class="sr-only">{share_title}</span>{share_icon}</dt><dd><strong>{share_title}</strong><br>'+'<br>'.join(share_notes)+'</dd>'
  accessible=f'<span class="sr-only">{escape(labels[key])}</span>' if key and symbol else ''
  html+=f'<dt>{accessible}{symbol or escape(labels["Today"])}</dt><dd>{hint}</dd>'
 html+=f'</dl><h2>{escape(labels["Time Grid"])}</h2><dl class="display-options">'
 for name,description in zip(('Calendar Color','Compact Mode','Show Lunar Dates','Weather'),options):
  html+=f'<dt>{escape(labels[name])}</dt><dd>{description}</dd>'
 return html+'</dl>'

settings_copy={}
for block in Path(__file__).with_name('settings.txt').read_text(encoding='utf-8-sig').strip().split('\n\n'):
 steps,notes=[list(map(escape,row.split('|'))) for row in block.splitlines()]
 assert len(steps)==4 and len(notes)==6
 settings_copy[steps[0]]=(steps[1:],notes)
assert settings_copy.keys()==data.keys()
symbols[7]=controls[7]
symbols[8]=icon('M5 5h14q2 0 2 2v12q0 2-2 2H5q-2 0-2-2V7q0-2 2-2M7 3v4m10-4v4M3 10h18M12 13v6m-3-3h6')

events_copy={}
for block in Path(__file__).with_name('events.txt').read_text(encoding='utf-8-sig').strip().split('\n\n'):
 rows=[escape(row,quote=False).split('|') for row in block.splitlines()]
 assert len(rows)==6 and len(rows[0])==3,rows[0]
 events_copy[rows[0][0]]=rows

def settings_page(lang,labels,image,calendar_link,topics):
 steps,notes=settings_copy[lang]
 view,language,weather,theme,activity,about=notes
 visibility,default,color,hours=topics
 _,compact,lunar,forecast=layout_copy[lang][-1]
 days=labels['Days in Week View']
 html=f'<p class="week-path">{symbols[7]}{labels["Settings"]} › {labels["Calendar Views"]}</p>'
 html+=f'<h2 class="week-heading">{days}</h2><p>{steps[0]}</p>'
 html+='<dl class="presets">'
 for count,name in [(5,'Monday–Friday'),(6,'Monday–Saturday'),(7,'Every Day'),('5–7','Custom')]:
  html+=f'<div><dt>{labels[name]}</dt><dd>{count}</dd></div>'
 html+=f'</dl><p>{steps[1]}</p><p class="week-tip">{steps[2]}</p>'
 html+=f'<fieldset class="view-picker"><legend>iPhone &amp; iPad</legend><div class="view-options">'
 for step,(mode,title) in enumerate([('settings','Settings'),('presets','Days in Week View'),('custom','Custom Week')],1):
  checked=' checked' if step==2 else ''
  html+=f'<input type="radio" name="step" id="{mode}"{checked}><label for="{mode}">{step} · {labels[title]}</label>'
  html+='<div class="comparison"><div class="pair">'
  for device,model in [('phone','iPhone'),('tablet','iPad')]:
   caption=model+' · '+labels[title]
   html+=f'<figure>{image(device,mode,caption)}<figcaption>{caption}</figcaption></figure>'
  html+='</div></div>'
 html+='</div></fieldset>'
 groups=[
  (labels['Calendar Views'],[(labels['Default View'],view),(labels['Language'],language),(labels['Show Lunar Dates'],lunar),(labels['Weather'],forecast+' '+weather)]),
  (labels['Time Grid'],[(labels['Day Starts At']+' / '+labels['Day Ends At'],hours[1])]),
  (calendar_link,[visibility,(labels['Calendar Color'],color[1]),(labels['Default Calendar'],default[1])]),
  (labels['Appearance'],[(labels['Compact Mode'],compact),(labels['Colour Scheme'],theme)]),
  (labels['Live Activity'],[(labels['Next Event Countdown'],activity)]),
  (labels['About'],[(labels['Version'],about)])
 ]
 for heading,rows in groups:
  html+=f'<h2>{heading}</h2><dl class="display-options">'
  for label,description in rows:
   html+=f'<dt>{label}</dt><dd>{description}</dd>'
  html+='</dl>'
 return html

for lang,fields in data.items():
 (_,language),titles,hero,views,blurbs,start,choose,week,hours,editing,visibility,default,color,restricted,widgets,widget_sizes,faq,contact,topics,*policy=fields
 app_strings=root.parent/'src'/'Weekspan'/f'{lang}.lproj'/'Localizable.strings'
 app_labels={key:escape(value) for key,value in re.findall(r'^"([^"]+)" = "([^"]+)";',app_strings.read_text(),re.M)}
 events=events_copy[lang]
 titles=titles+[app_labels['Settings'],events[0][1]]
 # {Key} in the copy is the app's own label for that key. A wrong key stops the build.
 def named(text):return re.sub(r'\{([^}]+)\}',lambda m:app_labels[m[1]],text)
 color,restricted=[[row[0],named(row[1]).replace('¶','<br>')] for row in (color,restricted)]
 base=folder(lang)
 badge_width,badge_height=(round(float(v)) for v in re.search(r'width="([\d.]+)" height="([\d.]+)"',(root/'badges'/f'{lang}.svg').read_text()).groups())
 for n,path in enumerate(paths):
  file=base/path
  file.parent.mkdir(exist_ok=True,parents=True)
  def link(f):return relpath(f,file.parent)
  def url(i):return link(base/paths[i])
  def a(i,with_icon=False):return f'<a href="{url(i)}"'+(' aria-current="page"' if i==n else '')+'>'+(symbols[i] if with_icon else '')+titles[i]+'</a>'
  def mail(topic):return f'<a href="mailto:limeimetw@gmail.com?subject={quote("[Weekspan] "+topic+" ("+lang+")")}">limeimetw@gmail.com</a>'
  badge=f'<a class="badge" href="{APP_STORE_URL}"><img width="{badge_width}" height="{badge_height}" alt="{hero[3]}" src="{link(root/"badges"/(lang+".svg"))}"></a>'
  menu='\n'.join(f'<a lang="{k}" hreflang="{k}" href="{link(folder(k)/path)}"'+(' aria-current="page"' if k==lang else '')+'>'+v[0][1]+'</a>' for k,v in data.items())
  nav=a(2)+a(1)+a(4)+a(5)
  top=f'''<!doctype html>
<html lang="{lang}"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{store_name if n==0 else titles[n]+' · Weekspan'}</title>
<link rel="stylesheet" href="{link(root/'site.css')}">
<link rel="icon" href="{link(root/'icon.png')}"></head>
<body><header><nav>
<a class="brand" href="{url(0)}"><img width="42" height="42" src="{link(root/'icon.png')}" alt="">Weekspan</a>
{nav}
<details><summary class="lang">{globe}{language}</summary><div>{menu}</div></details>
</nav></header>'''
  summaries={6:color[0],3:blurbs[0],4:blurbs[1]}
  cards='<div class="cards">'+''.join(f'<a class="card" href="{url(i)}"><span class="icons">{symbols[i]}{arrow}</span><h2>{titles[i]}</h2><p>{summaries[i]}</p></a>' for i in summaries)+'</div>'
  def image(device,view,label):
   src=link(root/'images'/lang/device/(view+'.png'))
   w,h=(1320,2868) if device=='phone' else (2064,2752)
   loading=' loading="lazy"' if (n==1 and view!="span") or (n==7 and view!="presets") or n in (2,6,8) else ""
   return f'<a class="{device}" href="{src}"><img{loading} width="{w}" height="{h}" alt="Weekspan · {label}" src="{src}"></a>'
  if n==0:
   body=f'''<main><section class="hero"><div>
<small class="tag"><strong>{store_name}</strong><span>{devices}iPhone &amp; iPad · iOS 18+</span></small>
<h1>{hero[0]}<br><mark>{hero[1]}</mark></h1>
<p>{hero[2]}</p>
<div class="actions">{badge}<a class="pill" href="{url(2)}">{titles[2]}</a></div></div>
<div class="devices">{image('tablet','span','iPad · '+views[0])}{image('phone','span','iPhone · '+views[0])}</div>
</section>{cards}</main>'''
  else:
   if n in (1,6):
    topics_for_page=(choose,week,hours,editing) if n==1 else (visibility,default,color,restricted)
    content=''.join(f'<section><h2>{heading}</h2><p>{description}</p></section>' for heading,description in topics_for_page)
    if n==1:
     shortcut=f'<a class="settings-link" href="{url(7)}">{symbols[7]}{titles[7]} · {app_labels["Days in Week View"]}{arrow}</a>'
     content=illustrated_guide(lang,image,app_labels)+shortcut+content
   def shots(*names):
    html='<div class="pair">'
    for name,label in names:
     for device,model in [('phone','iPhone'),('tablet','iPad')]:
      html+=f'<figure>{image(device,name,model+" · "+label)}<figcaption>{model} · {label}</figcaption></figure>'
    return html+'</div>'
   def listed(rows):return '<ul class="facts">'+''.join(f'<li>{named(row)}</li>' for row in rows)+'</ul>'
   if n==6:
    parts=content.split('</section>')
    parts[2]+=shots(('colors',app_labels['Settings']))
    parts[3]+=shots(('colorpicker',app_labels['Calendar Color']))
    content='</section>'.join(parts)
   if n==8:
    head,new,reminder,edit,details,mapcard=events
    content=''
    for heading,rows,shot in [(app_labels['New Event'],new,'newevent'),(app_labels['Reminder'],reminder,None),(app_labels['Edit Event'],edit,'editevent'),(app_labels['Event Details'],details,None),(named(head[2]),mapcard,'eventdetails')]:
     content+=f'<section><h2>{heading}</h2>{listed(rows)}{shots((shot,heading)) if shot else ""}</section>'
   if n==7:
    content=settings_page(lang,app_labels,image,a(6),(visibility,default,color,hours))
   if n==3:
    content='<ol>'+''.join('<li>'+p+'</li>' for p in widgets)+'</ol>'
   if n==2:
    # Six first-run steps as title and text pairs. Screenshots reuse the per-locale captures.
    shots={2:('presets',app_labels['Days in Week View']),3:('settings',app_labels['Settings']),4:('span',app_labels['Week'])}
    content='<ol class="steps">'
    for i in range(6):
     title,text=start[2*i:2*i+2]
     extra=''
     if i==0:extra=f'<div class="actions">{badge}</div>'
     if i==5:extra='<ul class="further">'+''.join(f'<li><a href="{url(k)}">{symbols[k]}{titles[k]}</a></li>' for k in (3,6,1))+'</ul>'
     shot=''
     if i in shots:
      mode,label=shots[i]
      shot=f'<figure>{image("phone",mode,"iPhone · "+label)}<figcaption>{label}</figcaption></figure>'
     cls=' class="shot"' if shot else ''
     content+=f'<li{cls}><div><h2>{title}</h2><p>{text}</p>{extra}</div>{shot}</li>'
    content+='</ol>'
   if n==3:
    strings=root.parent/'src'/'WeekspanWidgets'/f'{lang}.lproj'/'Localizable.strings'
    labels=dict(re.findall(r'^"([^"]+)" = "([^"]+)";',strings.read_text(),re.M))
    content+='<div class="widget-gallery">'
    week_size,agenda_size,next_size,lock_title,rectangle,circle=widget_sizes
    for key,title,size,w,h in [('week','Work Week',week_size,1092,1146),('agenda',"Today's Agenda",agenda_size,1092,510),('next','Next Events',next_size,510,510)]:
     src=link(root/'images'/lang/'widgets'/f'{key}.png')
     label=escape(labels[title])
     content+=f'<a class="widget-{key}" href="{src}"><h2>{label}</h2><span class="widget-size">{size}</span><img src="{src}" width="{w}" height="{h}" alt="Weekspan · {label}"></a>'
    content+=f'</div><h2>{lock_title}</h2><dl class="lock-widgets">'
    for title,shape in [('Next Event',rectangle),('Hours Until Next',circle)]:
     content+=f'<dt>{escape(labels[title])}</dt><dd>{shape}</dd>'
    content+='</dl>'
   if n==4:
    content=''.join(f'<h2>{faq[i]}</h2><p>{faq[i+1]}</p>' for i in [0,2])
    content+=f'<section><h2>{contact[0]}</h2><p>{mail("Support")}</p><p>{contact[1]}</p></section>'
   if n==5:
    content=f'<p class="note">{policy[0][0]}</p>'
    content+=''.join(f'<h2>{topics[i]}</h2><p>{s[-1]}</p>' for i,s in enumerate(policy))
    content=content.replace('Open-Meteo','<a href="https://open-meteo.com/en/terms">Open-Meteo</a>').replace('MET Norway','<a href="https://api.met.no/doc/TermsOfService">MET Norway</a>')
   article='<article><small>Weekspan · iPhone &amp; iPad</small><h1>'+titles[n]+'</h1>'+content+'</article>'
   if n in (1,7,8,6,3):
    sidebar='<aside>'+''.join(a(i,True) for i in (1,7,8,6,3))+'</aside>'
    body='<main class="manual">'+sidebar+article+'</main>'
   else:
    body='<main class="standalone">'+article+'</main>'
  license_url=link(root/'license.txt')
  file.write_text(top+'\n'+body+f'\n<footer><span>© 2026 Weekspan · <a href="{license_url}">BSD 3-Clause</a></span>'+nav+'</footer></body></html>\n')
for f in root.rglob('*.html'):
 for ref in re.findall('(?:href|src)="([^"]+)"',f.read_text()):
  if not ref.startswith(('https://','mailto:')):assert (f.parent/ref).is_file(),(f,ref)
print(len(list(root.rglob('*.html'))),'pages verified')
