# 俯拍小船（有灯/无灯）和落雪的石头。单位：1 = 壁纸上的 1 点；太阳在画面上方
import bpy, math, random, sys
from mathutils import noise, Vector
OUT=sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
S=bpy.context.scene; S.render.engine='CYCLES'; S.cycles.samples=96; S.cycles.use_denoising=True
S.render.film_transparent=True; S.view_settings.view_transform='Standard'
S.render.image_settings.color_mode='RGBA'
w=bpy.data.worlds.new('w'); S.world=w; w.use_nodes=True
w.node_tree.nodes['Background'].inputs[0].default_value=(.50,.62,.85,1); w.node_tree.nodes['Background'].inputs[1].default_value=.55
l=bpy.data.lights.new('sun','SUN'); l.energy=3.6; l.angle=.01; l.color=(1,.95,.87)
so=bpy.data.objects.new('sun',l); S.collection.objects.link(so)
e=math.radians(38); so.rotation_euler=Vector((-.06,-math.cos(e),-math.sin(e))).to_track_quat('-Z','Y').to_euler()
c=bpy.data.cameras.new('c'); c.type='ORTHO'; cam=bpy.data.objects.new('c',c); S.collection.objects.link(cam); cam.location=(0,0,100); S.camera=cam
def mat(n,col,rough=.85,snow=None,scale=.6,emit=0):
    m=bpy.data.materials.new(n); m.use_nodes=True; t=m.node_tree; b=t.nodes['Principled BSDF']
    b.inputs['Roughness'].default_value=rough; b.inputs['Base Color'].default_value=(*col,1)
    if emit: b.inputs['Emission Color'].default_value=(*col,1); b.inputs['Emission Strength'].default_value=emit
    if snow is not None:
        co=t.nodes.new('ShaderNodeTexCoord'); no=t.nodes.new('ShaderNodeTexNoise'); no.inputs['Scale'].default_value=scale; no.inputs['Detail'].default_value=5
        r=t.nodes.new('ShaderNodeValToRGB'); r.color_ramp.elements[0].position=snow-.03; r.color_ramp.elements[1].position=snow+.03
        r.color_ramp.elements[0].color=(*col,1); r.color_ramp.elements[1].color=(.86,.88,.92,1)
        t.links.new(co.outputs['Object'],no.inputs['Vector']); t.links.new(no.outputs['Fac'],r.inputs['Fac']); t.links.new(r.outputs['Color'],b.inputs['Base Color'])
    return m
def mesh(n,v,f,m,smooth=False,par=None):
    d=bpy.data.meshes.new(n); d.from_pydata(v,[],f); d.update(); o=bpy.data.objects.new(n,d); S.collection.objects.link(o); d.materials.append(m)
    for p in d.polygons: p.use_smooth=smooth
    o.parent=par; return o
wood=mat('wood',(.085,.05,.03)); deck=mat('deck',(.20,.125,.07),snow=.60,scale=.45); mat_=mat('mat',(.055,.045,.04),snow=.52,scale=.35)
straw=mat('straw',(.60,.43,.20)); cape=mat('cape',(.13,.095,.06)); rope=mat('rod',(.22,.15,.09)); red=mat('red',(.85,.035,.015),emit=1.6)
boat=bpy.data.objects.new('boat',None); S.collection.objects.link(boat); boat.rotation_euler[2]=math.radians(38)
L,W=30,6.2; N=36
half=lambda t: W*(1-abs(t)**2.6)**.62*(1-.12*t)+.9*(1-abs(t))**.2*0+ (.9 if abs(t)>.97 else 0)
rise=lambda t: 3.0+2.6*abs(t)**3
v=[];f=[]
for i in range(N+1):
    t=-1+2*i/N; h=max(.9,half(t)); z=rise(t); x=t*L
    v+=[(x,-h,z),(x,-h*.72,-.6),(x,h*.72,-.6),(x,h,z),(x,h-.85,z),(x,(h-.85)*.8,1.5),(x,-(h-.85)*.8,1.5),(x,-h+.85,z)]
for i in range(N):
    for k in range(8):
        if k!=5: a=i*8; f.append((a+k,a+(k+1)%8,a+8+(k+1)%8,a+8+k))
f+=[tuple(range(8)),tuple(range(N*8+7,N*8-1,-1))]
mesh('hull',v,f,wood,par=boat)
v=[];f=[]
for i in range(N+1):
    t=-1+2*i/N; h=max(.2,(max(.9,half(t))-.85)*.86); v+=[(t*L,-h,1.7+1.6*abs(t)**3),(t*L,h,1.7+1.6*abs(t)**3)]
f=[(2*i,2*i+2,2*i+3,2*i+1) for i in range(N)]; mesh('deck',v,f,deck,par=boat)
for x in(-20,-14,13.5,24): 
    t=x/L; h=half(t)-.4; mesh('thwart',[(x-.6,-h,2.9),(x+.6,-h,2.9),(x+.6,h,2.9),(x-.6,h,2.9),(x-.6,-h,2.4),(x+.6,-h,2.4),(x+.6,h,2.4),(x-.6,h,2.4)],[(0,1,2,3),(4,7,6,5),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],wood,par=boat)
v=[];f=[];M=18;K=20  # 乌篷
for i in range(K+1):
    x=-9+18*i/K; r=1+.035*math.cos(i*math.pi)
    for j in range(M+1):
        a=math.pi*j/M; v.append((x,-6.1*math.cos(a)*r,2.6+5.2*math.sin(a)*r))
f=[(i*(M+1)+j,(i+1)*(M+1)+j,(i+1)*(M+1)+j+1,i*(M+1)+j+1) for i in range(K) for j in range(M)]
mesh('canopy',v,f,mat_,True,boat)
def cone(x,y,z,r,h,m,seg=28,top=.05):
    v=[(x+r*math.cos(2*math.pi*k/seg),y+r*math.sin(2*math.pi*k/seg),z) for k in range(seg)]+[(x+top*math.cos(2*math.pi*k/seg),y+top*math.sin(2*math.pi*k/seg),z+h) for k in range(seg)]
    f=[(k,(k+1)%seg,seg+(k+1)%seg,seg+k) for k in range(seg)]+[tuple(range(seg,2*seg))]; return mesh('cone',v,f,m,True,boat)
cone(-15.5,0,1.8,3.1,4.2,cape,top=1.3); cone(-15.5,.2,6,3.0,1.9,straw)
def rod(a,b,r,m):
    a,b=Vector(a),Vector(b); d=b-a; bpy.ops.mesh.primitive_cylinder_add(radius=r,depth=d.length,location=(a+b)/2); o=bpy.context.object; o.rotation_euler=d.to_track_quat('Z','Y').to_euler(); o.data.materials.append(m); o.parent=boat; return o
rod((-15,-1.5,4.5),(-21,-17,8.5),.17,rope)
lamp=[rod((24.5,0,2.5),(24.5,0,8),.22,wood)]
bpy.ops.mesh.primitive_uv_sphere_add(radius=1.9,location=(24.5,0,8.6)); o=bpy.context.object; o.scale=(1,1,1.1); o.data.materials.append(red); o.parent=boat; lamp.append(o)
pl=mesh('water',[(-90,-90,0),(90,-90,0),(90,90,0),(-90,90,0)],[(0,1,2,3)],wood); pl.is_shadow_catcher=True
def shot(n,size,px):
    c.ortho_scale=size; S.render.resolution_x=S.render.resolution_y=px; S.render.filepath=f'{OUT}/{n}.png'; bpy.ops.render.render(write_still=True)
shot('船_灯',90,720)
for o in lamp:o.hide_render=True
shot('船',90,720)
for o in list(S.collection.objects):
    if o.type=='MESH' and o!=pl:o.hide_render=True
rock=mat('rock',(.06,.05,.042))
snow=mat('snow',(.86,.88,.92))
for n in range(4):  # 石头：暗底、顶上一层雪
    random.seed(n+3); off=Vector((n*7.3,n*3.1,0)); obs=[]
    for kind,m,r,zs,dz in(('r',rock,5.4,.62,0),('s',snow,4.7,.5,1.7)):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=5,radius=1); o=bpy.context.object
        for q in o.data.vertices:
            k=1+.34*noise.noise(q.co*1.1+off)+.10*noise.noise(q.co*3+off); q.co=Vector((q.co.x*r*(1.12-.08*n%.2),q.co.y*r*.92,q.co.z*r*zs))*k; q.co.z+=dz
        o.rotation_euler[2]=n*1.3; o.data.materials.append(m)
        for p in o.data.polygons:p.use_smooth=True
        obs.append(o)
    shot(f'石{n}',26,416)
    for o in obs:o.hide_render=True
