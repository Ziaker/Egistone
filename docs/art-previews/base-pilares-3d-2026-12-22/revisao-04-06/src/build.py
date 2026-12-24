"""Use the original base-pilares.blend in Blender 5.2 with Motion Lens enabled.
The original is only read. All output is under the revision directory.
"""
from pathlib import Path
import os,json,math,random,numpy as np,bpy as B
from math import pi,cos,sin,exp,tau
from mathutils import Vector
from motion_lens_parts.analysis import analyze_motion,build_report
from motion_lens_parts.fixes.optimizer import run_closed_loop_optimizer
OUT=Path(__file__).resolve().parents[1]
ML=OUT/'motion-lens'
D=B.data
base=OUT.parent/'base-pilares.blend'
dest=OUT/'revisao.blend'
assert Path(D.filepath).resolve() in (base,dest)
assert not D.is_dirty or Path(D.filepath).resolve()==dest
# Use the same render materials and mesh helpers. Only load the reusable function definitions.
src=(OUT.parent/'src/build.py').read_text(encoding='utf8')
exec(src[src.index('def link('):src.index('def material(')],globals())
exec(src[src.index('def falling('):src.index('def height(')],globals())
S,C=np.sin,np.cos
PITS=[(1.18,-1.95,.815,31),(4.67,-2.095,.74,89)]
def bell(t,c,s):return math.exp((cos(t-c)-1)/(s*s))
def shot(t,f):
    d=t-tau*f/120
    return bell(d,0,.33)
def openpit(t,f):
    d=t-tau*f/120
    return .2+.8*bell(d,-.08,1.12)
def phase(f):return tau*(f%120)/120
def clock_delta(t,f):return (t*120/tau-f+60)%120-60
def breath(t,j):
    a=t*[1,2,3,1,2,3][j]+[.75,3.4,1.3,2.4,4.3,.3][j]
    return sin(a+.56*sin(a-.82)+.24*sin(3*t-j*.7))
def rig_and_lens(s,k):
    B.context.window.scene=s
    ctrl=D.collections.new('Motion Lens • '+str(k))
    s.collection.children.link(ctrl)
    arm=link(ctrl,D.objects.new('Movimento '+str(k),D.armatures.new('Controles '+str(k))))
    arm.hide_render=True;arm.show_in_front=False
    view=B.context.view_layer
    B.ops.object.select_all(action='DESELECT')
    view.objects.active=arm;arm.select_set(True)
    if k==4:
        pts=[('Antlion.L',1.18,-1.95),('Antlion.R',4.67,-2.095),('Crest.W',-.32,-1.76),('Crest.M',2.86,-1.85),('Crest.E',6.45,-1.83)]
    else:
        pts=[('Fold.%02d'%j,x,y) for j,(x,y) in enumerate([(-.3,-1.9),(1.05,-2.2),(2.3,-1.7),(3.6,-2.43),(4.78,-2.07),(6.18,-1.88)])]
    B.ops.object.mode_set(mode='EDIT')
    for name,x,y in pts:
        bone=arm.data.edit_bones.new(name)
        bone.head=(x,y,-11.78);bone.tail=(x,y+.28,-11.78)
    anchor=arm.data.edit_bones.new('Stationary')
    anchor.head=(3,-.78,-11.5);anchor.tail=(3,-.5,-11.5)
    B.ops.object.mode_set(mode='OBJECT')
    for j,(name,x,y) in enumerate(pts):
        pb=arm.pose.bones[name]
        for f in range(121):
            t=phase(f)
            if k==4 and j<2:
                peak=PITS[j][3]
                # Buried, preparatory counter-motion, flick and recoil.
                a=shot(t,peak)
                dz=.179*a+.025*bell(t,tau*peak/120-.50,.24)
                pb.location=(.018*a*(-1)**j,.042*sin(t-tau*peak/120)*a,dz)
            elif k==4:
                pb.location=(.029*sin(t*2-j*1.2),.041*sin(t*2-.87*j),.045*sin(t*2-j*1.24)+.012*cos(t*3+j))
            else:
                v=breath(t,j)
                pb.location=(.057*breath(t,j-1),.045*sin(2*t-j),.074*v)
            pb.keyframe_insert('location',frame=f)
    arm.animation_data.action.name=s.name+' · base'
    s.motion_lens_output_dir=str(ML)
    s.motion_lens_bone_map=json.dumps({n:n for n,_,_ in pts})
    s.motion_lens_ground_z=-12.01
    s.motion_lens_profile_preset='STYLIZED_CARTOON'
    s.motion_lens_analyze_color=False
    s.frame_set(0)
    def scan(tag):
        res=analyze_motion(B.context,armature_name=arm.name,use_cache=False,max_issues=500)
        report=build_report(B.context,analysis=res)
        (ML/f'{k}-{tag}.txt').write_text(report,encoding='utf8')
        print('ML',k,tag,res.overall_score,res.issue_count_total, list(res.positions),len(res.frames))
        assert all(n in res.positions for n,_,_ in pts)
        assert len(res.frames)==121
        return res
    before=scan('base')
    report=run_closed_loop_optimizer(B.context,activate_result=True)
    res=scan('final')
    data={'source':report,'action':res.action,'fps':res.fps,'frames':list(res.frames),'height':res.height,'speed':res.speed,'score':res.overall_score,'alerts':[{'kind':i.kind,'bone':i.bone,'frame':i.frame,'detail':i.detail} for i in res.all_issues]}
    (ML/f'{k}.json').write_text(json.dumps(data,ensure_ascii=False,indent=2,default=float),encoding='utf8')
    for nm,_,_ in pts:
        assert np.ptp(res.height[nm])>.04
        assert abs(res.height[nm][0]-res.height[nm][-1])<1e-6
    s.frame_set(0)
    return arm,pts
def bind(ob,arm,weights):
    for name,weight in weights.items():
        vg=ob.vertex_groups.new(name=name)
        for i,w in enumerate(weight):
            if w>1e-5:vg.add([i],float(w),'REPLACE')
    # The stationary group stops Blender normalizing small displacements up to full weight.
    vg=ob.vertex_groups.new(name='Stationary')
    for i,w in enumerate(np.sum(list(weights.values()),axis=0)):
        if w<1:vg.add([i],float(1-w),'REPLACE')
    mod=ob.modifiers.new('Motion Lens · action','ARMATURE')
    mod.object=arm
    mod.use_bone_envelopes=False
    mod.use_vertex_groups=True
    return mod
def morph(ob,fun,step=2):
    for i in range(0,120,step):
        p=fun(phase(i))
        a=ob.shape_key_add(name='F%03d'%i,from_mix=False)
        a.data.foreach_set('co',np.array(p,'f').ravel())
        if i:
            a.driver_add('value').driver.expression=f'max(0,1-fabs(frame-120*floor(frame/120)-{i})/{step})'
def activate(s,k):
    B.context.window.scene=s
    for c in list(s.collection.children):
        if not c.name.startswith('Contexto'):
            for o in list(c.objects):D.objects.remove(o,do_unlink=True)
            D.collections.remove(c)
    s.name=('04 Terra Vermelha' if k==4 else '06 Obsidiana do Duat')
    col=D.collections.new(s.name)
    s.collection.children.link(col)
    s.frame_start=0;s.frame_end=119;s.render.fps=30
    s.render.filepath='//media/'+str(k)+'-'
    s.frame_set(0)
    return col
def session():
    if Path(D.filepath).resolve()==base:
        assert not dest.exists()
        B.ops.wm.save_as_mainfile(filepath=str(dest),compress=True)
    s4=next(s for s in D.scenes if s.name.startswith('04'))
    B.context.window.scene=s4
    for s in list(D.scenes):
        if s.name[:2] not in ['04','06']:D.scenes.remove(s)
    B.ops.outliner.orphans_purge(do_recursive=True)
    return list(sorted(D.scenes,key=lambda s:s.name))


def radius(x,y,cx,cy,r):
    return np.hypot(x-cx,(y-cy)*1.08)/r

def terrain(k,x,y,t):
    u=np.abs(x-3)
    edge=falling(3,3.48,u)
    m=falling(-.98,-1.5,y)
    bank=np.exp(-.77*((u-3.38)**2+(y+1.46)**2))*edge
    if k==4:
        a=2.95*x+1.92*y+1.22*S(2.32*y+.69*x+.25*sin(2*t))-.45*sin(t)
        ridge=S(a+.65*S(a-.72))
        h=-.182+.088*ridge+.04*C(2*x-2.45*y+.82*sin(t*2))+.013*S(a*2.3+.69*sin(t*3))
        for cx,cy,r,f in PITS:
            d=radius(x,y,cx,cy,r)*(1+.042*S(x*9+y*3)+.03*S(y*12-x*6))
            v=openpit(t,f)
            # A shallow front lip keeps the head visible in the game's very low viewing angle.
            lip=falling(cy-.53,cy+.44,y)
            d=d+.135*(1-v)
            pit=-.116-.227*v*falling(1.03,.02,d)+(.057*lip-.063*(1-lip))*np.exp(-((d-.94)/.24)**2)
            slip=bell(t,tau*(f+13)/120,.38)
            # A narrow failure travels down the back wall during the recoil.
            slope=(x-cx)-(.53 if f==31 else -.55)*(y-cy)
            slip_d=.57-.36*sin(t-tau*(f+13)/120)
            pit-=slip*.078*falling(.38,.08,abs(slope))*np.exp(-((d-slip_d)/.27)**2)*falling(-.12,.1,y-cy)
            h=h+(pit-h)*falling(1.39,.87,d)
        h=np.minimum(-.044,h)+.305*bank+.073*edge
    else:
        # Off-axis compression ridges with a slower return stroke than the contraction.
        a=breath(t,1);b=breath(t,3);c=breath(t,5)
        xx=x+.147*S(2.25*y+.99*x+b*.81)+.096*a
        yy=y+.204*S(1.91*xx+.52*a)+.063*S(2.87*x+.5*c)
        p=2.55*xx-3.66*yy+.74*S(1.72*xx+yy+.71*b)+.46*c
        h=-.22+.094*S(p+.34*S(p))+.061*C(3.2*yy+1.73*xx+.91*a)+.015*S(p*2+.37*c)
        h+=.263*bank+.072*edge
    return -11.5+m*np.minimum(-.049+.155*edge,np.maximum(h,-.422))

def ground(k,col,arm,pts):
    nx,ny=(36,19) if k==4 else (42,20)
    X=np.r_[np.linspace(-2,0,5),np.linspace(0,6,nx-7)[1:],np.linspace(6,8,5)[1:]]
    Y=np.r_[-6.5,-5.2,-4.24,np.linspace(-3.6,-1.5,ny-8),-1.26,-.98,-.78,-.52,0,1.5]
    assert len(X)==nx+1 and len(Y)==ny+1
    x,y=[a.flatten() for a in np.meshgrid(X,Y)]
    w=nx+1;n=len(x)
    faces=[(j,j+1,j+w+1,j+w) for j in range(n-w) if j%w<nx]
    rim=list(range(nx))+list(range(nx,n-w,w))+[n-1]+list(range(n-2,n-w,-1))+list(range(n-w,0,-w))
    for i,v in enumerate(rim):
        j=(i+1)%len(rim)
        faces.append((v,n+i,n+j,rim[j]))
    faces.append((n,n+nx+ny+nx,n+nx+ny,n+nx))
    def form(t):
        return np.vstack([np.c_[x,y,terrain(k,x,y,t)],np.c_[x[rim],y[rim],np.full(len(rim),-12.01)]])
    o=mesh(col,'Dunas • escavação' if k==4 else 'Obsidiana • compressão',form(0),faces,sand() if k==4 else duat())
    for p in list(o.data.polygons)[:nx*ny]:p.use_smooth=True
    morph(o,form)
    o['seam_count']=n
    o['base']=-12.01
    g=falling(-.98,-1.49,y)*falling(5,4.46,abs(x-3))*falling(-6.5,-5.2,y)
    g*=falling(0,.2,np.abs(abs(x-3)-3))
    if k==4:
        for cx,cy,r,f in PITS:g*=falling(.52,1.38,radius(x,y,cx,cy,r))
    weights={}
    for name,cx,cy in pts:
        if name.startswith('Antlion'):continue
        d2=((x-cx)/(1.25 if k==4 else .72))**2+((y-cy)*.86)**2
        weights[name]=np.r_[.58*g*np.exp(-d2),np.zeros(len(rim))]
    bind(o,arm,weights)

def surface():
    t=time()
    geom=node('NewGeometry')
    x,y,z=split(geom.outputs['Position'])
    nx,ny,nz=split(geom.outputs['Normal'])
    return t,x,y,z+11.5,nx,ny,nz
def line(q,w,soft):
    return ramp(w+soft,w,abs(q))
def sand():
    begin('Terra • ocre, carmim e areia em queda')
    t,x,y,h,nx,ny,nz=surface()
    grit=noise(x,y,h,26,2)
    tint=noise(.68*x,y,h,2.67,3)
    p=1.48*x+2.5*y+1.17*sine(1.84*y+1.12*x+.4*sine(t))+.37*sine(2.4*x+3*y)
    relief=h*4.7+.16+nx*(-.56)-ny*1.03+(tint-.5)*.68
    c=mix('653046','9a3d2f',ramp(-1.51,-.91,relief))
    c=mix(c,'c8623d',ramp(-1.01,-.42,relief))
    c=mix(c,'e08d58',ramp(-.49,.04,relief))
    c=mix(c,'f5b972',ramp(.07,.31,relief)*.71)
    # Cross beds and slip faces follow the relief instead of moving with the wind.
    strata=h*14+p+.32*sine(p*2.6)+.39*(grit-.5)
    c=mix(c,'6e2c36',line(sine(strata*2.24),.037,.18)*(.1+.21*ramp(.35,.6,tint)))
    c=mix(c,'ffd282',line(sine(strata*2.24+.33),.028,.16)*.19)
    c=mix(c,'753540',line(relief+.39,.004,.04)*.39)
    c=mix(c,'ffcb81',line(relief+.25,.006,.09)*.38)
    for cx,cy,r,f in PITS:
        dt=t-f*tau/120
        a=x-cx;b=(y-cy)*1.08
        d=op('SQRT',a*a+b*b)*(1/r)
        theta=op('ARCTAN2',b,a)
        v=op('EXPONENT',(sine(dt+.08+pi/2)-1)*.7972)
        d=d*(1+.041*sine(theta*5+.6)+.029*sine(theta*8)+.084*(tint-.5))+.108*(1-v)
        roll=ramp(.46,.98,sine(dt-.065+pi/2))
        slope=sat((d-.1)*1.31+.55*(a+.39*b)+.25*(tint-.5))
        q=d*15.0+.88*sine(3*theta-d*2)+.61*sine(5*theta+dt)+.32*sine(22*theta)+.97*(grit-.5)+1.65*roll
        pit=mix('43243a','993837',ramp(.01,.42,slope))
        pit=mix(pit,'e27a40',ramp(.39,.86,slope))
        pit=mix(pit,'5d2031',line(sine(q),.01,.29)*.45)
        pit=mix(pit,'ffc36f',line(sine(q-.47),.01,.27)*ramp(.13,.82,d)*.73)
        slip=sine(theta*6.0+3*d+.34*sine(theta*13))+sine(theta*11+2.7*d)
        fall=op('EXPONENT',(sine(dt-.85+pi/2)-1)*6)
        pit=mix(pit,'ffac5a',ramp(.76,1.32,slip)*ramp(.22,.65,d)*fall*.83)
        slide_x=a-b*(.49 if f==31 else -.51)
        run=fall*ramp(-.14,.19,b)*line(slide_x+.03*sine(16*b),.047,.125)
        cascade=d-.58+.48*sine(dt-.68)+.13*(grit-.5)
        pit=mix(pit,'622536',run*.7)
        pit=mix(pit,'ffbf70',run*line(cascade,.085,.18)*(.6+ramp(.36,.65,grit)*.4))
        pit=mix(pit,'36203a',ramp(.44,.18,d)*(.34+.61*v))
        pit=mix(pit,'f7a956',ramp(.69,.98,d)*.58)
        c=mix(c,pit,ramp(1.16,.74,d))
        c=mix(c,'792e31',line(d-.93,.006,.035)*ramp(.38,.7,tint)*.60)
        c=mix(c,'ffd48a',line(d-.97,.008,.058)*ramp(.32,.72,tint)*.71)
    wind=noise(.48*x-.46*sine(t*2+y),8*y+.88*sine(.96*x+t*2),.44*sine(t*3),1.72,2)
    gust=ramp(.46,.95,sine(2*t-1.58*x+.84*sine(x+y*3)))
    c=mix(c,'ffcb79',ramp(.49,.7,wind)*gust*.84)
    # Wind streaks lift and thin out above the two slip faces.
    trail=y+1.73+.12*sine(2.6*x-2*t)+.31*sine(.83*x-2*t)+.22*sine(t*3-x*.4)
    eddy=ramp(.32,.92,sine(3*t-1.38*x+.7))
    veil=line(trail,.01,.22)*.42+line(trail+.11+.1*sine(x+t),.006,.04)*.38
    c=mix(c,'ffdb92',veil*eddy*(.51+wind))
    c=mix(c,'6a2e3b',ramp(.61,.74,grit)*.58)
    c=mix(c,'ffde93',ramp(.39,.23,grit)*.37)
    c=mix(c,'48253a',ramp(-1.57,-.79,y)*.38)
    return end(c,True)


def matte(name,col,lit=True):
    begin(name)
    return end(col,lit)

def antlions(col,arm):
    shell=[matte('Quitina • '+h,h) for h in ['342239','834034','e08848','ffca73','231a31','bc5b39']]
    grains=[matte('Salto • '+h,h,False) for h in ['ffd58b','ad4632','ee9851']]
    for j,(cx,cy,r,f) in enumerate(PITS):
        side='LR'[j]
        v=[];faces=[];indices=[];jaw=[]
        def vert(p,offset=0):
            v.append(p);jaw.append(offset)
            return len(v)-1
        def face(i,c):
            faces.append(i);indices.append(c)
        def head():
            for n,(w,l,z,y) in enumerate([(.149,.158,-11.996,-.032),(.20,.127,-11.924,-.012),(.167,.114,-11.874,.014),(.090,.072,-11.846,.017)]):
                for i in range(8):
                    a=i*tau/8
                    idx=vert((w*cos(a),l*sin(a)+y,z+.012*sin(a)*min(n,1)-(.014 if n>1 and i in (2,6) else 0)))
                    if n:
                        k=n*8+(i+1)%8
                        matid=[[0]*8,[1,0,0,1,0,1,1,0],[5,1,1,5,5,2,2,5]][n-1][i]
                        face([idx-8,k-8,k,idx],matid)
            face(list(range(24,32)),5)
        head()
        for sign in [-1,1]:
            # Curved paired jaws. A hooked tip travels inward at the end of the strike.
            for n,(x,y,z,w) in enumerate([(.119,.049,-11.911,.059),(.195,.135,-11.837,.053),(.204,.202,-11.767,.037),(.156,.238,-11.722,.028),(.062,.21,-11.708,.002)]):
                for i,(dx,dy,dz) in enumerate([(1,0,0),(-.64,-.74,-.42),(-.3,.54,.65)]):
                    idx=vert((sign*(x+w*dx),y+dy*w,z+dz*w),sign*n*.011)
                if n:
                    for a in range(3):
                        i=idx-2+a;l=idx-2+(a+1)%3
                        face([i-3,l-3,l,i],[4,1 if n>=3 else 0,2 if n>=3 else 5][a])
            # Serrations and paired dark ocelli.
            for i in range(2):
                a=vert((sign*.185,.135+.056*i,-11.834+.051*i),sign*.015)
                vert((sign*.104,.162+.04*i,-11.801+.055*i),sign*.015)
                vert((sign*.181,.163+.053*i,-11.788+.04*i),sign*.015)
                face([a,a+1,a+2],4)
            for q,w,zz,material in [(0,.044,-11.88,4),(-.008,.016,-11.849,3)]:
                a=vert((sign*.135+q,-.063,zz+w*.94))
                for i in range(4):
                    b=i*tau/4
                    vert((sign*.135+w*cos(b)+q,-.063+w*sin(b),zz))
                for i in range(4):face([a,a+1+i,a+1+(i+1)%4],material)
        v=np.asarray(v);jaw=np.asarray(jaw)
        def strike(t):
            p=v.copy()
            p[:,0]+=cx-jaw*bell(t,tau*(f+3)/120,.18)
            p[:,1]+=cy-.067
            p[:,2]-=np.maximum(0,p[:,2]+11.951)*(.91*(1-shot(t,f)))
            return p
        ob=mesh(col,'Formiga-leão • '+side,strike(0),faces)
        for m in shell:ob.data.materials.append(m)
        for p,i in zip(ob.data.polygons,indices):p.material_index=i
        for p in list(ob.data.polygons)[:24]:p.use_smooth=True
        morph(ob,strike)
        bind(ob,arm,{'Antlion.'+side:np.ones(len(v))})
        ob['pit_center']=cy
        rng=random.Random(94+j)
        # Each grain is thrown from the head in a short arc, then tumbles towards the funnel.
        rays=[(rng.uniform(-1.45,1.45),rng.uniform(-.46,1.12),rng.uniform(-3,4),rng.uniform(9,16),rng.uniform(.007,.022),rng.uniform(.08,.25)) for i in range(41)]
        def scatter(t):
            pts=[]
            for i,(dx,dy,lag,dur,w,apex) in enumerate(rays):
                u=np.clip((clock_delta(t,f)+3-lag)/dur,0,1)
                x=cx+dx*u;y=cy+dy*u
                z=-11.974+(.464-apex*.39)*4*u*(1-u)
                if clock_delta(t,f)>25:
                    x=cx+(x-cx)*falling(51,25,clock_delta(t,f))
                    y=cy+(y-cy)*falling(51,25,clock_delta(t,f))
                    u*=falling(51,25,clock_delta(t,f))
                a=u*11+i
                for b in [a,a+2.09,a+4.19]:
                    pts.append((x+w*cos(b)*1.2,y+w*.54*sin(b),z+w*sin(b)))
            return pts
        ob=mesh(col,'Arremesso • '+side,scatter(0),[(i,i+1,i+2) for i in range(0,len(rays)*3,3)])
        for m in grains:ob.data.materials.append(m)
        for p in ob.data.polygons:p.material_index=rng.randrange(3)
        morph(ob,scatter,step=1)

def duat():
    begin('Duat • fluxos de vidro vulcânico')
    t,x,y,h,nx,ny,nz=surface()
    # The long line of each vein is pinched at different times along its length.
    grain=noise(x,y,h,22,2)
    fog=noise(.7*x,2*y,.27*sine(t*2)+h,2.32,3)
    a=sine(t+.54*sine(t-.82)+.24*sine(3*t))
    b=sine(2*t+3.4+.56*sine(2*t+2.58)+.24*sine(3*t-.7))
    c=sine(3*t+1.3+.56*sine(3*t+.48)+.24*sine(3*t-1.4))
    X=x+.232*sine(2.35*y+1.34*x+.73*b)+.154*a+.094*h
    Y=y+.261*sine(2.13*X+.74*a)+.104*sine(3.04*x+.62*c)+.19*h
    w=1.06*sine(1.7*X+Y+.68*b)+.53*c
    p=2.73*X-3.63*Y+w+h*1.9+.24*sine(6.7*Y+1.88*X-a)
    flow=p+.43*sine(p+.38*b)+.34*sine(4.2*X+3.3*Y+.67*c)+.09*(fog-.5)
    shape=.44*sine(flow)+1.4*(h+.2)-.45*nx-.51*ny
    inked=mix('130f2b','201735',ramp(-.68,-.15,shape))
    inked=mix(inked,'48224e',ramp(-.21,.24,shape))
    inked=mix(inked,'382e63',ramp(.22,.55,shape))
    inked=mix(inked,'644479',ramp(.47,.84,shape))
    wave=sine(.91*x-1.81*y+t+.75*sine(3*x-t*2))
    stripe=flow*1.5+.47*wave
    # Nested laminae. Narrow boundaries separate broad dark hollows.
    inked=mix(inked,'190f2b',line(sine(stripe+.58),.13,.24)*.82)
    inked=mix(inked,'b3689d',line(sine(stripe+.93),.01,.17)*ramp(-.49,.89,wave)*.64)
    inked=mix(inked,'8072b2',line(sine(stripe+.17),.014,.16)*ramp(.8,-.81,wave)*.73)
    pinch=sine(3.08*Y+2.8*X-2*t+.47*sine(x*4+t))
    fork=flow+.45*pinch
    cool=ramp(-.83,.58,pinch)
    inked=mix(inked,'164553',line(sine(fork),.17,.23)*cool)
    inked=mix(inked,'5bceb9',line(sine(fork),.022,.127)*cool)
    inked=mix(inked,'99e3ce',line(sine(fork-.32-.25*pinch),.008,.085)*cool*.63)
    split=flow+.63-.64*wave+.315*sine(flow*2+Y*.74+b)
    inked=mix(inked,'cf9762',line(sine(split),.017,.137)*ramp(.54,-.77,pinch))
    inked=mix(inked,'ffe19a',line(sine(split+.066),.005,.077)*ramp(-.31,-.85,pinch))
    # Fine branching veins open in the valleys of the pulse.
    split2=split+.18+.58*sine(2.1*X-1.71*Y+.92*c)+.114*sine(6.7*x+8.2*y+2*t)
    wisps=line(sine(split2),.019,.084)*ramp(.18,-.88,pinch)*ramp(-.17,.93,wave)
    inked=mix(inked,'e3ae78',wisps*.78)
    tension=flow-.28*wave+.29*sine(3.24*X+Y-2*t)
    inked=mix(inked,'6cb7b7',line(sine(tension),.006,.118)*cool*ramp(.46,-.67,wave)*.78)
    # Opaque bands hug the seam and fade out over the front folds.
    rim=y+1.27+.067*sine(x*3.96+.41*a)+.23*(fog-.5)
    inked=mix(inked,'84729c',ramp(-.28,.18,rim)*(.55+fog*.39))
    inked=mix(inked,'524775',ramp(.09,.23,rim+.033*sine(4*x-t*2))*.77)
    inked=mix(inked,'b497c1',line(rim-.12,.004,.093)*.34)
    inked=mix(inked,'281938',ramp(-1.01,-.7,y)*.75)
    return end(ink(inked,grain),True)

def make():
    scenes=session()
    for s in scenes:
        k=int(s.name[:2])
        col=activate(s,k)
        arm,pts=rig_and_lens(s,k)
        ground(k,col,arm,pts)
        if k==4:antlions(col,arm)
        s.frame_set(0)
        print(s.name,sum(len(o.data.loop_triangles) for o in col.objects))
    B.context.window.scene=scenes[0]
    B.ops.outliner.orphans_purge(do_recursive=True)
    pref=B.context.preferences.filepaths
    prev=pref.save_version
    try:
        pref.save_version=0
        B.ops.wm.save_as_mainfile(filepath=str(dest),compress=True)
    finally:pref.save_version=prev
if __name__=='__main__':make()

