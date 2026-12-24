import cv2,numpy as np
from PIL import Image
from lib import *
OUT='C:/Users/zerke/OneDrive/Área de Trabalho/Z/Egistone/prototypes/titulo_vivo/art/'
def save(a,n,**kw):
    a=np.clip(np.round(a*255),0,255).astype(np.uint8); a=a[...,[2,1,0,3]] if a.shape[2]==4 else a[...,::-1]
    Image.fromarray(a).save(OUT+n,**kw)
# --- Ra: water plate, hull replaced by the water mirrored across the waterline
im=cv2.imread('ra.webp').astype(np.float32)/255; H,W=im.shape[:2]
xs=np.arange(W,dtype=np.float32)
edge=np.interp(xs,[0,148,156,210,250,400,600,750,842],[1426,1424,1421,1421,1417,1405,1390,1377,1368]).astype(np.float32)+7
Y,X=np.mgrid[0:H,0:W].astype(np.float32)
E=np.repeat(edge[None],H,0); up=Y<E
my=np.where(up,2*E-Y,Y); mx=X.copy()
# right of the stern the waterline is the slanted stern: keep that water, mirror it sideways into the hull
stern=np.interp(np.arange(H),[1222,1352,1376],[941,848,842]).astype(np.float32)+7
S=np.repeat(stern[:,None],W,1); r=(Y<1376)&(X>=S); my[r]=Y[r]
band=(Y<1376)&(X<S)&(X>S-70)&(Y>1222)
mir=np.minimum(2*S-X,W-1); w=np.clip((S-X)/70,0,1)
A=cv2.remap(im,mx,my,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REFLECT); B=cv2.remap(im,mir,Y,cv2.INTER_LINEAR)
w3=(ss(0,1,w)*band+(~band))[...,None]; P=np.where(r[...,None],im,B*(1-w3)+A*w3)
y0=1216; save(P[y0:],'ra_water.webp',quality=95,method=5)
cv2.imwrite('cap/p_water.png',P[y0:]*255)
# --- Anubis: palm and reeds on the left, matte from how much darker than the sky plate they are
im=cv2.imread('an.jpg').astype(np.float32)/255; H,W=im.shape[:2]
pm=np.load('an_palm.npy').astype(np.float32); sky=np.load('an_sky.npy'); fg=np.load('an_fg0.npy').astype(np.float32)
print('palm',pm.shape,pm.max(),[int(v) for v in (np.where(pm.max(0)>.5)[0][[0,-1]])],[int(v) for v in np.where(pm.max(1)>.5)[0][[0,-1]]])
cv2.imwrite('cap/p_palm.png',np.hstack([np.repeat(pm[650:1500,:400,None],3,2),np.repeat(sky[650:1500,:400,None],3,2),im[650:1500,:400],np.repeat(fg[650:1500,:400,None],3,2)])*255)
# --- lantern cut-out: GrabCut from the hand-read outline
x0,y0,x1,y1=230,1180,510,1500
c=cv2.imread('an.jpg')[y0:y1,x0:x1]; big=cv2.resize(c,None,fx=2,fy=2,interpolation=cv2.INTER_CUBIC)
Pt=lambda pts:np.int32([[a-2*x0,b+2300-2*y0] for a,b in pts])
lamp=np.zeros(big.shape[:2],np.uint8)
cv2.fillPoly(lamp,[Pt([(662,150),(690,140),(805,95),(815,170),(780,250),(840,300),(872,370),(868,410),(848,412),(848,590),(862,650),(856,690),(590,690),(584,650),(606,590),(606,405),(588,390),(592,350),(640,300),(700,265),(660,200)])],1)
v=big*.6; v[cv2.morphologyEx(lamp,cv2.MORPH_GRADIENT,np.ones((3,3),np.uint8))>0]=(0,255,255); cv2.imwrite('cap/p_lamp.png',v)
