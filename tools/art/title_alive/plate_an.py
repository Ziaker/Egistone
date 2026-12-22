import cv2,numpy as np
from lib import *
im=cv2.imread('an.jpg').astype(np.float32)/255; H,W=im.shape[:2]
X,Y=np.meshgrid(np.arange(W,dtype=np.float32),np.arange(H,dtype=np.float32))
fg=np.load('an_fg0.npy').astype(np.float32)
MC=(574.,641.); MR=319.
R=np.hypot(X-MC[0],Y-MC[1])
th=np.arctan2(Y-MC[1],X-MC[0])
ang=np.radians(np.r_[np.arange(-28,18,.5),np.arange(158,205,.5)]); rr=np.arange(0,40)+MR
pol=np.stack([cv2.remap(cv2.GaussianBlur(im,(0,0),.8),(MC[0]+r*np.cos(ang)).astype(np.float32)[None],(MC[1]+r*np.sin(ang)).astype(np.float32)[None],cv2.INTER_LINEAR)[0] for r in rr])
ref=pol[30:36].mean(0); ga=1-np.median((1-pol)/(1-ref)[None],1); ga=np.maximum(ga,0); ga*=(1-ss(20,34,np.arange(40)))[:,None]
ga=cv2.GaussianBlur(ga.astype(np.float32),(1,0),sigmaX=.1,sigmaY=1.2); print('glow',np.round(ga[::4,1],3))
gl=np.stack([np.interp(R,rr,ga[:,c],left=ga[0,c],right=0) for c in range(3)],-1); np.save('an_deglow.npy',np.clip(1-(1-im)/(1-gl),0,1).astype(np.float32))
im=np.load('an_deglow.npy')
lab=cv2.cvtColor(im,cv2.COLOR_BGR2LAB); L,A,B=[lab[...,i] for i in range(3)]
# static foreground bits: palm by darkness, grass, skyline
Lb=cv2.GaussianBlur(L,(0,0),12)
palm=((L<23)|(L<Lb-6))&(X<215-(np.abs(Y-850)*.1))&(Y>715)&(Y<1190)
palm=cv2.morphologyEx(palm.astype(np.uint8),cv2.MORPH_CLOSE,k(9)); 
n,lb,st,_=cv2.connectedComponentsWithStats(palm)
for i in range(1,n):
    if st[i][4]<900: palm[lb==i]=0
np.save('an_palm.npy',palm)
land=np.zeros((H,W),np.uint8)
cv2.fillPoly(land,[np.int32([[790,1452],[930,1283],[938,1283],[1070,1440],[1125,1400],[1125,2000],[0,2000],[0,1180],[110,1180],[300,1500],[590,1530],[640,1505],[713,1417],[720,1417],[760,1462]])],1)
sky=(1-fg)*(1-palm)*(1-land)*(R>MR+1)
sky=cv2.GaussianBlur(sky.astype(np.float32),(0,0),.8)
sky*=1-ss(1390,1470,Y)*(1-ss(500,620,X)*0)   # soft end over the skyline haze
sky*=1-(1-ss(150,240,X))*ss(960,1040,Y)     # grass corner on the left stays still
np.save('an_sky.npy',sky)
# known clean sky pixels for the plates (moon glow band, character and palm excluded)
know=((cv2.dilate(fg.astype(np.uint8),k(15))==0)&(cv2.dilate(palm,k(5))==0)&(cv2.dilate(land,k(7))==0)&(R>MR+9)&~((X<130)&(Y>990))).astype(np.float32)
g=cv2.GaussianBlur(lab,(0,0),2.5); hue=np.degrees(np.arctan2(g[...,2],g[...,1]))
c=np.maximum(ss(14.2,17.5,g[...,1]),ss(-57,-50,hue))*ss(88,74,g[...,0]) if 0 else np.maximum(ss(14.2,17.5,g[...,1]),ss(-57,-50,hue))*(1-ss(74,88,g[...,0]))
c=c*know
big=cv2.morphologyEx((c>.4).astype(np.uint8),cv2.MORPH_OPEN,k(7)); n,lb,st,_=cv2.connectedComponentsWithStats(big)
kp=np.zeros((H,W),np.uint8)
for i in range(1,n):
    if st[i][4]>1500: kp[lb==i]=1
kp=cv2.morphologyEx(kp,cv2.MORPH_CLOSE,k(41))
a=cv2.GaussianBlur(kp.astype(np.float32),(0,0),2.2); a=np.maximum(a,c*cv2.dilate(kp,k(25)))
a*=(1-ss(1090,1180,Y))
a*=know
np.save('an_a0.npy',a); np.save('an_know.npy',know)
v=(im*(.25+.75*a[...,None])*255).astype(np.uint8); s=(im*sky[...,None]*255).astype(np.uint8)
cv2.imwrite('v1.jpg',cv2.resize(np.hstack([v,s])[300:1500],None,fx=.75,fy=.75))
