import bpy as B, sys,time,pathlib,os
out=pathlib.Path(B.data.filepath).parent/'media'
args=sys.argv[sys.argv.index('--')+1:]
mode=args[0];start=time.time()
for i in args[1] if len(args)>1 else '46':
    scene=list(sorted(B.data.scenes,key=lambda s:s.name))['46'.index(i)]
    B.context.window.scene=scene
    r=scene.render
    def shoot(f,tag):
        scene.frame_set(f)
        r.filepath=str(out/(i+'-'+tag+'.png'))
        B.ops.render.render(write_still=True,scene=scene.name)
        print('SHOT',i,tag,round(time.time()-start,2),flush=True)
    if mode=='test':
        r.resolution_percentage=75
        shoot(0,'test')
        scene.camera=B.data.objects['Junção'];r.resolution_x=1040;r.resolution_y=585
        shoot(31 if i=='4' else 30,'near')
    if mode in ('video','bench','final'):
        r.use_border=True;r.use_crop_to_border=True;r.border_min_y=0;r.border_max_y=160/1280
        for f in range(6 if mode=='bench' else 120):
            shoot(f,'final%03d'%f)
    if mode in ('stills','final'):
        r.use_border=False;r.use_crop_to_border=False
        for f in [0,60,120]:
            shoot(f,'f%03d'%f)
        scene.camera=B.data.objects['Junção'];r.resolution_x=1280;r.resolution_y=720
        scene.cycles.samples=8
        shoot(31 if i=='4' else 30,'close')

