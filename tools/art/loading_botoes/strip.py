import sys
from PIL import Image
out,h,fxs,gods,states,looks,lang=sys.argv[1:8]
h=int(h); rows=[[f"captures/botoes/{l}_{fx}_{g}_{s}_{lang}_{h}.png" for l in looks.split(",")] for fx in fxs.split(",") for g in gods.split(",") for s in states.split(",")]
W=1080; H=165
o=Image.new("RGB",((W+12)*len(rows[0]),(H+12)*len(rows)),"white")
for r,row in enumerate(rows):
    for c,p in enumerate(row):
        im=Image.open(p).convert("RGB"); o.paste(im.crop((0,im.height-H,W,im.height)),(c*(W+12),r*(H+12)))
o.save(out)
