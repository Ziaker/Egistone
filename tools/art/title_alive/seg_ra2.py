import cv2,numpy as np
im=cv2.imread('ra.webp'); H,W=im.shape[:2]
lab=cv2.cvtColor(im,cv2.COLOR_BGR2LAB).astype(np.float32); L,A,B=lab[...,0],lab[...,1]-128,lab[...,2]-128
X,Y=np.meshgrid(np.arange(W),np.arange(H))
clos=cv2.morphologyEx(L,cv2.MORPH_CLOSE,np.ones((9,9)))
ink=clos-L
cloudR=((X>620)&(Y>545)&(Y<1000))|((X>830)&(Y>450)&(Y<1000))
free=((ink<16)&(L>150))
red=(A>38)
free|= cloudR&(L>165)&(ink<45)&~red
# land / pyramids limit on the right, mountains on the left are static
free&=~red
poly=np.zeros((H,W),np.uint8)
cv2.fillPoly(poly,[np.array([[655,1100],[690,1052],[745,1003],[778,1022],[876,918],[941,985],[941,1100]])],1)
free&=poly==0
free&=~((X<460)&(Y>1036))
f=cv2.erode(free.astype(np.uint8),np.ones((3,3)))
n,lb=cv2.connectedComponents(f,connectivity=4)
seeds=[(20,20),(900,480),(850,880),(700,980),(150,470),(230,560),(60,640),(12,560),(100,900),(30,760),(250,700),(150,730),(40,930),(70,960),(20,1025),(110,1010),(130,1040),(720,560),(640,640),(920,900),(240,1050),(190,620),(290,480)]
keep=np.zeros((H,W),bool)
for s in seeds:
    l=lb[s[1],s[0]]
    print(s,l,(lb==l).sum())
    if l: keep|=lb==l
keep=cv2.dilate(keep.astype(np.uint8),np.ones((3,3)))&free.astype(np.uint8)
# fill tiny holes enclosed by sky inside clouds
inv=(1-keep).astype(np.uint8); n,lb2,st,ce=cv2.connectedComponentsWithStats(inv,connectivity=8)
for i in range(1,n):
    x,y,w,h,a=st[i]
    if a<500 and x>600 and y>440 and y<1000 or a<14: keep[lb2==i]=1
np.save('ra_sky.npy',keep)
v=im.copy(); v[keep==1]=(v[keep==1]*.3+np.array([255,80,0])*.7)
cv2.imwrite('v1.jpg',cv2.resize(v[360:1110,0:480],None,fx=1.9,fy=1.9)); cv2.imwrite('v2.jpg',cv2.resize(v[360:1110,470:],None,fx=1.9,fy=1.9))
