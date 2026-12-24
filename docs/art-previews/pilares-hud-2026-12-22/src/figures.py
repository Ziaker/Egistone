"""Hand-shaped pediment figures for the two existing HUD pillars. Units and axes follow kit.py.
Each section and each stroke is in local sculpt coordinates. Forward = positive depth here.
No downloaded meshes, generation service or external textures.
"""
import math
import kit
from kit import Clay, bmesh, sin, cos, pi, tau
from mathutils import Vector, Matrix


class FastClay(Clay):
    """Stamp cached ellipsoids without reprocessing all earlier stamps on every toe."""
    _cache={}
    def stamp(self,centre,axes,rot=None,n=16):
        if n not in self._cache:
            src=bmesh.new()
            bmesh.ops.create_uvsphere(src,u_segments=n,v_segments=n//2,radius=1)
            src.verts.index_update()
            self._cache[n]=([v.co.copy() for v in src.verts],[[v.index for v in p.verts] for p in src.faces])
            src.free()
        co,faces=self._cache[n]
        M=Matrix.Translation(centre) @ (Matrix.Rotation(rot[1],4,rot[0]) if rot else Matrix.Identity(4)) @ Matrix.Diagonal((*axes,1))
        pts=[self.bm.verts.new(M@p) for p in co]
        for f in faces:self.bm.faces.new([pts[j] for j in f])
        return self
    def ball(self,u,y,z,a,b,c,rot=None):
        return self.stamp((u,y,z),(a,b,c),rot,n=24)
    def limb(self,p,q,r0,r1,n=9):
        a,b=Vector(p),Vector(q)
        for i in range(n):
            f=i/(n-1)
            self.stamp(a.lerp(b,f),(r0+(r1-r0)*f,)*3)
        return self


def curve(points, samples):
    pts = [Vector(p) for p in points]
    result = []
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        d1 = (b - pts[max(i-1, 0)])*.5
        d2 = (pts[min(len(pts)-1, i+2)] - a)*.5
        for j in range(samples):
            t = j / samples
            result.append(a.lerp(b, t*t*(3-2*t)) + (d1*(1-t)-d2*t)*t*(1-t))
    return result+[pts[-1]]


def solid(rows, mat, name):
    bm=bmesh.new()
    rings=[[bm.verts.new(p) for p in row] for row in rows]
    bm.faces.new(rings[0][::-1])
    for a,b in zip(rings,rings[1:]):
        for i in range(len(a)):
            bm.faces.new([a[i-1],a[i],b[i],b[i-1]])
    bm.faces.new(rings[-1])
    return kit.from_bm(bm,name,mat,sharp=56)


class Carver:
    def __init__(self, label, z):
        self.label=label
        self.z=z
    def stroke(self,name,mat,points,sign=1,thick=.72,steps=3,n=12,crease=0):
        # Tapered stroke, cross sections normal to the centre line as seen from the front.
        spline=curve(points,steps)
        rings=[]
        for i,(x,z,y,r) in enumerate(spline):
            u,v,_,_=spline[min(i+1,len(spline)-1)]-spline[max(0,i-1)]
            k=math.hypot(u,v)
            u,v=u/k,v/k
            ring=[]
            for j in range(n):
                a=tau*j/n
                w=cos(a)*max(.001,r)
                # The narrow furrow cut in a lock runs down its face.
                d=sin(a)*max(.001,r)*thick*(1-crease*math.exp(-((cos(a)-.13)/.17)**2))
                ring.append((sign*(x-v*w),-y-d,self.z+z+u*w))
            rings.append(ring)
        return solid(rings,mat,self.label+' • '+name)
    def section(self,name,mat,rows,n=32):
        # Horizontal sections (height, forward offset, half width, half depth).
        rings=[]
        for z,y,w,r in curve(rows,3):
            rings.append([(w*sin(tau*i/n),-y-r*cos(tau*i/n),self.z+z) for i in range(n)])
        return solid(rings,mat,self.label+' • '+name)
    def oval(self,name,mat,x,y,z,w,d,h,angle=0,n=16):
        rows=[]
        for i in range(11):
            a=pi*(i/10-.5)*.988
            loop=[]
            for j in range(n):
                u=w*cos(a)*cos(tau*j/n); v=h*sin(a)
                loop.append((x+u*cos(angle)-v*sin(angle),-y-d*cos(a)*sin(tau*j/n),self.z+z+u*sin(angle)+v*cos(angle)))
            rows.append(loop)
        return solid(rows,mat,self.label+' • '+name)


def frog(z):
    f=Carver('Heqet',z)
    # Deeply flexed rear limbs, shoulder girdle, elbows outside the wrists.
    c=FastClay()
    c.ball(0,-.437,z+.466,.328,.285,.394,rot=('X',.32))
    c.ball(0,-.541,z+.636,.335,.252,.246)
    c.pair(.379,-.402,z+.348,.177,.227,.295,rot=('Y',.318))
    c.limbs((.458,-.478,z+.407),(.353,-.32,z+.128),.105,.082)
    c.limbs((.395,-.368,z+.112),(.447,-.712,z+.075),.092,.067)
    c.limbs((.229,-.633,z+.64),(.365,-.643,z+.359),.117,.087)
    c.limbs((.367,-.653,z+.366),(.251,-.868,z+.103),.091,.061)
    c.pair(.246,-.888,z+.075,.098,.09,.051)
    c.pair(.457,-.697,z+.067,.086,.096,.044)
    for i in range(4):
        u=.247+(i-1.5)*.044
        x=.247+(i-1.5)*.096
        d=[1.001,1.061,1.049,.997][i]
        c.limbs((u,-.9,z+.072),(x,-d,z+.044),.028,.016,7)
        c.pair(x,-d,z+.042,.026,.031,.020)
    for j in range(3):
        x=.427+.066*j
        c.limbs((.422+.021*j,-.69,z+.074),(x,-.851+.028*j,z+.041),.035,.018,6)
        c.pair(x,-.851+.028*j,z+.04,.028,.045,.019)
    c.done('ra','Heqet • membros e dedos',voxel=.009,smooth=4)
    f.section('peito','heqet_creme',[(.154,.571,.04,.053),(.225,.614,.155,.107),(.42,.63,.209,.135),(.591,.654,.193,.138),(.699,.685,.09,.07)])
    f.section('garganta','heqet_creme',[(.5,.664,.082,.057),(.573,.696,.201,.154),(.716,.675,.281,.207),(.817,.659,.331,.209),(.884,.633,.258,.146)])
    f.section('mandíbula','heqet_lima',[(.742,.69,.199,.162),(.788,.718,.329,.198),(.827,.727,.373,.219),(.861,.727,.374,.22),(.902,.694,.294,.171)])
    # Low, wide wedge; the mouth follows the overhanging edge of the upper jaw.
    f.section('crânio','ra',[(.849,.716,.345,.213),(.88,.733,.395,.241),(.973,.707,.409,.268),(1.067,.655,.356,.23),(1.127,.566,.266,.152),(1.156,.516,.105,.091)])
    for s in (-1,1):
        f.oval('arcada','ra',s*.256,.638,1.116,.151,.186,.178,-s*.08)
        f.oval('olho','heqet_iris',s*.259,.787,1.115,.109,.089,.108,0,24)
        f.stroke('pálpebra','heqet_lima',[(.144,1.07,.792,.009),(.195,1.015,.81,.018),(.286,.997,.808,.021),(.355,1.036,.788,.019),(.39,1.12,.714,.006)],s)
        f.stroke('sobrancelha','ra',[(.082,1.074,.883,.012),(.144,1.189,.817,.03),(.23,1.25,.745,.04),(.335,1.228,.728,.037),(.406,1.112,.635,.011)],s)
        f.oval('narina','heqet_escuro',.088*s,.966,.987,.019,.012,.013,.48*s,12)
        f.stroke('dobra do flanco','heqet_lima',[(.314,.598,.409,.008),(.434,.602,.526,.018),(.514,.498,.574,.017),(.526,.353,.608,.008)],s)
        f.stroke('tendão','heqet_lima',[(.327,.416,.724,.008),(.334,.334,.75,.016),(.306,.265,.812,.012),(.266,.154,.866,.004)],s)
        f.stroke('maxilar','heqet_creme',[(.019,.837,.938,.012),(.179,.845,.913,.017),(.298,.873,.863,.021),(.385,.932,.788,.014)],s)


def lion(z):
    l=Carver('Leão',z)
    c=FastClay()
    c.ball(0,-.375,z+.444,.408,.35,.361)
    c.pair(.373,-.334,z+.27,.178,.214,.246,rot=('Y',-.21))
    c.pair(.264,-.561,z+.392,.151,.188,.268,rot=('Y',-.24))
    c.limbs((.274,-.53,z+.329),(.262,-.681,z+.172),.146,.111)
    c.limbs((.26,-.681,z+.177),(.235,-.953,z+.124),.123,.109)
    c.pair(.234,-.985,z+.127,.156,.153,.112,rot=('Y',.06))
    for j in range(4):
        u=.231+(j-1.5)*.077
        y=-1.092+.028*abs(j-1.5)
        c.limbs((u,-1.02,z+.115),(u+(j-1.5)*.005,y,z+.085),.052,.046,4)
        c.pair(u+(j-1.5)*.007,y,z+.081,.047,.078,.064)
    c.done('leao_marfin','Leão • peito e patas',voxel=.009,smooth=4)
    # The dark underlayer remains visible in the spaces between cut locks.
    l.section('juba','leao_sombra',[(.252,.476,.191,.123),(.456,.536,.366,.224),(.79,.505,.49,.279),(1.11,.48,.507,.253),(1.344,.438,.43,.22),(1.46,.439,.215,.139),(1.49,.415,.035,.033)])
    for s in (-1,1):
        locks=[
          [(.075,1.421,.518,.04),(.31,1.39,.512,.098),(.461,1.235,.449,.098),(.55,1.074,.408,.011)],
          [(.344,1.292,.567,.056),(.462,1.087,.541,.136),(.498,.91,.474,.086),(.596,.819,.438,.003)],
          [(.328,1.04,.643,.077),(.449,.916,.593,.127),(.51,.711,.544,.079),(.565,.633,.514,.006)],
          [(.35,.916,.675,.073),(.435,.747,.639,.11),(.429,.589,.584,.07),(.5,.469,.514,.006)],
          [(.296,.812,.715,.069),(.351,.662,.672,.11),(.363,.488,.633,.076),(.394,.357,.58,.004)],
          [(.232,.74,.752,.065),(.265,.57,.754,.098),(.246,.443,.69,.071),(.272,.311,.628,.005)],
          [(.105,.682,.787,.074),(.166,.521,.761,.089),(.136,.379,.754,.073),(.165,.259,.672,.004)],
          [(.25,1.359,.635,.029),(.348,1.216,.682,.088),(.365,1.046,.738,.075),(.42,.955,.692,.003)],
          [(.31,1.035,.736,.052),(.333,.891,.784,.08),(.363,.752,.736,.041),(.416,.682,.657,.003)],
          [(.037,1.36,.662,.032),(.155,1.429,.6,.092),(.292,1.417,.543,.066),(.38,1.371,.547,.003)]]
        for j,path in enumerate(locks):
            l.stroke('mecha %02d'%j,['leao_mel','leao_ocre','leao_cobre'][j%3],path,s,.97,4,20,.28)
        l.oval('orelha','leao_mel',s*.344,.615,1.299,.133,.096,.144,-s*.38,20)
        l.oval('concha','leao_terra',s*.356,.697,1.305,.087,.031,.098,-s*.41,16)
        l.stroke('borda auricular','leao_marfin',[(.283,1.319,.715,.006),(.314,1.377,.714,.028),(.39,1.389,.687,.025),(.447,1.319,.673,.022),(.436,1.24,.641,.005)],s)
    l.stroke('topete','leao_mel',[(-.163,1.438,.596,.008),(-.059,1.49,.592,.051),(.036,1.462,.65,.074),(.09,1.35,.681,.01)],1,1,4,20,.22)
    l.stroke('barba','leao_mel',[(0,.643,.738,.038),(0,.491,.776,.115),(0,.311,.747,.061),(0,.2,.672,.004)],1,.94,4,20,.2)
    l.section('crânio','leao_calcita',[(.623,.69,.131,.101),(.779,.713,.251,.175),(.95,.717,.304,.202),(1.141,.697,.301,.21),(1.28,.638,.265,.19),(1.374,.608,.163,.127),(1.396,.595,.032,.043)])
    l.section('queixo','leao_marfin',[(.536,.794,.048,.067),(.598,.842,.135,.112),(.685,.854,.163,.128),(.754,.831,.14,.126)])
    l.section('ponte nasal','leao_calcita',[(.791,.953,.098,.083),(.885,.938,.108,.108),(1.01,.899,.068,.086),(1.161,.836,.106,.068),(1.232,.791,.152,.041)])
    for s in (-1,1):
        l.oval('maçã','leao_calcita',s*.199,.794,.915,.118,.117,.139,-s*.42)
        l.stroke('arcada','leao_calcita',[(.019,1.085,.896,.023),(.091,1.106,.918,.047),(.176,1.145,.878,.05),(.233,1.16,.831,.037),(.281,1.126,.782,.008)],s,1.02)
        l.stroke('pálpebra','leao_marfin',[(.071,1.026,.929,.008),(.136,.98,.932,.025),(.215,1.012,.889,.019),(.26,1.074,.84,.005)],s)
        l.oval('olho','leao_iris',s*.147,.902,1.049,.083,.034,.047,s*.245,20)
        l.oval('bigode','leao_marfin',s*.103,.951,.791,.126,.113,.106,s*.075,24)
    l.section('trufa','leao_terra',[(.777,1.039,.012,.019),(.814,1.046,.061,.037),(.859,1.033,.118,.051),(.891,1.015,.084,.044),(.899,1.001,.041,.028)],22)

