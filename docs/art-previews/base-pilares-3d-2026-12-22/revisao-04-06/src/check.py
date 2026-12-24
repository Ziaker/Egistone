import bpy as B
import numpy as np
from pathlib import Path
import json
root=Path(B.data.filepath).parent
results=[]
for s in sorted(B.data.scenes,key=lambda s:s.name):
    k=int(s.name[:2])
    B.context.window.scene=s
    obs=list(B.data.collections[s.name].objects)
    tris=sum(len(o.data.loop_triangles) for o in obs)
    count=sum(len(o.data.vertices) for o in obs)
    assert tris<=3000
    samples=[];midmax=-100;sidemax=-100;dev=0;minz=100
    for i in range(121):
        s.frame_set(i)
        dg=B.context.evaluated_depsgraph_get()
        pose=[]
        for ob in obs:
            m=ob.evaluated_get(dg).data
            v=np.empty(len(m.vertices)*3,'f');m.vertices.foreach_get('co',v)
            v=v.reshape(-1,3);x,y,z=v.T
            assert x.min()>=-2.00001 and x.max()<=8.00001 and y.min()>=-6.50001 and y.max()<=1.50001
            if 'seam_count' in ob:
                a=v[:ob['seam_count']]
                seam=a[(a[:,0]>=0)&(a[:,0]<=6)&(a[:,1]>=-.98-1e-5)&(a[:,1]<=-.3)]
                assert len(seam)>0
                dev=max(dev,float(abs(seam[:,2]+11.5).max()))
                assert dev<=.00001,(s.name,i,dev)
                # Apply _extend_sand for vertical 720 x 1600, no insets.
                ey=-1.6; need=1600+60-160-210+ey*80
                reach=30.4-(-11.6-ey)*-1*80*30/need
                ys=np.unique(np.round(a[:,1],4))
                yt=np.where(ys< -1.5,-1.5+(ys+1.5)*(reach-1.5)/5,ys)
                assert np.all(np.diff(yt)>0) and yt.min()<=-reach+.001
            if 'Lótus •' in ob.name: assert np.all((x<0)|(x>6))
            zone=(x>=0)&(x<=6)
            if zone.any():midmax=max(midmax,float(z[zone].max()))
            sidemax=max(sidemax,float(z.max()));minz=min(minz,float(z.min()))
            pose.append(v)
        assert sidemax<=-11.33+1e-5 and midmax<=-11.5+1e-5 and minz>=-12.01-1e-5,(s.name,i,sidemax,midmax,minz)
        samples.append(np.concatenate(pose))
    a=np.stack(samples)
    err=float(np.abs(a[0]-a[120]).max())
    assert err<.00001
    steps=np.max(abs(np.diff(a,axis=0)),axis=(1,2))
    assert float(steps.min())>.000001
    report=dict(name=s.name,vertices=count,triangles=tris,frames=121,seamError=dev,maxBoard=midmax,maxSide=sidemax,low=minz,stretch=float(reach),loopError=err,travel=float(np.ptp(a[:,:,2],axis=0).max()),stepMax=float(steps.max()),stepSeam=float(steps[-1]))
    print(report,flush=True);results.append(report)
    s.frame_set(60)
    for ob in obs:
        for data in [ob.data.vertices]+[key.data for key in ob.data.shape_keys.key_blocks] if ob.data.shape_keys else [ob.data.vertices]:
            for pt in data:
                if 'pit_center' in ob:pt.co.y+=(ob['pit_center']+1.5)*((reach-1.5)/5-1)
                elif pt.co.y < -1.5:pt.co.y=-1.5+(pt.co.y+1.5)*(reach-1.5)/5
    s.render.resolution_y=1600
    s.camera.data.shift_y=-( (800-370)/80-1.6)/9
    s.render.use_border=True;s.render.use_crop_to_border=True;s.render.border_max_y=360/1600
    s.render.filepath=str(root/'media'/f'{k}-tall.png')
    B.ops.render.render(write_still=True,scene=s.name)
(root/'geometry.json').write_text(json.dumps(results,ensure_ascii=False,indent=2),encoding='utf8')
