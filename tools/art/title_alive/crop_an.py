import cv2,numpy as np,sys
from lib import *
F=np.load('an_F.npy'); N=np.load('an_N.npy'); W=1125
f=np.roll(F,32,1)[:,:W+64]; n=np.roll(N,64,1)[:,:W+128]
# remains of the roofs at the right edge of the sky plate (art x 1040-1170, y 1375-1425) -> refilled from the sky around
w=np.ones(f.shape[:2],np.float32); w[1068:1132,1040+32:]=0; w[1090:1180,1060+32:]=0
fl=pushpull(f,w); m=cv2.GaussianBlur(1-w,(0,0),5)[...,None]; m=np.maximum(m,(1-w)[...,None]); rng=np.random.default_rng(3)
f=np.clip(f*(1-m)+(fl+wcgrain(rng,*w.shape,.011))*m,0,1)
sv=lambda p,i:cv2.imencode('.webp',i,[cv2.IMWRITE_WEBP_QUALITY,101])[1].tofile(p)
A=n[...,3:]; c=np.where(A>1e-3,n[...,:3]/np.maximum(A,1e-3),0); 
# colour bleeds under the transparent texels, so filtering never picks black
cc=pushpull(c.astype(np.float32),(A[...,0]>.02).astype(np.float32))
o=np.dstack([np.where(A>.02,c,cc),A]); print(f.shape,o.shape)
o=o[44:955]; sv(sys.argv[1]+'/anubis_far.webp',(f*255+.5).astype(np.uint8)); sv(sys.argv[1]+'/anubis_near.webp',(np.clip(o,0,1)*255+.5).astype(np.uint8))
