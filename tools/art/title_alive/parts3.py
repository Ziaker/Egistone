import cv2,numpy as np
from PIL import Image
from lib import *
OUT='C:/Users/zerke/OneDrive/Área de Trabalho/Z/Egistone/prototypes/titulo_vivo/art/'
im=cv2.imread('an.jpg'); H,W=im.shape[:2]
# lantern matte (box 230..510, 1180..1520), outline read on the 2x crop
x0,y0,x1,y1=230,1180,510,1520; S=4
c=im[y0:y1,x0:x1]; big=cv2.resize(c,None,fx=S,fy=S,interpolation=cv2.INTER_CUBIC)
body=[(245,185),(248,165),(262,156),(275,154),(290,158),(299,168),(301,185),(297,198),(308,207),(311,222),(335,232),(360,250),(376,272),(383,284),(399,290),(406,302),(404,325),(397,343),(384,350),(382,530),(376,545),(375,568),(386,574),(395,585),(394,608),(389,621),(372,634),(330,642),(265,645),(200,642),(155,633),(130,622),(125,608),(127,585),(138,574),(143,570),(143,545),(148,530),(147,351),(136,342),(131,322),(133,302),(145,291),(160,282),(170,265),(195,243),(225,228),(238,222),(240,208),(250,198)]
f=lambda q:np.int32([[a*S/2,b*S/2] for a,b in q])
m=np.zeros(big.shape[:2],np.uint8); cv2.fillPoly(m,[f(body)],1)
ringL=[(203,88),(202,110),(206,135),(217,158),(232,175),(247,186),(252,172),(238,160),(226,145),(219,128),(218,108),(219,96)]
ringR=[(323,38),(340,34),(352,60),(356,90),(353,120),(343,148),(327,170),(302,184),(298,168),(314,156),(328,138),(336,115),(338,88),(332,60)]
r=np.zeros_like(m); cv2.fillPoly(r,[f(ringL)],1); cv2.fillPoly(r,[f(ringR)],1); m|=r
a=cv2.resize(cv2.GaussianBlur(m.astype(np.float32),(0,0),2.2),(x1-x0,y1-y0),interpolation=cv2.INTER_AREA)
red=np.array([38,60,180.]); sh=lambda q:cv2.resize((c*q[...,None]+red*(1-q[...,None])).astype(np.uint8),None,fx=2.6,fy=2.6,interpolation=cv2.INTER_CUBIC)
cv2.imwrite('cap/p_cut.png',sh(a)); np.save('lamp_a.npy',a)
Image.fromarray((a*255).round().astype(np.uint8)).save(OUT+'anubis_lamp_cut.png',optimize=True)
# wind weight of the palm and the reeds (left 240 px, y 660..1340), 0 on the cape and on the open sky
fg=np.load('an_fg0.npy').astype(np.uint8); pm=(np.load('an_palm.npy')>.5).astype(np.uint8)
Y,X=np.mgrid[0:H,0:W]
reeds=((X<215)&(Y>1180)&(Y<1300)).astype(np.uint8); z=((cv2.dilate(pm*((X<215)&(Y>715)).astype(np.uint8),k(31))|reeds)&(1-fg)).astype(np.uint8)
w=cv2.GaussianBlur(z.astype(np.float32),(0,0),7)
d=cv2.distanceTransform(np.pad(1-fg,1,mode='edge').astype(np.uint8),cv2.DIST_L2,5)[1:-1,1:-1]
w*=ss(1,15,d)*(1-ss(1262,1312,Y))*(1-ss(195,235,X)); w=w[660:1340,:240]
Image.fromarray((w*255).round().astype(np.uint8)).save(OUT+'anubis_sway.png',optimize=True)
cv2.imwrite('cap/p_sway.png',np.hstack([im[660:1340,:240],np.repeat((w*255).astype(np.uint8)[...,None],3,2)]))
