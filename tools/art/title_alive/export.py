import cv2,numpy as np,sys,json
from PIL import Image
from lib import *
out=sys.argv[1]
def save(a,n):
    a=np.clip(np.round(a*255),0,255).astype(np.uint8); a=a[...,[2,1,0,3]] if a.shape[2]==4 else a[...,::-1]
    Image.fromarray(a).save(f'{out}/{n}',lossless=True,quality=100,method=5,exact=True) if n.endswith('webp') else Image.fromarray(a).save(f'{out}/{n}',optimize=True)
def straight(N):
    a=N[...,3:]; c=np.where(a>1/512,N[...,:3]/np.maximum(a,1/512),0); return np.dstack([np.clip(c,0,1),a[...,0]])
def rowsused(N): 
    r=np.where(N[...,3].max(1)>1/255)[0]; return max(0,r[0]-4),min(N.shape[0],r[-1]+5)
info={}
for g,src,y0 in (('ra','ra',440),('anubis','an',300)):
    N=np.load(src+'_N.npy'); F=np.load(src+'_F.npy'); a,b=rowsused(N); 
    save(F,f'{g}_far.webp'); save(straight(N[a:b]),f'{g}_near.webp')
    info[g]=dict(far_y=y0,near_y=int(y0+a),near=[N.shape[1],int(b-a)],far=[F.shape[1],F.shape[0]])
    if g=='ra':
        sky=np.load('ra_skyall.npy'); h,w=sky.shape; im=cv2.imread('ra.webp').astype(np.float32)/255
        Y,X=np.mgrid[:h,:w]; land=np.zeros((h,w),np.uint8); cv2.fillPoly(land,[np.int32([[655,1100],[690,1052],[745,1003],[778,1022],[876,918],[941,985],[941,1190],[700,1190],[690,1130]])],1)
        wat=np.load('ra_water.npy'); sun=np.hypot(X-467,Y-357)<82
        horiz=((X<330)&(Y>1036)&(Y<1230)&(np.load('ra_water.npy')>.02))
        occ=1-np.clip(sky,0,1); occ[(land>0)|sun]=0; occ[(wat>.01)]=0; occ=np.where(horiz,0,occ); gl=np.load('ra_glint.npy')
    else:
        sky=np.load('an_sky.npy'); fg=np.load('an_fg0.npy').astype(np.float32); occ=cv2.GaussianBlur(fg,(0,0),.7); wat=np.load('an_water.npy'); gl=np.load('an_glint.npy')
    B=np.where(wat>.004,gl,occ)
    save(np.dstack([B,wat,sky]).astype(np.float32),f'{g}_mask.png')
z=np.load('flame.npz'); pad=z['F']; save(z['clean'].astype(np.float32),'anubis_flame_clean.png')
save(np.dstack([z['F'],np.zeros(z['F'].shape[:2])])[...,:3].astype(np.float32),'anubis_flame.png')
A=z['allow']; save(np.dstack([z['win'],z['win'],A]).astype(np.float32),'anubis_flame_mask.png'); info['flame_box']=[int(v) for v in z['box']]
# tileable smooth noise: band limited, so nothing blocky on the Mobile renderer
rng=np.random.default_rng(1); n=256; fy=np.fft.fftfreq(n)[:,None]*n; fx=np.fft.fftfreq(n)[None]*n; f=np.hypot(fx,fy)
ch=[]
for lo in (3,3,9):
    s=np.fft.fft2(rng.standard_normal((n,n)))*np.exp(-((f-lo)/(lo*.75))**2)*(f>0); v=np.fft.ifft2(s).real; v=v/v.std()*.19+.5; ch.append(v)
save(np.dstack(ch).astype(np.float32),'noise.png'); print(json.dumps(info))
