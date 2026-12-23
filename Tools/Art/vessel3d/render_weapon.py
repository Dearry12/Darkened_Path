import sys,json,os
from render_setup import *
from bpy_extras.object_utils import world_to_camera_view as w2c
W=sys.argv[1]; ONLY=sys.argv[2:] ; SZ=448; ORTHO=3.1; CZ=1.05
s=setup(size=SZ,ortho=ORTHO,cz=CZ,samples=16); s.render.threads_mode='FIXED'; s.render.threads=2
ATT={'greatsword':'greatsword','staff':'staff_cast','scythe':'scythe','daggers':'dagger'}[W]
OBJ={'greatsword':'Vessel_Greatsword','staff':'Vessel_Staff','scythe':'Vessel_Scythe','daggers':'Vessel_Dagger_R'}[W]
ULT={'greatsword':'jump_attack','scythe':'spin_attack','daggers':'spin_attack'}.get(W)
# clip: (action, step in source frames @30, loop)
C={'idle':('idle',5,True),'walk':('walk',2,True),'run':('run',19/10,True),'attack':(ATT,1.5 if W=='daggers' else 2,False),
   'pulse':('cast',3,False),'hit':('hit_reaction',2,False),'death':('death',3,False)}
if ULT: C['ultimate']=(ULT,2,False)
rig=bpy.data.objects['Vessel_Rig']; pb=rig.pose.bones; ob=bpy.data.objects[OBJ]
ARMS=[b.name for b in pb if any(k in b.name for k in('Arm','Hand','Finger','Thumb','Weapon'))]
weapon(W)
# idle: arms take the ready pose of the weapon's own attack, so idle flows into attack
action('hit_reaction' if W in('scythe','daggers') else ATT); s.frame_set(0); ready={n:pb[n].matrix_basis.copy() for n in ARMS}
ia=bpy.data.actions['idle'].copy(); ia.name='idle_ready'
for l in ia.layers:
    for st in l.strips:
        for cb in st.channelbags:
            for fc in list(cb.fcurves):
                if any(fc.data_path.startswith(f'pose.bones["{n}"]') for n in ARMS): cb.fcurves.remove(fc)
def proj(v):
    c=w2c(s,s.camera,v); return [round(c.x,4),round(c.y,4)]
# weapon tip in object space: farthest vertex from the grip bone
action(ATT); s.frame_set(0)
b='RightWeapon'; g=rig.matrix_world@pb[b].matrix.translation
tip=max((v.co for v in ob.data.vertices),key=lambda c:(ob.matrix_world@c-g).length).copy()
out=WORK+f'/out/{W}'; meta={}
for clip,(a,step,loop) in C.items():
    if ONLY and clip not in ONLY: continue
    n0,n1=bpy.data.actions[a].frame_range; L=n1-n0
    fr=[n0+i*step for i in range(int(round(L/step)) if loop else int(L//step)+1)]
    if a=='idle':
        action('idle_ready')
        for n,m in ready.items(): pb[n].matrix_basis=m
    else: action(a)
    os.makedirs(f'{out}/{clip}',exist_ok=True); T=[];LN=[]
    for i,f in enumerate(fr):
        shot(f'{out}/{clip}/{i:02d}.png',f)
        T.append(proj(ob.matrix_world@tip)); LN.append(proj(rig.matrix_world@pb['Lantern'].tail))
    meta[clip]=dict(frames=len(fr),fps=round(30/step,2),loop=loop,source=a,weaponTip=T,lantern=LN)
meta['_feet']=proj(Vector((0,0,0)))
json.dump(meta,open(f'{out}/meta{"_".join([""]+ONLY)}.json','w'))
