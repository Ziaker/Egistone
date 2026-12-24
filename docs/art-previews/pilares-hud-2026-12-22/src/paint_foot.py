"""Bake the front relief in each niche. Keep the rest of the existing HUD atlases byte-identical."""
from pathlib import Path
import json,sys,tempfile
import numpy as np
from PIL import Image
import paint as p
from figure_paint import pigments

ROOT=Path(__file__).resolve().parents[1]/'esculturas'
p.WORK=Path(tempfile.gettempdir())/'egi-esculturas-23'
p.OUT=ROOT/'meshes'
FIRST=3180
p.Z1=1.5-FIRST/p.PX
ids=json.loads((p.WORK/'ids.json').read_text())

def draw(n,side):
    v=p.View(n,side,ids,first=FIRST)
    if n=='nilometro':
        v.base('pedra_clara','dfcfa8','d8c59a',150,.6,grain=.03)
        v.base('greywacke','5b7167','3f5a57',120,.7)
        v.base('ra','55b184','2f8f74',60)
        p.tiles(v,v.m('faianca'))
    else:
        v.base('calcita','f3e6c8','ead3a8',170,.4,grain=.012)
        v.base('ouro','e2a244','ecb655',130,.8,gold=1)
        v.base('lapis','2c3f86','202e68',110,grain=.025)
    pigments(v,n)
    v.finish()
    # Repaint the new silhouette and the region from which the previous relief was removed.
    # Restrict the join to the interior of the arch, behind the sculpture.
    mask=v.m(*(k for k in ids if k.startswith(('leao_','heqet_')) or k=='ra'))
    assert mask.sum()>40000,(n,side,mask.sum(),np.unique(v.id))
    x=np.abs(v.u)
    z=v.z+11.12
    if n=='canopos':
        interior=(x<.58)&(z<1.38)&(z>.01)&(v.d>=.125)
    else:
        interior=(x<.565)&(z<1.13)&(z>0)&(v.d>=.154)
    interior &= ~v.m('pedra_clara','calcita','ouro','greywacke')
    region=mask|interior|(p.ndi.binary_dilation(mask,iterations=6)&(v.d<.79))
    arrays={'albedo':np.dstack([v.out,v.gold]),'normal':np.stack([v.nout[...,0],v.nout[...,2],-v.nout[...,1]],-1),'fx':v.fx}
    def half(a):
        h,w=a.shape[:2]
        return a.reshape(h//2,2,w//2,2,-1).mean((1,3))
    def u8(a):
        return (np.clip(a,0,1)*255+.5).astype('uint8')
    Image.fromarray(u8(v.out)).save(p.WORK/(n+'_'+side+'.png'))
    offset=0 if side=='L' else 257
    for typ,a in arrays.items():
        path=n+'_'+typ+'.png'
        buf=np.array(Image.open(ROOT/'antes'/path if side=='L' else p.OUT/path))
        ar=half(a)
        if typ=='normal':ar=.5+.5*ar/np.maximum(np.linalg.norm(ar,axis=2,keepdims=True),1e-6)
        target=buf[FIRST//2:FIRST//2+ar.shape[0],offset:offset+ar.shape[1]]
        inside=half(region)[:,:,0]>0
        target[inside]=u8(ar)[inside]
        Image.fromarray(buf).save(p.OUT/path)
    print(n,side,mask.sum(),'texels',flush=True)

if __name__=='__main__':
    for n in sys.argv[1:] or ['canopos','nilometro']:
        for side in ('L','R'):draw(n,side)

