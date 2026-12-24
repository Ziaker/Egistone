"""Embed Motion Lens curves so the graphs also work over file://."""
import json
from pathlib import Path
d=Path(__file__).resolve().parents[1]
curves={}
for k in (4,6):
    data=json.loads((d/f'motion-lens/{k}.json').read_text(encoding='utf8'))
    assert data['frames']==list(range(121))
    curves[k]={key:[round(x+11.78,5) for x in heights] for key,heights in data['height'].items()}
p=d/'index.html'
html=p.read_text(encoding='utf8')
prefix='const series=/*curves*/'
start=html.index(prefix)+len(prefix)
end=html.index(';',start)
p.write_text(html[:start]+json.dumps(curves,separators=(',',':'))+html[end:],encoding='utf8')

