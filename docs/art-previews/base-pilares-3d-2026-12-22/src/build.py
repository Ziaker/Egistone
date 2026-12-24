"""Blender 5.2. Run in a fresh Blender process, with this directory under docs/art-previews."""
import bpy as B, math, random, json, struct, numpy as np, os
from pathlib import Path
from mathutils import Vector
from math import sin,cos,pi,tau,exp,hypot
OUT=Path(__file__).resolve().parents[1]
ROOT=OUT.parents[2]
A=ROOT/'assets/art'
D=B.data
if D.filepath and Path(D.filepath).resolve()!=OUT/'base-pilares.blend':
    raise RuntimeError("Use a fresh instance")
if not D.filepath and set(D.objects.keys())-{'Camera','Light','Cube'}:
    raise RuntimeError("Nonempty scene")
assert B.app.background or not D.filepath or Path(D.filepath)==OUT/'base-pilares.blend'
for ob in list(D.objects):D.objects.remove(ob,do_unlink=True)
for c in list(D.collections):D.collections.remove(c)
for s in list(D.scenes)[1:]:D.scenes.remove(s)
B.ops.outliner.orphans_purge(do_recursive=True)
names=['01 Nilo espelhado','02 Lótus e juncos','03 Areia basáltica','04 Terra Vermelha','05 Cais de pedra','06 Obsidiana do Duat']
def link(col,ob):
    col.objects.link(ob)
    return ob
def mesh(col,name,v,f,m=None,smooth=False,uv=None):
    me=D.meshes.new(name)
    me.from_pydata(v,[],f)
    me.update()
    if smooth:me.polygons.foreach_set('use_smooth',np.ones(len(me.polygons),dtype=bool))
    if uv is not None:
        u=me.uv_layers.new()
        u.data.foreach_set('uv',np.asarray(uv,'f').reshape(-1))
    ob=link(col,D.objects.new(name,me))
    if m:me.materials.append(m)
    return ob
def rgb(s):
    if not isinstance(s,str):return s
    return tuple(((int(s[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4))+(1,)
def begin(name):
    global mat,nt
    mat=D.materials.new(name);mat.use_nodes=True
    nt=mat.node_tree;nt.nodes.clear()
def node(ty):
    return nt.nodes.new('ShaderNode'+ty)
def inp(n,i,v):
    a=n.inputs[i]
    if isinstance(v,E):v=v.v
    if isinstance(v,B.types.NodeSocket):nt.links.new(v,a)
    else:a.default_value=rgb(v)
def end(c,lit=False,normal=None):
    out=node('OutputMaterial')
    # Matte dual light pass: evaluate both parallel suns analytically, with no Monte Carlo noise.
    if lit:
        nx,ny,nz=split(normal if normal is not None else node('NewGeometry').outputs['Normal'])
        key=sat(nx*(-.424)+ny*(-.734)+nz*.53)
        fill=sat(nx*.723-ny*.507+nz*.469)
        light=mix((.34,.27,.36,1),(1.19,.95,.74,1),key)
        n=node('MixRGB');n.blend_type='ADD';inp(n,0,fill);inp(n,1,light);inp(n,2,(.25,.3,.48,1))
        mul=node('MixRGB');mul.blend_type='MULTIPLY';inp(mul,0,1);inp(mul,1,c);inp(mul,2,n.outputs[0]);c=mul.outputs[0]
    sh=node('Emission')
    inp(sh,0,c)
    inp(out,0,sh.outputs[0])
    # Group the nodes by graph depth
    depth={}
    def level(n):
        if n not in depth:depth[n]=max([level(a.from_node)+1 for a in n.inputs for a in a.links]+[0])
        return depth[n]
    level(out);counts={}
    for n in nt.nodes:
        d=depth.get(n,0);n.location=(d*225, -counts.get(d,0)*235)
        counts[d]=counts.get(d,0)+1;n.hide=True
    return mat
def tx(p,data=False):
    n=node('TexImage');im=D.images.load(str(p),check_existing=True)
    if data:im.colorspace_settings.name='Non-Color'
    if not im.packed_file:im.pack()
    n.image=im
    return n.outputs[0]
def mix(a,b,f):
    n=node('MixRGB');inp(n,0,f);inp(n,1,a);inp(n,2,b)
    return n.outputs[0]
def op(k,*args):
    n=node('Math');n.operation=k
    for i,v in enumerate(args):inp(n,i,v)
    return E(n.outputs[0])
class E:
    def __init__(self,v):self.v=v
    def __add__(a,b):return op('ADD',a,b)
    __radd__=__add__
    def __sub__(a,b):return op('SUBTRACT',a,b)
    def __rsub__(a,b):return op('SUBTRACT',b,a)
    def __mul__(a,b):return op('MULTIPLY',a,b)
    __rmul__=__mul__
    def __abs__(a):return op('ABSOLUTE',a)
def sine(u):return op('SINE',u)
def sat(q):return op('MINIMUM',1,op('MAXIMUM',0,q))
def ramp(a,b,q):return sat((q-a)*(1/(b-a)))
def split(v):
    n=node('SeparateXYZ');inp(n,0,v)
    return [E(o) for o in n.outputs]
def noise(x,y,z,scale,detail=2):
    v=node('CombineXYZ')
    for i,a in enumerate([x,y,z]):inp(v,i,a)
    n=node('TexNoise');inp(n,'Vector',v.outputs[0]);inp(n,'Scale',scale);inp(n,'Detail',detail)
    return E(n.outputs[0])
def time():
    a=node('Value').outputs[0]
    a.driver_add('default_value').driver.expression='(frame-120*floor(frame/120))*pi/60'
    return E(a)
def ink(c,grain):
    return mix(c,'382846',ramp(.57,.78,grain)*.12)
def material(k):
    begin(names[k-1]+' • pigmento')
    t=time();g=node('NewGeometry')
    x,y,z=split(g.outputs['Position']);nx,ny,nz=split(g.outputs['Normal'])
    u=abs(x-3)
    p=noise(x,y,0,2.6)-.5
    grain=noise(x,y,z,83,1)
    side=ramp(2.3,3.5,u)
    foot=ramp(-1.55,-.83,y)
    dist=op('SQRT',(u-3.18)*(u-3.18)+(y+.86)*(y+.86))
    if k in [1,2,5]:
        shallow=k==2
        bend=sine(x*3.2+y*2+t*2)*.43+sine(y*8-x*1.7-t)*.48
        broken=noise(x*.68,y*4,sine(t)*.55,5)
        cap=sine(17*y+2*x+t*3+bend*2+p*5)
        tone=sat(.42+ny*1.4-nx*.48+cap*.1+p*.7)
        lo,hi=('115963','43aa94') if shallow else (('18475c','3d9295') if k==5 else ('0f4366','2a6278'))
        c=mix(lo,hi,tone)
        c=mix(c,'97d0b7' if shallow else '85b1bd',ramp(.46,.56,tone)*.29)
        # Broken bands of sky, ripple arcs and thin calligraphic foam.
        glint=ramp(.51,.66,broken)*ramp(.12,.94,cap+ny*2)
        c=mix(c,'ffd884' if shallow else 'b8d8d5',glint*(.88 if shallow else .58))
        wave=dist*(8 if shallow else 11)-t*(2 if shallow else 3)+p*2+bend*.22
        arc=ramp(.93,.999,sine(wave))*ramp(2.35,.4,dist)*ramp(.24,.59,broken+p*.63)
        c=mix(c,'f7ecc7' if not shallow else 'bce8ce',arc*.77)
        edge=ramp(.15,.035,abs(dist-.30+p*.51+.083*sine(t*3+dist)))
        foam=ramp(.72,.79,broken*.5+tone*.39+cap*.19)*ramp(1.7,.3,dist)
        c=mix(c,'fff0cc',sat(foam+edge))
        if k==1:
            mist=ramp(-1.65,-.78,y+.12*sine(3*x+t)+p*.36)*(.43+.13*sine(4*x-t))
            c=mix(c,'c4d5d9',mist)
    elif k==3 or k==4:
        red=k==4
        phase=x*(4 if red else 6)+y*(2 if red else -2)+sine(3*y+x+t)*.77+p*1.2-t*(1 if red else 3)
        ridge=sine(phase+.42*sine(phase))
        line=sine(phase*3+2*sine(x*3+y*5+t)+p*4+t*2)
        shade=sat(.48-nx*1.1-ny*.9+ridge*.2+line*.066+p*.3)
        c=mix('9a3d2f' if red else '2d3340','c8623d' if red else '495264',ramp(.08,.65,shade))
        c=mix(c,'e08d58' if red else '697591',ramp(.55,.96,shade))
        c=mix(c,'672f38' if red else '202138',ramp(.82,.99,line)*.46)
        fine=sine(phase*5+3*sine(y*3.1+x-t)+.8*ridge+p*4)
        c=mix(c,'ffbe72' if red else '9fb1c9',ramp(.82,1,fine)*(.14 if red else .22)*ramp(.25,.65,grain))
        stream=y+.16*sine(x*2-t*2)+.07*sine(4*x+t)
        veil=noise(x*.35,stream*5,sine(t),3)
        gust=ramp(.06,.9,sine(x*2.8+y-t*4)+p)
        c=mix(c,'ffc882' if red else 'd6e3f3',ramp(.49,.75,veil)*gust*.46)
        if not red:c=mix(c,'effaff',ramp(.705,.775,grain)*ramp(.78,1,sine(x*5+y*8+3*t)))
    else:
        a=x*2.25+1.8*y+.95*sine(y*3+x*.9-t)+sine(2*x+y+t)*.75
        b=y*4+.8*sine(x*2.1-t)+t
        fold=sine(a+t+1.3*sine(b)+1.4*p)
        tone=sat(.47+fold*.31-ny*.37-nx*.32)
        c=mix('211833','53345e',tone)
        c=mix(c,'705787',ramp(.58,.89,tone)*.57)
        seam=abs(fold-.16+sine(x+y+t)*.45)
        veining=ramp(.14,.02,seam)*ramp(-.4,.55,sine(b+x*.7-t*2)+p*2)
        c=mix(c,mix('47bcb3','ecc37a',ramp(-.3,.3,sine(x*2-y+t))),veining)
        for j in range(2):
            trail=y+1.04+j*.56+.16*sine(2*x+t+j)+.12*sine(x*4-t)+p*.64
            c=mix(c,'bda5c8',ramp(.30,.02,abs(trail))*(.31+.14*sine(x*2+t+j)))
    shadefoot=ramp(-1.18,-.53,y)*ramp(3.23,2.96,u)
    c=mix(c,'281f3e',sat(shadefoot*.76+side*.12+ramp(.54,.14,dist)*.41))
    return end(ink(c,grain))


def falling(a,b,q):
    r=np.clip((q-a)/(b-a),0,1)
    return r*r*(3-2*r)
def height(k,x,y,t):
    S=np.sin; C=np.cos;u=np.abs(x-3)
    outside=falling(3,3.46,u)
    d=np.hypot(u-3.18,y+.86)
    mask=falling(-.98,-1.66,y)
    bank=np.exp(-d*d*.96)*outside
    if k==1:
        h=-.102+.062*S(y*5.2+x*.9+t*2+.6*S(x*2+t))+.028*S(4*x-2*y-t*3)
        h+=.049*S(d*9-3*t)*np.exp(-d*.75)
        h+=bank*(.19+.06*S(t*3))
    elif k==2:
        h=-.071+.026*S(3*y+2*x+t)+.038*S(7*d-t*2)*np.exp(-.35*d)
        h+=.075*bank
    elif k==3:
        a=x*5.3-y*2+.78*S(y*3+x+t)-t*3
        h=-.135+.072*S(a+.54*S(a))+.042*S(3*y+1.65*x+t)+bank*.18
    elif k==4:
        a=x*3.6+y*1.8+.91*S(2*y+.85*x+t)-t
        h=-.174+.114*S(a+.64*S(a))+.061*C(x*2-y*1.4+t)
        h+=.33*bank+.11*outside*np.exp(-d*.25)
    elif k==5:
        h=-.196+.106*S(t+.51*x+.7*y)+.02*C(x*3-y*4-t*2)
    else:
        a=x*2.25+1.8*y+.95*S(y*3+x*.9-t)+S(2*x+y+t)*.75
        h=-.17+.108*S(a+t+1.3*S(y*4+.8*S(x*2.1-t)+t))+.042*C(x-y*3+t)
        h+=bank*(.21+.04*S(t))
    return -11.5+np.clip(h*(mask+(1-mask)*outside),-.50,.166*outside)
def animate(o,poses):
    # Relative shape deltas leave the immutable seam bit-exact on every subframe.
    for i,pts in enumerate(poses[:-1]):
        a=o.shape_key_add(name='F%03d'%(i*3),from_mix=False)
        pts=np.asarray(pts,'f').copy()
        if 'juncos' in o.name:
            np.minimum(pts[:,2],-11.335,out=pts[:,2])
        a.data.foreach_set('co',pts.reshape(-1))
        if i:
            a.driver_add('value').driver.expression='max(0,1-fabs(frame-120*floor(frame/120)-'+str(i*3)+')/3)'
def grid(k,col):
    nx,ny=(28,14) if k==5 else (36,21)
    X=np.r_[np.linspace(-2,0,5),np.linspace(0,6,nx-7)[1:],np.linspace(6,8,5)[1:]]
    Y=np.r_[-6.5,-5.3,-4.25,np.linspace(-3.65,-1.5,ny-8),-1.29,-.98,-.78,-.52,0,1.5]
    assert len(X)==nx+1 and len(Y)==ny+1
    x,y=[a.flatten() for a in np.meshgrid(X,Y)]
    w=nx+1;n=len(x)
    faces=[(j,j+1,j+w+1,j+w) for j in range(n-w) if j%w<nx]
    rim=list(range(nx))+list(range(nx,n-w,w))+[n-1]+list(range(n-2,n-w,-1))+list(range(n-w,0,-w))
    assert len(rim)==2*(nx+ny)
    for i,v in enumerate(rim):
        j=(i+1)%len(rim)
        faces.append((v,n+i,n+j,rim[j]))
    faces.append((n,n+nx+ny+nx,n+nx+ny,n+nx))
    def form(t):
        z=height(k,x,y,t)
        return np.vstack([np.c_[x,y,z],np.c_[x[rim],y[rim],np.full(len(rim),-12.01)]])
    poses=[form(tau*(i%40)/40) for i in range(41)]
    o=mesh(col,names[k-1]+' • superfície',poses[0],faces,material(k))
    for p in list(o.data.polygons)[:nx*ny]:p.use_smooth=True
    animate(o,poses)
    o['seam_count']=n
    o['base']=-12.01
    return o
def greenery(col):
    # Slender flexible shoots and cupped, notched leaves, tethered outside the playable span.
    rng=random.Random(824)
    faces=[];kinds=[];poses=[[] for _ in range(41)]
    def part(fun,fs,kind):
        n=len(poses[0])
        for i,p in enumerate(poses):p.extend(fun(tau*(i%40)/40))
        for j,f in enumerate(fs):
            faces.append(tuple(n+v for v in f)); kinds.append(kind[j%len(kind)])
    for side in [-1,1]:
        for i,(a,b,r) in enumerate([(.38,-2.2,.255),(.78,-1.82,.21),(.69,-2.6,.205),(.19,-1.55,.145),(.985,-2.14,.158),(.26,-2.98,.17)]):
            x=3+side*(3+a);y=b+.088*side*math.sin(3*i);ang=rng.random()*tau
            def leaf(t):
                cx=x+.033*sin(t+ang);cy=y+.04*cos(t+ang)
                z=float(height(2,cx,cy,t))+.066
                vs=[(cx,cy,z+.006)]
                for j in range(12):
                    u=ang+.065*sin(t+ang)+j*.525
                    rr=r*(.94+.06*sin(u*3))
                    xx=cx+rr*cos(u);yy=cy+rr*sin(u)
                    vs.append((xx,yy,z+.025+.022*sin(u+t+ang)+.013*cos(3*u)))
                vs.append((cx+r*.32*cos(ang-.25),cy+r*.32*sin(ang-.25),z+.015))
                return vs
            part(leaf,[(0,j+1,j+2) for j in range(12)]+[(0,13,1)],[2,0,0,0,0,0,0,2,2,2,2,2,0])
        for j in range(12):
            x=3+side*(3+rng.uniform(.49,1.06));y=-rng.uniform(1.23,1.96)
            lean=rng.uniform(-.24,.23);ang=rng.random()*tau
            def reed(t):
                vs=[]
                for d in [0,.56,1]:
                    cx=x+d*d*(lean+.09*sin(t+ang));cy=y+.08*d*cos(ang+t)
                    z=-11.68+.317*d+.029*sin(ang+t)*d
                    for u in [-1,1]:vs.append((cx+.019*u*(1-.97*d),cy+.018*u,z+.006*u))
                return vs
            part(reed,[(0,1,3,2),(2,3,5,4)],[2,3 if j%3 else 1])
    ob=mesh(col,'Lótus • lâminas e juncos',poses[0],faces)
    for h in ['609e52','caba62','478951','ddae56']:
        begin('Folha '+h)
        x,y,z=split(node('NewGeometry').outputs[0])
        c=mix(h,'c4d668',ramp(-11.55,-11.36,z)*.76)
        ob.data.materials.append(end(mix(c,'214a50',ramp(-11.51,-11.565,z))))
    for p,i in zip(ob.data.polygons,kinds):p.material_index=i
    animate(ob,poses)
def quay(col):
    rnd=random.Random(314);v=[];faces=[];ids=[]
    for row in range(3):
        a=-1.05-.695*row
        edges=[-2,-.64,.49,1.87,3.38,4.7,6.02,7.2,8] if row%2==0 else [-2,-1.2,.04,1.18,2.56,3.99,5.44,6.8,8]
        for j,(l,r) in enumerate(zip(edges,edges[1:])):
            if (row,j) in [(2,0),(2,3),(2,7),(1,6)]:continue
            l+=rnd.uniform(.025,.061);r-=rnd.uniform(.025,.061)
            f=a-.665+rnd.uniform(-.02,.06);a1=a-rnd.uniform(0,.036)
            z=-11.514-.054*row-rnd.random()*.042
            cut=rnd.uniform(.08,.22)
            corners=[(l,f+cut),(l+cut,f),(r-.079,f),(r,f+.12),(r,a1-.04),(r-.06,a1),(l+.065,a1),(l,a1-.07)]
            n=len(v);color=rnd.randrange(3)
            for h,inset in [(-11.91,0),(z-.046,0),(z,.042)]:
                for x,y in corners:
                    v.append((x+inset*(1 if x<(l+r)*.5 else -1),y+inset*(1 if y<(a1+f)*.5 else -1),h+rnd.uniform(-.009,.009)))
            for b in (0,8):
                for i in range(8):
                    t=(i+1)%8;faces.append((n+b+i,n+b+t,n+b+t+8,n+b+i+8));ids.append(3 if not b else 4)
            faces.append(tuple(n+i for i in range(16,24)));ids.append(color)
    ob=mesh(col,'Cais • lajes e degraus de arenito',v,faces)
    for h in ['dcb581','c7926b','e7cb98','805255','f2d09a']:
        begin('Arenito '+h);x,y,z=split(node('NewGeometry').outputs[0])
        r=noise(x,y*2,z,5)
        c=mix(h,'956551',ramp(.47,.78,r)*.37)
        wet=ramp(-11.55,-11.78,z-.058*sine(time()+.51*x+.7*y))
        vein=noise(x*1.8,y*1.4,z*.2,2.1,2)
        c=mix(c,'714852',ramp(.014,.003,abs(vein-.52))*ramp(.48,.70,r)*.73)
        c=mix(c,'36707b',wet*.69)
        ob.data.materials.append(end(ink(c,noise(x,y,z,53)),True))
    for p,i in zip(ob.data.polygons,ids):p.material_index=i

def read_glb(file):
    raw=file.read_bytes()
    l=struct.unpack_from('<I',raw,12)[0]
    db=json.loads(raw[20:20+l])
    def array(i,w):
        a=db['accessors'][i];b=db['bufferViews'][a['bufferView']]
        off=l+28+b.get('byteOffset',0)+a.get('byteOffset',0)
        return np.frombuffer(raw,{5126:'<f4',5123:'<u2',5125:'<u4'}[a['componentType']],a['count']*w,off).reshape(-1,w)
    for n in db['nodes']:
        if 'mesh' not in n:continue
        pr=db['meshes'][n['mesh']]['primitives'][0]
        at=pr['attributes'];v=array(at['POSITION'],3)[:,[0,2,1]].copy();v[:,1]*=-1
        f=array(pr['indices'],1).reshape(-1,3)
        uv=array(at['TEXCOORD_0'],2).copy() if 'TEXCOORD_0' in at else None
        if uv is not None:uv[:,1]=1-uv[:,1]
        yield n['name'],v,f,uv
def rock_and_row(col):
    for name,v,f,uv in read_glb(A/'well/well.glb'):
        if not name.startswith('rock_'):continue
        begin(name);x,y,z=split(node('NewGeometry').outputs[0])
        h=noise(x,y,z,2);stripe=sine(z*4+h*2)
        c=mix('bf6a4a','e29065',ramp(-.5,.72,stripe)*.59+h*.36)
        nm=node('NormalMap');inp(nm,'Color',tx(A/('well/'+name+'_normal.png'),True));inp(nm,'Strength',.48)
        c=mix(c,'733b47',ramp(-10.9,-11.65,z)*.68)
        c=mix(c,'853f37',ramp(.025,.005,abs(sine(z*3.9+h*.65)))*.34)
        m=end(ink(c,noise(x,y,z,54)),True,nm.outputs[0])
        top=v[f,2].max(axis=1)
        for shift,ff in [(0,f[top<.35]),(8,f[top+8>-.3])]:
            ob=mesh(col,name+(' • extensão' if shift else ''),v,ff,m,False,uv[ff]);ob.location.z=shift
    for j,s in enumerate(['sun','pyramid','scarab','ankh','eye','lotus']):
        stem='stone_'+s;v=[];f=[];uv=[];tex=[]
        for line in (A/('stones/'+stem+'.obj')).read_text().splitlines():
            row=line.split()
            if not row:continue
            if row[0]=='v':
                x,z,y=map(float,row[1:4]);v.append((x,-y,z))
            if row[0]=='vt':tex.append(tuple(map(float,row[1:3])))
            if row[0]=='f':
                ids=[tuple(int(i)-1 for i in token.split('/')[:2]) for token in row[1:]]
                f.append(tuple(a for a,b in ids));uv.extend(tex[b] for a,b in ids)
        begin(stem)
        nm=node('NormalMap');inp(nm,'Color',tx(A/('stones/'+stem+'_normal.png'),True));inp(nm,'Strength',.86)
        m=end(tx(A/('stones/'+stem+'_albedo.png')),True,nm.outputs[0])
        ob=mesh(col,stem,v,f,m,True,uv);ob.scale=(.9,)*3
        ob.location=(j+.5,-.3,-11.5-.9*min(p[2] for p in v))
    # Full-bleed painting used by the actual game. Crop away the baked foreground dunes.
    begin('Nilo • fundo')
    sky=end(tx(ROOT/'assets/ui/nilo/bg_game.webp'))
    d=3;scale=(30.4+d)/30;w=4.5*scale;h=8*scale;z=-1.6-3.025*scale
    mesh(col,'Nilo',[(3-w,d,z-h),(3+w,d,z-h),(3+w,d,z+h),(3-w,d,z+h)],[(0,1,2,3)],sky,False,[(0,0),(1,0),(1,1),(0,1)])
def setup():
    base=D.collections.new('Contexto • Egistone')
    rock_and_row(base)
    cam=link(base,D.objects.new('Partida',D.cameras.new('120 mm')))
    cam.data.sensor_fit='HORIZONTAL';cam.data.sensor_width=36;cam.data.lens=120
    cam.data.shift_y=-3.025/9
    cam.location=(3,-30.4,-1.6);cam.rotation_euler=(pi/2,0,0)
    close=link(base,D.objects.new('Junção',D.cameras.new('Detalhe')))
    close.location=(1.26,-6.18,-9.96)
    close.rotation_euler=(Vector((.56,-1.36,-11.40))-close.location).to_track_quat('-Z','Y').to_euler()
    close.data.lens=51;close.data.sensor_fit='HORIZONTAL'
    for label,power,h,angles in [('Sol',2.45,'ffdbad',(58,0,-30)),('Preenchimento',1.18,'aabdfc',(62,0,55))]:
        ld=D.lights.new(label,'SUN');ld.energy=power;ld.color=rgb(h)[:3]
        ld.use_shadow=False
        light=link(base,D.objects.new(label,ld));light.rotation_euler=[math.radians(a) for a in angles]
    wld=D.worlds.new('Luz mineral');wld.color=(.23,.205,.30)
    ref=list(read_glb(A/'well/sand_front.glb'))[0]
    assert len(ref[2])==1440
    print("sand_front",ref[1].min(0),ref[1].max(0))
    scenes=[]
    for k,name in enumerate(names,1):
        s=B.context.scene if k==1 else D.scenes.new(name)
        s.name=name;scenes.append(s);s.camera=cam;s.world=wld
        s.collection.children.link(base)
        col=D.collections.new(name)
        s.collection.children.link(col)
        grid(k,col)
        if k==2:greenery(col)
        if k==5:quay(col)
        s.frame_start=0;s.frame_end=119;s.render.fps=30;s.render.fps_base=1
        s.render.resolution_percentage=100;s.render.resolution_x=720;s.render.resolution_y=1280
        try:s.render.engine='CYCLES'
        except TypeError:raise RuntimeError('Cycles unavailable')
        s.cycles.samples=4;s.cycles.max_bounces=0;s.cycles.use_denoising=False
        s.cycles.use_adaptive_sampling=False;s.cycles.use_animated_seed=False
        s.view_settings.view_transform='Standard'
        s.render.image_settings.file_format='PNG';s.render.image_settings.color_mode='RGB'
        s.render.image_settings.compression=10
        s.render.use_persistent_data=True
        s.render.filepath='//media/'+str(k)+'-'
        s.frame_set(0)
    for screen in D.screens:
        for area in screen.areas:
            if area.type=='VIEW_3D':
                a=area.spaces.active;a.region_3d.view_perspective='CAMERA';a.overlay.show_overlays=False
    if B.context.window:B.context.window.scene=scenes[0]
    prefs=B.context.preferences.filepaths
    keep=prefs.save_version
    try:
        prefs.save_version=0
        B.ops.wm.save_as_mainfile(filepath=str(OUT/'base-pilares.blend'),compress=True)
    finally:prefs.save_version=keep
    print([(s.name,len(s.objects)) for s in scenes])
setup()
