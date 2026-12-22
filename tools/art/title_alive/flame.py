import cv2,numpy as np
from lib import *
im=cv2.imread('an.jpg').astype(np.float32)/255; H,W=im.shape[:2]
x0,y0,x1,y1=230,1180,510,1500
c=im[y0:y1,x0:x1]; h,w=c.shape[:2]; X,Y=np.meshgrid(np.arange(w,dtype=np.float32),np.arange(h,dtype=np.float32))
P=lambda pts:np.int32([[a/2,b/2+1150-0] for a,b in pts])-np.int32([x0,y0])   # points read on the 2x crop that starts at (0,1150)
win=np.zeros((h,w),np.uint8); cv2.fillPoly(win,[P([(668,592),(672,540),(690,485),(720,450),(748,434),(778,455),(800,495),(806,545),(806,592)])],1)
sideL=np.zeros((h,w),np.uint8); cv2.fillPoly(sideL,[P([(620,470),(640,470),(640,590),(620,590)])],1)
lamp=np.zeros((h,w),np.uint8); cv2.fillPoly(lamp,[P([(662,150),(690,140),(805,95),(815,170),(780,250),(840,300),(872,370),(868,410),(848,412),(848,590),(862,650),(856,690),(590,690),(584,650),(606,590),(606,405),(588,390),(592,350),(640,300),(700,265),(660,200)])],1)
b,g,r=cv2.split(c); lab=cv2.cvtColor(c,cv2.COLOR_BGR2LAB); L=lab[...,0]
# blue flame light: how much bluer than its surroundings
bl=cv2.GaussianBlur(b-.5*(r+g),(0,0),1.)
halo=cv2.GaussianBlur(bl,(0,0),13)
lic=ss(.05,.17,bl-halo*.75)*ss(30,48,cv2.GaussianBlur(L,(0,0),1.))
zone=np.zeros((h,w),np.uint8)
for poly in ([(480,470),(570,440),(606,470),(606,612),(560,600),(480,540)],[(850,430),(930,380),(950,470),(890,560),(850,590)],[(800,300),(850,265),(930,290),(920,350),(868,350)]): cv2.fillPoly(zone,[P(poly)],1)
zone=cv2.GaussianBlur(zone.astype(np.float32),(0,0),4)*(1-cv2.GaussianBlur(cv2.dilate(lamp,k(3)).astype(np.float32),(0,0),.8))
out=lic*zone
inn=cv2.GaussianBlur(cv2.erode(win,k(7)).astype(np.float32),(0,0),1.)
# clean plates
m=(out>.04).astype(np.uint8); m=cv2.dilate(m,k(3))
fill=pushpull(c,(1-m).astype(np.float32)*(1-lamp)*(1.)); fill=cv2.GaussianBlur(fill,(0,0),1.5)
hp=c-cv2.GaussianBlur(c,(0,0),1.2)
clean=np.minimum(c,c*(1-out[...,None])+(fill+hp*.6)*out[...,None])
dark=np.array([.42,.16,.13],np.float32); wn=(.75+.5*(1-Y/h))[...,None]*0+1
wm=cv2.erode(c,k(9)); wm=cv2.GaussianBlur(wm,(0,0),4); wm=np.minimum(wm,dark)
clean=clean*(1-inn[...,None])+np.minimum(c,wm)*inn[...,None]
F=np.clip(c-clean,0,1)*np.maximum(out>0,inn>0)[...,None]
allow=np.maximum(np.clip(cv2.GaussianBlur(cv2.dilate((out>.05).astype(np.uint8),k(13)).astype(np.float32),(0,0),3)*(1-cv2.GaussianBlur(cv2.dilate(lamp,k(3)).astype(np.float32),(0,0),.8)),0,1),inn)
np.savez('flame.npz',clean=clean,F=F,allow=allow,box=np.array([x0,y0,x1,y1]),win=inn)
print('recon',np.abs(clean+F-c)[(allow>.99)].max())
cv2.imwrite('v3.jpg',cv2.resize((np.hstack([c,clean,F,np.repeat(allow[...,None],3,2)])*255).astype(np.uint8),None,fx=1.7,fy=1.7,interpolation=cv2.INTER_CUBIC))
