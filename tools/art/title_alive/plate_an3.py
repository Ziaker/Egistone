import cv2,numpy as np,sys
from lib import *
rng=np.random.default_rng(5)
orig=cv2.imread('an.jpg').astype(np.float32)/255; im=np.load('an_deglow.npy'); H,W=im.shape[:2]
know=np.load('an_know.npy'); a0=np.load('an_a0.npy'); sky=np.load('an_sky.npy'); Y0,Y1=300,1480
X,Y=np.meshgrid(np.arange(W,dtype=np.float32),np.arange(H,dtype=np.float32))
Lg=cv2.cvtColor(im,cv2.COLOR_BGR2LAB)[...,0]
wf=know*((cv2.dilate(a0,k(11))<.02)|((a0<.02)&(Lg>84)))
wr=wf.sum(1); rows=(im*wf[...,None]).sum(1)/np.maximum(wr,1)[:,None]
good=wr>40; idx=np.arange(H); rows=np.stack([np.interp(idx,idx[good],rows[good,c]) for c in range(3)],1).astype(np.float32)
rows=cv2.GaussianBlur(rows,(1,0),sigmaX=.1,sigmaY=22)
f0=pushpull(im,wf); rowim=np.repeat(rows[:,None,:],W,1)
dist=cv2.distanceTransform((wf<.5).astype(np.uint8),cv2.DIST_L2,5); m=ss(40,200,dist)[...,None]*.6
fill=cv2.GaussianBlur(f0*(1-m)+rowim*m,(0,0),5)+wcgrain(rng,H,W,.011)*(.25+.75*ss(420,560,Y)[...,None])
sw=cv2.GaussianBlur(cv2.erode(wf,k(7)),(0,0),2.0); sw=np.minimum(sw,wf)[...,None]
far=np.clip(im*sw+fill*(1-sw),0,1)
gate=cv2.dilate((a0>.02).astype(np.uint8),k(15))*know
near,a=near_from(im,far,a0,gate); near=near*(gate>0)[...,None]; a=a*(gate>0)
NE=extend_near(near,a,know,rng)
NE[know>.5]=np.dstack([near,a])[know>.5]
LB=NE[:,0:430].copy(); LB*=(1-ss(300,420,np.arange(430,dtype=np.float32)))[None,:,None]
RB=NE[:,740:W].copy(); RB*=ss(0,45,np.arange(W-740,dtype=np.float32))[None,:,None]
def warpv(s,sc,dy): # scale about top, shift
    M=np.float32([[sc,0,0],[0,sc,dy]]); return np.clip(cv2.warpAffine(s,M,(int(s.shape[1]*sc),H),flags=cv2.INTER_CUBIC),0,1)
l1=warpv(LB,1.12,-10); l2=warpv(LB,1.02,300)
wj=max(l1.shape[1],l2.shape[1]); pad=lambda q:np.pad(q,((0,0),(0,wj-q.shape[1]),(0,0)))
LL=over(pad(l1),pad(l2))
bank=join(RB,LL,110)              # a whole cloud: ragged on both sides
fullframe=NE.copy(); ext=join(np.concatenate([NE,mirror(NE,120,.8)],1),LL,120,26,.012)   # frame + continuation on the right
Wn=2400; N=np.zeros((H,Wn,4),np.float32); N[:,:ext.shape[1]]=ext
# before the wrap: right bank leading into the frame's left edge
rbw=warpv(RB,.92,60); lead=join(rbw,NE[:,1:101][:,::-1],100)
lw=lead.shape[1]; tmp=np.zeros_like(N); tmp[:,-lw:]=lead; N=over(N,tmp)
# overlap part inside the frame must stay original, so the seam is pushed left of x=0
s=.72; b1=over(N,place(N,bank,330,250,s))
hid=ss(3,24,cv2.distanceTransform((sky<.02).astype(np.uint8),cv2.DIST_L2,5))[...,None]
N[:,:W]=N[:,:W]*(1-hid)+b1[:,:W]*hid     # hidden behind the moon and Anubis
N=over(N,place(N,bank,1530,130,.8)*(np.arange(Wn)>1500)[None,:,None])
N[:,:W][know>.5]=NE[know>.5]
F=xfade(np.concatenate([far,mirror(far,260,-.25)],1),far[:,560:],250)
F=xfade(np.concatenate([F,mirror(F,260)],1),far[:,1:401][:,::-1],260)
N=N[Y0:Y1].astype(np.float32); F=np.clip(F[Y0:Y1],0,1).astype(np.float32)
np.save('an_N.npy',N); np.save('an_F.npy',F); print(N.shape,F.shape)
def show(o1,o2):
    n=np.roll(N,-o2,1)[:,:W]; f=np.roll(F,-o1,1)[:,:W]; mv=f*(1-n[...,3:])+n[...,:3]
    f=F[:,:W];n=N[:,:W]; st=f*(1-n[...,3:])+n[...,:3]
    return np.clip(orig[Y0:Y1]+sky[Y0:Y1,:,None]*(mv-st),0,1)
f=F[:,:W];n=N[:,:W]; st=f*(1-n[...,3:])+n[...,:3]
print('still vs base in sky',np.abs((st-im[Y0:Y1])*(know[Y0:Y1,:,None])).max())
q=show(60,135); cv2.imwrite("v5.jpg",(np.hstack([q[60:900,0:300],q[60:900,825:1125]])*255).astype(np.uint8))
cv2.imwrite('v1.jpg',cv2.resize((np.hstack([F,N[...,:3]])*255).astype(np.uint8),None,fx=.42,fy=.42))
cv2.imwrite('v2.jpg',cv2.resize((np.hstack([show(30,75),show(70,170),show(200,480)])*255).astype(np.uint8),None,fx=.58,fy=.58))
