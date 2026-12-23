import sys,json
from render_setup import *
from bpy_extras.object_utils import world_to_camera_view as w2c
s=setup(size=1152,ortho=3.1,cz=1.05,samples=16); weapon('none'); action('idle')
# only the figure's region is needed
s.render.use_border=True; s.render.use_crop_to_border=False
s.render.border_min_x,s.render.border_max_x,s.render.border_min_y,s.render.border_max_y=.3,.7,.1,.72
rig=bpy.data.objects['Vessel_Rig']; LN=[]
for i in range(int(sys.argv[1]),36,2):
    shot(WORK+f'/out/unarmed/idle/{i:02d}.png',i*2.5); c=w2c(s,s.camera,rig.matrix_world@rig.pose.bones['Lantern'].tail); LN.append([round(c.x,4),round(c.y,4)])
json.dump({'idle':dict(frames=36,fps=12.0,loop=True,source='idle',weaponTip=LN,lantern=LN)},open(WORK+'/out/unarmed/m'+sys.argv[1]+'.json','w'))
