import cv2,numpy as np
im=cv2.imread('an.jpg'); H,W=im.shape[:2]
lab=cv2.cvtColor(im.astype(np.float32)/255,cv2.COLOR_BGR2LAB)
g=cv2.GaussianBlur(lab,(0,0),4)
L,A,B=g[...,0],g[...,1],g[...,2]
hue=np.degrees(np.arctan2(B,A)); C=np.hypot(A,B)
def n(x,a,b): return (np.clip((x-a)/(b-a),0,1)*255).astype(np.uint8)
o=np.hstack([n(A,0,40)[300:1500],n(hue,-80,-20)[300:1500],n(L,15,90)[300:1500]])
cv2.imwrite('v1.jpg',cv2.resize(o,None,fx=.55,fy=.55))
for p in [(230,560),(210,650),(60,700),(120,560),(1000,600),(900,560),(950,900),(860,1000),(1050,700),(1000,1050),(760,1200),(150,470),(950,450),(100,1000),(850,1200)]:
    print(p,[round(float(v[p[1],p[0]]),1) for v in (L,A,B,hue)])
