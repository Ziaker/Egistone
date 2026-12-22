import cv2,numpy as np
def ss(a,b,x):
    t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def pushpull(img,w):
    """fill img (HxWx3 float) where w=0 from neighbours, multiscale"""
    if min(img.shape[:2])<=2:
        s=w.sum(); m=(img*w[...,None]).sum((0,1))/max(s,1e-6); return np.where(w[...,None]>0,img,m)
    h,wd=img.shape[:2]
    pw=cv2.resize(w,((wd+1)//2,(h+1)//2),interpolation=cv2.INTER_AREA)
    pi=cv2.resize(img*w[...,None],((wd+1)//2,(h+1)//2),interpolation=cv2.INTER_AREA)/np.maximum(pw,1e-6)[...,None]
    lo=pushpull(pi*(pw>1e-6)[...,None],np.minimum(pw*2.,1)*(pw>1e-6))
    up=cv2.resize(lo,(wd,h),interpolation=cv2.INTER_CUBIC)
    return img*w[...,None]+up*(1-w[...,None])
def k(n): return cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(n,n))
def near_from(base,far,a_est):
    up=np.where(base>far,(base-far)/np.maximum(1-far,1e-3),(far-base)/np.maximum(far,1e-3)).max(-1)
    a=np.clip(np.maximum(a_est,up),0,1)
    pm=base-far*(1-a[...,None]); return np.clip(pm,0,1),a
def noise(rng,h,w,s):
    n=cv2.GaussianBlur(rng.random((h,w)).astype(np.float32),(0,0),s); n-=n.mean(); return n/n.std()
def wcgrain(rng,h,w,amp=.010):
    """watercolour mottling, neutral with a slight hue drift"""
    g=.55*noise(rng,h,w,1.1)+.6*noise(rng,h,w,5)+.8*noise(rng,h,w,16)
    c=np.stack([noise(rng,h,w,14) for _ in range(3)],-1)
    return amp*(g[...,None]+.35*c)
def join(A,B,ov,feather=7,bias=.02):
    """A | B with a minimum-difference seam in an overlap of ov columns"""
    a=A[:,-ov:]; b=B[:,:ov]; e=((a-b)**2).sum(-1); e=cv2.GaussianBlur(e,(0,0),1.5)+(np.arange(ov,dtype=np.float32)/ov*bias)[None]
    h=e.shape[0]; c=e.copy()
    for y in range(1,h):
        p=np.pad(c[y-1],2,constant_values=1e9); c[y]+=np.min([p[i:i+ov] for i in range(5)],0)
    s=np.zeros(h,int); s[-1]=np.argmin(c[-1])
    for y in range(h-2,-1,-1):
        l=max(0,s[y+1]-2); s[y]=l+np.argmin(c[y,l:s[y+1]+3])
    m=(np.arange(ov)[None]>s[:,None]).astype(np.float32); m=cv2.GaussianBlur(m,(0,0),feather/2.)[...,None]
    return np.concatenate([A[:,:-ov],a*(1-m)+b*m,B[:,ov:]],1)
def extend_near(near,a,know,rng,reach=80.,holefill=26):
    """continue the cloud layer into the hidden area: soft ragged watercolour edge"""
    h,w=a.shape
    kn=(know>.5).astype(np.uint8)
    small=cv2.morphologyEx(kn,cv2.MORPH_CLOSE,k(holefill*2+1))&(1-kn)
    v=np.dstack([near,a]).astype(np.float32)
    fl=pushpull(np.dstack([v]),kn.astype(np.float32)) if v.shape[2]==4 else None
    d=cv2.distanceTransform(1-kn,cv2.DIST_L2,5)
    n=.7*noise(rng,h,w,20)+.45*noise(rng,h,w,6)
    f=1-ss(.0,1.,d/reach*1.25-.18+n*.20)
    f=np.maximum(f,cv2.GaussianBlur(small.astype(np.float32),(0,0),3))
    g=wcgrain(rng,h,w,.011)*fl[...,3:]
    ext=fl.copy(); ext[...,:3]=np.clip(ext[...,:3]+g,0,1); ext*=f[...,None]
    m=cv2.GaussianBlur(cv2.erode(kn,k(3)).astype(np.float32),(0,0),1.)*kn; m=m[...,None]
    o=v*m+ext*(1-m); o[...,:3]=np.minimum(o[...,:3],o[...,3:])
    return np.clip(o,0,1)
def place(canvas,spr,x,y,s=1.,sy=None,flip=False,wrap=True):
    sy=sy or s
    if flip: spr=spr[:,::-1]
    sp=cv2.resize(spr,None,fx=s,fy=sy,interpolation=cv2.INTER_AREA if s<1 else cv2.INTER_CUBIC); sp=np.clip(sp,0,1)
    H,W=canvas.shape[:2]; lay=np.zeros_like(canvas)
    for i in range(sp.shape[1]):
        cx=(x+i)
        if not wrap and not 0<=cx<W: continue
        y0=max(0,y); y1=min(H,y+sp.shape[0]); lay[y0:y1,cx%W]=sp[y0-y:y1-y,i]
    return lay
def over(t,b): return t+b*(1-t[...,3:4])
def near_from(base,far,a_est,gate):
    up=np.where(base>far,(base-far)/np.maximum(1-far,1e-3),(far-base)/np.maximum(far,1e-3)).max(-1)
    up=np.clip(up,0,1)*gate
    smo=cv2.GaussianBlur(cv2.dilate(cv2.GaussianBlur(up,(0,0),.7),k(5)),(0,0),2.)
    a=np.clip(np.maximum(np.maximum(a_est,up),smo*gate),0,1)
    return np.clip(base-far*(1-a[...,None]),0,1),a
def nearest(v,kn):
    d,l=cv2.distanceTransformWithLabels(1-kn,cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL)
    ys,xs=np.where(kn>0); lut=np.zeros(l.max()+1,np.int64); lut[l[ys,xs]]=np.arange(len(ys))
    i=lut[l]; return v[ys[i],xs[i]],d
def extend_near(near,a,know,rng,reach=95.,holefill=26):
    h,w=a.shape; kn=(know>.5).astype(np.uint8); v=np.dstack([near,a]).astype(np.float32)
    knc=cv2.erode(kn,k(3)); kf=kn.astype(np.float32); vb=cv2.GaussianBlur(v*kf[...,None],(0,0),2.)/np.maximum(cv2.GaussianBlur(kf,(0,0),2.),1e-3)[...,None]; fl,d=nearest(vb,knc)
    # blur grows with the distance to the known edge, no streaks
    b1=cv2.GaussianBlur(fl,(0,0),5); b2=cv2.GaussianBlur(fl,(0,0),14); t=ss(3,18,d)[...,None]; t2=ss(18,60,d)[...,None]
    fl=(fl*(1-t)+b1*t)*(1-t2)+b2*t2
    small=cv2.morphologyEx(kn,cv2.MORPH_CLOSE,k(holefill*2+1))&(1-kn)
    n=.75*noise(rng,h,w,20)+.45*noise(rng,h,w,9)
    f=1-ss(.55,.95,d/reach+.22*n*ss(0,25,d)); f=np.maximum(f,cv2.GaussianBlur(small.astype(np.float32),(0,0),3))
    col=fl[...,:3]/np.maximum(fl[...,3:],.02); col=np.clip(col+wcgrain(rng,h,w,.014),0,1)
    al=fl[...,3]*f; ext=np.dstack([col*al[...,None],al])
    m=(cv2.GaussianBlur(knc.astype(np.float32),(0,0),1.)*kn)[...,None]
    o=v*m+ext*(1-m); o[...,:3]=np.minimum(o[...,:3],o[...,3:]); return np.clip(o,0,1).astype(np.float32)
def xfade(A,B,ov):
    t=ss(0,1,np.linspace(0,1,ov,dtype=np.float32))[None,:,None]
    return np.concatenate([A[:,:-ov],A[:,-ov:]*(1-t)+B[:,:ov]*t,B[:,ov:]],1)

def mirror(A,n,shear=.75,right=True):
    """n columns past the right edge: the edge mirrored and slanted, so no visible symmetry"""
    h,w=A.shape[:2]; d,Yy=np.meshgrid(np.arange(1,n+1,dtype=np.float32),np.arange(h,dtype=np.float32))
    return np.clip(cv2.remap(A,w-1-d*.8,Yy-shear*d,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REFLECT),0,1)
