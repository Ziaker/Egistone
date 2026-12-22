import cv2,numpy as np
from lib import *
def taper(b,d0,d1):
    b=np.pad(b,1,mode='edge'); return ss(d0,d1,cv2.distanceTransform(b.astype(np.uint8),cv2.DIST_L2,5)[1:-1,1:-1])
# ---- Ra
im=cv2.imread('ra.webp'); H,W=im.shape[:2]; X,Y=np.meshgrid(np.arange(W),np.arange(H))
lab=cv2.cvtColor(im.astype(np.float32)/255,cv2.COLOR_BGR2LAB); L,A,B=[lab[...,i] for i in range(3)]
w=np.zeros((H,W),np.uint8)
cv2.fillPoly(w,[np.int32([[0,1426],[148,1424],[156,1421],[210,1421],[250,1417],[400,1405],[600,1390],[750,1377],[842,1368],[848,1352],[941,1222],[941,1672],[0,1672]])],1)
mid=np.zeros((H,W),np.uint8); cv2.fillPoly(mid,[np.int32([[690,1132],[800,1137],[941,1139],[941,1152],[700,1186],[690,1180]])],1)
cv2.fillPoly(mid,[np.int32([[796,1040],[870,1040],[872,1152],[796,1152]])],0)
left=np.zeros((H,W),np.uint8); cv2.fillPoly(left,[np.int32([[0,1108],[310,1108],[300,1200],[0,1222]])],1)
lb=cv2.GaussianBlur(lab,(0,0),1.2)
blue=(lb[...,1]<14)&(lb[...,2]<12)&(lb[...,0]>32)&(lb[...,0]<72)
left=left&cv2.morphologyEx(blue.astype(np.uint8),cv2.MORPH_OPEN,k(5))&(1-cv2.dilate(((lb[...,1]>18)).astype(np.uint8),k(7)))
tw=np.maximum(np.maximum(taper(w,1,16),.45*taper(mid,1,8)),.35*taper(left,1,7))
np.save('ra_water.npy',tw)
Bb=cv2.GaussianBlur(B,(0,0),1.)
gl=ss(6,20,Bb)*ss(44,58,cv2.GaussianBlur(L,(0,0),1.))*(w|mid)*np.minimum(1,tw*3)
np.save('ra_glint.npy',gl)
v=im*.35; v[...,1]+=tw*110; v[...,2]+=gl*255
fgk=np.load('ra_sky.npy')
cv2.imwrite('v1.jpg',np.clip(v[1000:],0,255))
# ---- Anubis
im=cv2.imread('an.jpg'); H,W=im.shape[:2]; X,Y=np.meshgrid(np.arange(W),np.arange(H))
fg=np.load('an_fg0.npy'); lab=cv2.cvtColor(im.astype(np.float32)/255,cv2.COLOR_BGR2LAB); L=lab[...,0]
c=lambda pts:np.int32([[420+x/2,1540+y/2] for x,y in pts])
w=np.zeros((H,W),np.uint8); cv2.fillPoly(w,[c([(140,140),(340,128),(560,132),(780,150),(1410,158),(1410,740),(1250,725),(1100,682),(965,650),(925,640),(922,500),(880,488),(700,470),(590,458),(430,430),(380,400),(240,320),(150,140)])],1)
boat=[(768,130),(832,122),(842,160),(826,225),(860,262),(928,258),(940,155),(1150,138),(1202,160),(1216,268),(1258,258),(1302,170),(1262,100),(1300,74),(1342,88),(1354,200),(1332,305),(1362,378),(1322,388),(1284,345),(1200,392),(1000,392),(860,360),(808,310),(808,350),(758,355),(770,300),(770,200)]
cv2.fillPoly(w,[c(boat)],0)
for l in ([(900,740),(918,650),(950,560),(1050,458),(1066,480),(1020,560),(1066,570),(1055,650),(1000,700)],[(1060,740),(1105,670),(1180,618),(1262,600),(1215,662),(1280,680),(1225,745)]): cv2.fillPoly(w,[c(l)],0)
w&=1-cv2.dilate(fg,k(5))
tw=taper(w,1,11)*(.35+.65*ss(1600,1780,Y)); np.save('an_water.npy',tw)
lb=cv2.GaussianBlur(lab,(0,0),.9); loc=cv2.GaussianBlur(L,(0,0),14)
gl=np.maximum(ss(48,72,lb[...,0]),ss(5,16,lb[...,0]-loc)*ss(34,46,lb[...,0]))*np.minimum(1,taper(w,1,6)*1.5); np.save('an_glint.npy',gl)
v=im*.35; v[...,1]+=tw*110; v[...,2]+=gl*255
cv2.imwrite('v2.jpg',np.clip(v[1500:,380:],0,255))
