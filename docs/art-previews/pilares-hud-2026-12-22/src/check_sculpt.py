import bpy as B
from mathutils.bvhtree import BVHTree
D=B.data
dg=B.context.evaluated_depsgraph_get()
for group in D.collections:
    obs=[o for o in group.objects if o.type=='MESH']
    if len(obs)<2:continue
    trees={o:BVHTree.FromObject(o,dg) for o in obs}
    parts=[]
    todo=set(obs)
    while todo:
        stack=[todo.pop()];part=stack.copy()
        while stack:
            a=stack.pop()
            for b in list(todo):
                if trees[a].overlap(trees[b]):
                    stack.append(b);part.append(b);todo.remove(b)
        parts.append(part)
    print(group.name,'connected',[(len(p),[o.name.split(' • ')[1] for o in p[:4]]) for p in parts],flush=True)

