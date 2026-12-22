import cv2,numpy as np
from lib import *
rng=np.random.default_rng(8)
im=cv2.imread('ra.webp').astype(np.float32)/255; H,W=im.shape[:2]
X,Y=np.meshgrid(np.arange(W,dtype=np.float32),np.arange(H,dtype=np.float32))
kp=np.load('ra_sky.npy').astype(np.uint8)
lab=cv2.cvtColor(im,cv2.COLOR_BGR2LAB)
L=lab[...,0]*2.55; ink=cv2.morphologyEx(L,cv2.MORPH_CLOSE,np.ones((9,9)))-L
cand=cv2.dilate(kp,np.ones((5,5),np.uint8))
sky=np.where(kp>0,1.,np.where(cand>0,1-np.clip((ink-5)/45,0,1),0)).astype(np.float32); sky=cv2.GaussianBlur(sky,(0,0),.5)
np.save('ra_skyall.npy',sky); Y0,Y1=440,1100
sky=sky*ss(445,475,Y); np.save('ra_skym.npy',sky)
know=(cv2.erode(kp,k(9))>0).astype(np.float32)
bank=np.zeros((H,W),np.uint8); cv2.fillPoly(bank,[np.int32([[640,690],[655,600],[690,590],[770,575],[830,500],[941,470],[941,760],[860,752],[800,742],[700,745]])],1)
bank=cv2.GaussianBlur(bank.astype(np.float32),(0,0),6)
wclear=know*(X>600)*((Y<470)|((Y>900)&(Y<960)))
rows=(im*wclear[...,None]).sum(1)/np.maximum(wclear.sum(1),1)[:,None]; g=wclear.sum(1)>30; i=np.arange(H)
rows=np.stack([np.interp(i,i[g],rows[g,c]) for c in range(3)],1).astype(np.float32); rows=cv2.GaussianBlur(rows,(1,0),sigmaX=.1,sigmaY=30)
cream=np.repeat(rows[:,None],W,1)
cl=cv2.cvtColor(cream,cv2.COLOR_BGR2LAB); dE=np.sqrt(((cv2.GaussianBlur(lab,(0,0),1.)-cl)**2).sum(-1))
c=ss(4.5,11,dE)*bank*know
solid=cv2.morphologyEx((c>.45).astype(np.uint8),cv2.MORPH_CLOSE,k(15)); n,lb,st,_=cv2.connectedComponentsWithStats(solid)
for q in range(1,n):
    if st[q][4]<250: solid[lb==q]=0
a0=np.maximum(cv2.GaussianBlur(solid.astype(np.float32),(0,0),1.4)*bank,c*cv2.dilate(solid,k(9)))*know
wf=know*(cv2.dilate(a0,k(9))<.02)
f0=pushpull(im,wf); inb=cv2.GaussianBlur(cv2.dilate((a0>.02).astype(np.uint8),k(15)).astype(np.float32),(0,0),8)[...,None]
fill=f0*(1-inb*.8)+cream*inb*.8
fill=cv2.GaussianBlur(fill,(0,0),6)+wcgrain(rng,H,W,.006)
sw=np.minimum(cv2.GaussianBlur(cv2.erode(wf,k(5)),(0,0),1.6),wf)[...,None]
far=np.clip(im*sw+fill*(1-sw),0,1)
gate=cv2.dilate((a0>.02).astype(np.uint8),k(13))*know
near,a=near_from(im,far,a0,gate); near*=(gate>0)[...,None]; a=a*(gate>0)
NE=extend_near(near,a,know,rng,reach=70); NE[know>.5]=np.dstack([near,a])[know>.5]
def farcloud(x0,x1,y0,y1,dx,dy,flip,amt=1.):
    h,w=y1-y0,x1-x0
    p=(im-cream)[y0:y1,x0:x1]*know[y0:y1,x0:x1,None]
    m=cv2.GaussianBlur(cv2.copyMakeBorder(np.ones((h-80,w-80),np.float32),40,40,40,40,cv2.BORDER_CONSTANT,value=0),(0,0),16)*cv2.GaussianBlur(cv2.erode(know[y0:y1,x0:x1],k(9)),(0,0),3)
    p=p*m[...,None]
    if flip: p=p[:,::-1]
    o=np.zeros_like(im); o[dy:dy+h,dx:dx+w]=p*amt; return o
hid=ss(3,22,cv2.distanceTransform((sky<.02).astype(np.uint8),cv2.DIST_L2,5))[...,None]
add=farcloud(745,941,735,900,190,560,False)+farcloud(745,941,735,900,420,600,True)+farcloud(745,941,735,900,600,700,False,.8)
far=np.clip(far+add*hid,0,1).astype(np.float32)
Wn=2100; N=np.zeros((H,Wn,4),np.float32); RB=NE[:,600:].copy()
def tr(s,sc,yc,dy,flip=False):
    if flip: s=s[:,::-1]
    M=np.float32([[sc,0,0],[0,sc,yc*(1-sc)+dy]]); return np.clip(cv2.warpAffine(s,M,(int(s.shape[1]*sc),H),flags=cv2.INTER_CUBIC if sc>1 else cv2.INTER_AREA),0,1)
def vs(q,dy): return cv2.warpAffine(q,np.float32([[1,0,0],[0,1,dy]]),(q.shape[1],H),borderMode=cv2.BORDER_REPLICATE)
def rag(q,x0,x1):
    n=noise(rng,H,q.shape[1],16)*.6+noise(rng,H,q.shape[1],6)*.4; x=np.arange(q.shape[1],dtype=np.float32)[None]
    return q*(1-ss(.35,.75,(x-x0)/(x1-x0)+.16*n))[...,None]
c1=vs(NE[:,770:941],-62); c2=vs(NE[:,690:941],-88)
tail=join(np.concatenate([c1,mirror(c1,50,-.3)],1),c2,50); tail=rag(tail,140,330)
mm=rag(mirror(NE,330,-.60),60,330); ext=np.concatenate([NE,mm],1)
whole=ext[:,600:].copy()
N[:,:ext.shape[1]]=ext
b=over(NE,place(N,tr(whole,.8,620,30),250,0)[:,:W]); N[:,:W]=N[:,:W]*(1-hid)+b*hid
N=over(N,place(N,tr(whole,.72,620,-40),1420,0)); N[:,:W][know>.5]=NE[know>.5]
f1=vs(far[:,700:941],-55); F=np.concatenate([far,mirror(far,200,-.60)],1)
f2=far[:,430:760]; F=xfade(np.concatenate([F,mirror(F,170,.3)],1),f2,160)
F=xfade(np.concatenate([F,mirror(F,260,.4)],1),far[:,1:401][:,::-1],260)
N=N[Y0:Y1].astype(np.float32); F=np.clip(F[Y0:Y1],0,1).astype(np.float32)
np.save('ra_N.npy',N); np.save('ra_F.npy',F); print(N.shape,F.shape)
def show(o1,o2):
    n=np.roll(N,-o2,1)[:,:W]; f=np.roll(F,-o1,1)[:,:W]; mv=f*(1-n[...,3:])+n[...,:3]
    f=F[:,:W];n=N[:,:W]; st=f*(1-n[...,3:])+n[...,:3]
    return np.clip(im[Y0:Y1]+sky[Y0:Y1,:,None]*(mv-st),0,1)
f=F[:,:W];n=N[:,:W]; st=f*(1-n[...,3:])+n[...,:3]
e=np.abs((st-im[Y0:Y1])*(know[Y0:Y1,:,None])); print('still vs base max/mean',e.max(),e.mean())
q=show(70,170); cv2.imwrite('v5.jpg',cv2.resize((np.hstack([q[60:420,60:460],q[0:360,480:880]])*255).astype(np.uint8),None,fx=2.2,fy=2.2,interpolation=cv2.INTER_CUBIC))
cv2.imwrite('v3.jpg',cv2.resize((np.vstack([np.hstack([F,F])[:,:2100],N[...,:3]+.5*(1-N[...,3:])])*255).astype(np.uint8),None,fx=.6,fy=.6))
cv2.imwrite('v4.jpg',cv2.resize((np.hstack([show(30,75),show(70,170),show(110,260)])*255).astype(np.uint8),None,fx=.69,fy=.69))
