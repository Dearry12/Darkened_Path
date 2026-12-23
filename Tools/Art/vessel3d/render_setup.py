import bpy,math,sys,os
from mathutils import Vector
# Run from this folder. Frames go to ./work (delete it any time).
HERE=os.path.dirname(os.path.abspath(__file__)); WORK=HERE+'/work'
SRC=os.path.join(HERE,'..','..','..','Assets3D','vessel_rigged_weapons.blend')
WEP={'greatsword':'Weapon_sword','staff':'Weapon_staff','scythe':'Weapon_scythe','daggers':'Weapon_dagger','none':None}
def setup(size=512,samples=16,yaw=48,pitch=14,ortho=2.4,cz=0.75,cx=0.0):
    bpy.ops.wm.open_mainfile(filepath=SRC,use_scripts=False)
    s=bpy.context.scene
    for o in list(bpy.data.objects):
        if o.type in('LIGHT','CAMERA') or o.name=='Floor': bpy.data.objects.remove(o)
    s.render.engine='CYCLES'; s.cycles.device='CPU'; s.cycles.samples=samples; s.cycles.use_denoising=True
    s.cycles.use_adaptive_sampling=True; s.cycles.max_bounces=4; s.cycles.transparent_max_bounces=8
    s.render.film_transparent=True; s.render.resolution_x=s.render.resolution_y=size; s.render.resolution_percentage=100
    s.render.image_settings.file_format='PNG'; s.render.image_settings.color_mode='RGBA'
    s.view_settings.view_transform='Standard'; s.view_settings.look='None'; s.view_settings.exposure=0; s.view_settings.gamma=1
    s.render.use_persistent_data=True; s.frame_step=1
    s.render.use_compositing=False
    w=bpy.data.worlds.new('W'); s.world=w; w.use_nodes=True
    bg=[n for n in w.node_tree.nodes if n.type=='BACKGROUND'][0]; bg.inputs[0].default_value=(.55,.6,.8,1); bg.inputs[1].default_value=.8
    # character faces -Y. camera azimuth: yaw 0=front, 90=profile facing screen right
    a=math.radians(yaw); p=math.radians(pitch)
    d=Vector((-math.sin(a)*math.cos(p),-math.cos(a)*math.cos(p),math.sin(p)))
    right=Vector((math.cos(a),-math.sin(a),0))
    t=Vector((0,0,cz))+right*cx
    cam=bpy.data.objects.new('Cam',bpy.data.cameras.new('Cam')); s.collection.objects.link(cam); s.camera=cam
    cam.data.type='ORTHO'; cam.data.ortho_scale=ortho; cam.location=t+d*6; cam.rotation_euler=(-d).to_track_quat('-Z','Y').to_euler()
    up=Vector((0,0,1))
    def sun(n,v,e,c,ang=8):
        l=bpy.data.lights.new(n,'SUN'); l.energy=e; l.color=c; l.angle=math.radians(ang)
        o=bpy.data.objects.new(n,l); s.collection.objects.link(o); o.rotation_euler=v.normalized().to_track_quat('Z','Y').to_euler()
    sun('Key',d*.8-right*.8+up*1.0,4.6,(1,.96,.92))
    sun('RimC',-d*.7+right*1.0+up*.3,3.0,(.25,.85,.85))
    sun('RimV',-d*.8-right*1.0+up*.5,2.0,(.6,.4,1))
    return s
def weapon(n):
    def lc(l):
        l.exclude=False; l.hide_viewport=False
        for x in l.children: lc(x)
    lc(bpy.context.view_layer.layer_collection)
    for k,c in WEP.items():
        if c:
            bpy.data.collections[c].hide_render=(k!=n); bpy.data.collections[c].hide_viewport=False
            for o in bpy.data.collections[c].all_objects: o.hide_render=(k!=n); o.hide_viewport=False
def action(n):
    r=bpy.data.objects['Vessel_Rig']; r.animation_data_create()
    ad=r.animation_data; ad.action=bpy.data.actions[n]
    if hasattr(ad,'action_slot') and ad.action.slots: ad.action_slot=ad.action.slots[0]
def shot(path,f):
    s=bpy.context.scene; s.frame_set(int(f),subframe=f-int(f)); s.render.filepath=path; bpy.ops.render.render(write_still=True)
