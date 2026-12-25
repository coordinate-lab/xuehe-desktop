# 文件夹图标：雪影蓝的冰做封面，封面上刻着这条河，顶上积雪，河里一点船灯的朱红
import bpy, math, sys
from mathutils import Vector, noise
OUT,PX,SMP=sys.argv[-3],int(sys.argv[-2]),int(sys.argv[-1])
bpy.ops.wm.read_factory_settings(use_empty=True)
S=bpy.context.scene; S.render.engine='CYCLES'; S.cycles.samples=SMP; S.cycles.use_denoising=True
S.render.film_transparent=True; S.view_settings.view_transform='Standard'; S.render.image_settings.color_mode='RGBA'
w=bpy.data.worlds.new('w'); S.world=w; w.use_nodes=True
w.node_tree.nodes['Background'].inputs[0].default_value=(.62,.74,.95,1); w.node_tree.nodes['Background'].inputs[1].default_value=.62
def sun(e,rot,ang,col):
    l=bpy.data.lights.new('s','SUN'); l.energy=e; l.angle=ang; l.color=col; o=bpy.data.objects.new('s',l); S.collection.objects.link(o); o.rotation_euler=Vector(rot).to_track_quat('-Z','Y').to_euler()
sun(3.3,(.35,-1,-1.05),.12,(1,.95,.88))
c=bpy.data.cameras.new('c'); c.type='ORTHO'; c.ortho_scale=10.6; cam=bpy.data.objects.new('c',c); S.collection.objects.link(cam); cam.location=(0,-.05,60); S.camera=cam
S.render.resolution_x=S.render.resolution_y=PX
def mat(n,col,rough=.5,**k):
    m=bpy.data.materials.new(n); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(*col,1); b.inputs['Roughness'].default_value=rough
    for a,v in k.items(): b.inputs[a.replace('_',' ')].default_value=v
    return m
def ramp(m,lo,hi,y0,y1,nz=0):  # 上浅下深，带一点冰里的云絮
    t=m.node_tree; b=t.nodes['Principled BSDF']; g=t.nodes.new('ShaderNodeNewGeometry'); s=t.nodes.new('ShaderNodeSeparateXYZ'); r=t.nodes.new('ShaderNodeMapRange'); x=t.nodes.new('ShaderNodeMix'); x.data_type='RGBA'
    no=t.nodes.new('ShaderNodeTexNoise'); no.inputs['Scale'].default_value=.55; no.inputs['Detail'].default_value=6; ad=t.nodes.new('ShaderNodeMath'); ad.operation='MULTIPLY_ADD'; ad.inputs[1].default_value=nz; 
    r.inputs[1].default_value=y0; r.inputs[2].default_value=y1; x.inputs[6].default_value=(*lo,1); x.inputs[7].default_value=(*hi,1)
    t.links.new(g.outputs['Position'],s.inputs[0]); t.links.new(g.outputs['Position'],no.inputs['Vector']); t.links.new(no.outputs['Fac'],ad.inputs[0]); t.links.new(s.outputs['Y'],ad.inputs[2]); t.links.new(ad.outputs[0],r.inputs[0]); t.links.new(r.outputs[0],x.inputs[0]); t.links.new(x.outputs[2],b.inputs['Base Color'])
def rnd(p,r,n=10):
    out=[]
    for i,q in enumerate(p):
        q=Vector(q); a=(Vector(p[i-1])-q); b=(Vector(p[(i+1)%len(p)])-q); k=min(r if not isinstance(r,list) else r[i],a.length*.5,b.length*.5); a=q+a.normalized()*k; b=q+b.normalized()*k
        out+=[((1-t)**2*a+2*t*(1-t)*q+t*t*b) for t in [j/n for j in range(n+1)]]
    return out
def slab(n,p,z,th,bev,m,res=6):
    d=bpy.data.curves.new(n,'CURVE'); d.dimensions='2D'; d.fill_mode='BOTH'; d.extrude=th/2-bev; d.bevel_depth=bev; d.bevel_resolution=res; d.offset=-bev
    s=d.splines.new('POLY'); s.points.add(len(p)-1); s.use_cyclic_u=True
    for q,u in zip(p,s.points): u.co=(q[0],q[1],0,1)
    o=bpy.data.objects.new(n,d); S.collection.objects.link(o); o.location.z=z; d.materials.append(m); return o
def tomesh(o):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active=o; bpy.ops.object.convert(target='MESH'); return bpy.context.object
back=mat('back',(.10,.16,.27),.5); ramp(back,(.035,.06,.13),(.085,.15,.28),-3,4)
front=mat('front',(.3,.42,.62),.30,Coat_Weight=.5,Coat_Roughness=.12); ramp(front,(.045,.095,.215),(.27,.42,.66),-3.6,2.8,2.6)
water=mat('water',(.035,.020,.012),.12,Coat_Weight=1.0); snow=mat('snow',(.90,.92,.96),.9); paper=mat('paper',(.80,.84,.90),.8)
red=mat('red',(.86,.045,.02),.25,Emission_Color=(1,.06,.02,1),Emission_Strength=.75)
X=4.55
slab('back',rnd([(-X,-3.4),(X,-3.4),(X,2.95),(-.15,2.95),(-.95,3.75),(-X,3.75)],[.7,.7,.7,.5,.6,.7]),0,.5,.12,back)
slab('paper',rnd([(-X+.4,-3),(X-.4,-3),(X-.4,2.55),(-X+.4,2.55)],.4),.36,.12,.03,paper)
# 河：和壁纸同一个走势，右上进、左下出，下游渐宽
import bpy as _
from mathutils.geometry import interpolate_bezier
P=[(3.35,2.7,.30),(3.0,1.75,.31),(2.15,1.05,.33),(1.45,.35,.35),(1.15,-.45,.39),(.30,-1.15,.45),(-.95,-1.60,.54),(-1.95,-2.35,.68),(-2.45,-3.2,.84),(-2.7,-4.5,.98)]
def cr(a,b,c,d,t): return tuple(.5*(2*b[i]+(c[i]-a[i])*t+(2*a[i]-5*b[i]+4*c[i]-d[i])*t*t+(3*b[i]-a[i]-3*c[i]+d[i])*t**3) for i in range(3))
L=[cr(P[max(i-1,0)],P[i],P[i+1],P[min(i+2,len(P)-1)],j/10) for i in range(len(P)-1) for j in range(10)]+[P[-1]]
A=[];B=[]
for i,q in enumerate(L):
    a,b=L[max(i-1,0)],L[min(i+1,len(L)-1)]; t=Vector((b[0]-a[0],b[1]-a[1])).normalized(); h=q[2]*(1+.14*noise.noise(Vector((q[0]*1.7,q[1]*1.7,3)))); A.append((q[0]-t.y*h,q[1]+t.x*h)); B.append((q[0]+t.y*h,q[1]-t.x*h))
top,bot=2.0,-3.75
def bank(Q):  # 截到封面上下沿之间，两头正好落在沿上
    o=[]
    for p,q in zip(Q,Q[1:]):
        for y in(top,bot):
            if (p[1]-y)*(q[1]-y)<0: t=(y-p[1])/(q[1]-p[1]); o.append((p[0]+(q[0]-p[0])*t,y))
        if bot<q[1]<top: o.append(q)
    return o
def soft(p,r): return rnd(p,r,8)
A,B=bank(A),bank(B)
# A 在行进方向左侧（画面右岸），B 在画面左岸；角上倒圆，河口处倒得小一点
if A[0][0]<B[0][0]: A,B=B,A
def piece(bk,side):
    mid=bk[4:-4]; corner=[(side*X,bot),(side*X,top)]
    a=soft([bk[-1],corner[0],corner[1],bk[0]]+[mid[0]]+[mid[len(mid)//2]]+[mid[-1]],[.22,.75,.75,.22,0,0,0])
    n=9; return a[:4*n]+[Vector(q) for q in mid]
slab('left',piece(B,-1),1.05,.75,.13,front); slab('right',piece(A,1),1.05,.75,.13,front)
slab('water',rnd([(-X+.12,-3.63),(X-.12,-3.63),(X-.12,1.88),(-X+.12,1.88)],.7),.86,.2,.03,water)
# 雪：沿封面上沿堆着，下沿不齐；河口处断开
def drift(x0,x1,seed,hi):
    n=60; top=[];bot=[]
    for i in range(n+1):
        u=i/n; x=x0+(x1-x0)*u; e=min(1,min(u,1-u)*(x1-x0)/.55); e=math.sqrt(max(0,1-(1-e)**2))
        k=noise.noise(Vector((x*.75,seed,0))); k2=noise.noise(Vector((x*1.9,seed+5,0)))
        top.append((x,1.86+e*(hi+.12*k))); bot.append((x,1.86-e*(.42+.34*k+.16*k2)))
    return top+bot[::-1]
for x0,x1,sd,hi in((-X-.08,2.78,1.3,.34),(3.42,X+.08,4.1,.24)):
    o=tomesh(slab('snow',drift(x0,x1,sd,hi),1.32,.9,.30,snow,8)); 
    r=o.modifiers.new('r','REMESH'); r.mode='VOXEL'; r.voxel_size=.045
    tx=bpy.data.textures.new('t','CLOUDS'); tx.noise_scale=.45; d=o.modifiers.new('d','DISPLACE'); d.texture=tx; d.strength=.10; sm=o.modifiers.new('s','SMOOTH'); sm.iterations=6
    o.modifiers.new('ss','SUBSURF').render_levels=1
    for p in o.data.polygons: p.use_smooth=True
    r.use_smooth_shade=True
bpy.ops.mesh.primitive_uv_sphere_add(radius=.34,segments=48,ring_count=24,location=(-1.28,-1.78,1.25)); o=bpy.context.object; o.data.materials.append(red)
for p in o.data.polygons:p.use_smooth=True
pl=bpy.data.lights.new('p','POINT'); pl.energy=26; pl.color=(1,.16,.06); pl.shadow_soft_size=.3; po=bpy.data.objects.new('p',pl); po.location=(-1.28,-1.78,1.9); S.collection.objects.link(po)
import random; random.seed(5)
for x,y,r in((1.28,-.2,.17),(-.35,-1.52,.12),(.55,-.86,.10),(2.45,1.2,.13),(-2.35,-2.75,.24),(-1.75,-3.1,.13),(-2.75,-3.2,.10)):
    a0=random.random()*6; slab('floe',[(x+r*(.8+.4*random.random())*math.cos(a0+k*1.05),y+r*(.8+.4*random.random())*math.sin(a0+k*1.05)) for k in range(6)],1.0,.12,.025,snow)
S.render.filepath=OUT; bpy.ops.render.render(write_still=True)
