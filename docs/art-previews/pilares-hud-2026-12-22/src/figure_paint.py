"""Pigment & carved strokes on the reliefs. Per-texel coordinates are on the actual sculptures."""
import numpy as np


def pigments(v,name):
    from paint import sm, rgb, INK
    frog=name=='nilometro'
    # Only evaluate inside the niches, in local object coordinates.
    roi=slice(None) if v.h < 1100 else slice(int(10.9*300),int(13.2*300))
    x=v.u[roi]; u=np.abs(x); d=v.d[roi]; z=v.z[roi]+(11.13 if frog else 11.11)
    col=v.col[roi]; ink=v.ink[roi]; gold=v.gold[roi]; rel=v.rel[roi]; fx=v.fx[roi]
    def m(*names):
        return np.isin(v.id[roi],[v.ids[n] for n in names if n in v.ids])
    def color(mask,hex,amount=1):
        t=(mask*amount)[...,None]
        col[:]+=t*(rgb(hex)-col)
    def line(mask,s=1):
        np.maximum(ink,mask*s,out=ink)
    def oval(x,z,w,h):
        return sm(1.13,.86,(x/w)**2+(z/h)**2)
    def vein(offset,half):
        return sm(half+.004,half-.004,np.abs(offset))
    def wash(mask,dark,pale):
        color(mask,dark)
        tint=.55+.16*np.sin(x*14+z*6)+.14*np.cos(z*16-x*8)+.1*np.sin(x*25+z*21)
        color(mask,pale,tint)
    if frog:
        lime=m('heqet_lima'); throat=m('heqet_creme'); jade=m('ra')
        wash(jade,'167569','5bb889')
        wash(lime,'77b974','c7d779')
        wash(throat,'ccbe80','fbecad')
        color(throat,'fffbd2',.31*sm(.27,.04,u))
        # Irregular leopard markings echo the lacunae in green faience.
        for a,b,w,h in [(.42,.44,.038,.056),(.466,.545,.037,.037),(.35,.317,.025,.041),
                        (.282,.554,.018,.032),(.508,.369,.019,.026),(.377,.551,.019,.021),
                        (.304,.27,.014,.029),(.273,.179,.016,.026),(.365,.914,.022,.018),
                        (.139,1.066,.015,.012),(.045,1.105,.017,.015),(.296,.955,.015,.011),
                        (.324,1.211,.02,.014),(.225,1.248,.022,.016),(.531,.447,.016,.029)]:
            color(jade*oval(u-a,z-b,w,h),'114848',.74)
            color(jade*oval(u-a,z-b+.008,.6*w,.6*h),'268274',.7)
        lip=.852+.044*(u/.335)**2.25
        line(vein(z-lip,.012)*(u<.369)*(d>.72)*(jade|lime),.9)
        color((jade|lime)*vein(z-lip+.019,.011)*(d>.76),'d6dd92',.87)
        # The pale vocal sac is incised with two fine folds at its root.
        for j in (0,1):
            color(throat*vein(z-.565-.048*j-.103*(u/.224)**2,.007)*(u<.19),'9f915d',.54)
        color(m('heqet_escuro'),'183337')
        eyes=m('heqet_iris')
        ex=u-.259;ez=z-1.115
        color(eyes,'112e34')
        iris=oval(ex,ez,.089,.084)*eyes
        color(iris,'db852d')
        color(iris,'ffda57',sm(.071,-.032,ez))
        color(iris*vein(np.hypot(ex,ez)-.079,.008),'ffee9e')
        gold[eyes]=iris[eyes]*.38
        pupil=oval(ex,ez,.071,.029)*eyes
        color(pupil,'1b192c')
        gold[pupil>.5]=0
        color(oval(ex+np.sign(x)*.027,ez-.028,.017,.016)*eyes,'fff8d5')
        color(oval(ex-np.sign(x)*.042,ez+.019,.007,.006)*eyes,'fef5cd')
    else:
        cream=m('leao_marfin'); face=m('leao_calcita'); terra=m('leao_terra')
        wash(cream,'e1b57b','fff2c7')
        wash(face,'cb834e','f4c985')
        wash(terra,'603439','a54931')
        for typ,a,b in [('leao_sombra','582534','8e4231'),('leao_ocre','934126','d38436'),
                        ('leao_cobre','78352c','bc5d30'),('leao_mel','ab5024','e59539')]:
            k=m(typ)
            wash(k,a,b)
            color(k,'f7bc60',.30*sm(-.12,.85,v.n[roi,:,2]))
        chin=cream*(z<.855)*(z>.525)*(d>.866)
        mouth=.718-.038*np.sin(np.clip(u/.192,0,1)*np.pi)+.017*(u/.194)**3
        line(chin*vein(z-mouth,.012)*(u<.20),.93)
        line(chin*vein(u,.008)*(z<.813)*(z>.702),.9)
        for a,b in [(.077,.753),(.118,.769),(.158,.786),(.106,.729),(.151,.747)]:
            line(chin*oval(u-a,z-b,.009,.008),.83)
        nose=terra*(z<1)
        color(nose,'3d2030')
        color(nose*(z>.86),'854239',.85)
        line(nose*oval(u-.07,z-.845,.028,.013))
        color(terra*(z>1.11),'7f382b',.85)
        for j in [0,.032]:
            color(face*vein(z-1.254-j-.048*np.sin(u*17),.006)*(u<.142),'96522e',.46)
        # Inset, upturned amber eyes and kohl on the carved eye socket.
        x0=u-.148
        q=z-1.048-x0*.228
        mask=(m('leao_iris')|face|cream)&(d>.792)&(z>.861)
        rim=np.maximum(0,1-(x0/.098)**2)
        line(mask*(np.abs(q)<(.041*rim+.011))*(np.abs(x0)<.102),1)
        lens=(np.abs(q)<.033*rim)*(np.abs(x0)<.095)*mask
        ink[lens]=0
        color(lens,'f5bb45')
        color(lens*oval(x0,q,.027,.035),'25192d')
        color(lens*oval(x0+.01*np.sign(x),q-.014,.01,.01),'fff9d9')
        line(mask*vein(u-.063-(1.019-z)*.16,.009)*(z<1.043)*(z>.923),.86)
        line(mask*vein(q-.005,.011)*(u>.226)*(u<.268),.94)
        for a in [.156,.231,.306]:
            line(cream*vein(u-a,.007)*(z<.127)*(d>1.043),.71)

