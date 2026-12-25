# 营地俯拍素材：帐篷、柴、木墩和斧头、火塘。和船同一套光线与比例（1 单位 = 壁纸 1 点）
import os,sys
src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'scene.py')).read()
exec(src[:src.index("boat=bpy.data.objects.new")])
def shot(n,size,px):
    c.ortho_scale=size; S.render.resolution_x=S.render.resolution_y=px; S.render.filepath=f'{OUT}/{n}.png'; bpy.ops.render.render(write_still=True)
pl=mesh('ground',[(-90,-90,0),(90,-90,0),(90,90,0),(-90,90,0)],[(0,1,2,3)],wood); pl.is_shadow_catcher=True
def rod(a,b,r,m,par=None,v=20):
    a,b=Vector(a),Vector(b); d=b-a; bpy.ops.mesh.primitive_cylinder_add(radius=r,depth=d.length,location=(a+b)/2,vertices=v); o=bpy.context.object; o.rotation_euler=d.to_track_quat('Z','Y').to_euler(); o.data.materials.append(m); o.parent=par
    for p in o.data.polygons: p.use_smooth=len(p.vertices)<5
    return o
def clear():
    for o in list(S.collection.objects):
        if o.type in('MESH','EMPTY') and o!=pl: bpy.data.objects.remove(o,do_unlink=True)
canvas=mat('canvas',(.43,.305,.155),snow=.63,scale=.16); inside=mat('inside',(.05,.03,.02)); pole=mat('pole',(.20,.12,.06)); snow=mat('snow',(.86,.88,.92))
bark=mat('bark',(.085,.050,.030),snow=.60,scale=.30); cut=mat('cut',(.56,.36,.19)); char=mat('char',(.012,.010,.009)); rock=mat('rock',(.15,.135,.125),snow=.55,scale=.5); iron=mat('iron',(.16,.17,.19),rough=.35); ash=mat('ash',(.045,.038,.034))
# 帐篷：人字顶，门朝左下
e=bpy.data.objects.new('t',None); S.collection.objects.link(e); e.rotation_euler[2]=math.radians(24)
L,W,H=25,18,19; nx,ny=30,16
for side in(-1,1):
    v=[];f=[]
    for i in range(nx+1):
        for j in range(ny+1):
            x=-1+2*i/nx; t=j/ny; sag=1.6*math.sin(math.pi*t)*(.6+.4*math.cos(x*math.pi)); flare=1+.10*t*abs(x)**3
            z=H*(1-t)-sag-1.1*(1-x*x)*(1-t)+.35*noise.noise(Vector((x*5,t*4,side*3))); v.append((x*L*(1+.06*t),side*W*t*flare,max(z,.05)))
    f=[(i*(ny+1)+j,(i+1)*(ny+1)+j,(i+1)*(ny+1)+j+1,i*(ny+1)+j+1) for i in range(nx) for j in range(ny)]
    if side<0:f=[q[::-1] for q in f]
    mesh('roof',v,f,canvas,True,e)
mesh('door',[(-L-.1,0,H-.8),(-L-1.4,-W*.94,.1),(-L-1.4,W*.94,.1)],[(0,1,2)],inside,par=e)
for s in(-1,1): mesh('flap',[(-L-.2,0,H-.6),(-L-1.6,s*W*1.0,.1),(-L-7,s*W*.80,.4),(-L-5.5,s*W*.50,3.5)],[(0,1,2,3)],canvas,par=e)
rod((-L-2.5,0,H-.6),(L+2,0,H-.9),.55,pole,e)
for x in(-1,1):
    for s in(-1,1): rod((x*L,0,H-.9),(x*(L+9),s*(W+6),.2),.13,pole,e,8); rod((x*(L+9),s*(W+6),-1),(x*(L+9.6),s*(W+6.4),1.8),.35,pole,e,8)
v=[];f=[];n=40   # 屋脊上的雪
for i in range(n+1):
    x=-L+2*L*i/n; w1=2.4+1.7*noise.noise(Vector((x*.21,1,0))); w2=2.4+1.7*noise.noise(Vector((x*.21,7,0))); e0=min(1,min(i,n-i)/4)
    v+=[(x,-w1*e0,H-1.1*(1-(x/L)**2)-w1*e0*H/W+.5),(x,0,H-1.1*(1-(x/L)**2)+1.1*e0),(x,w2*e0,H-1.1*(1-(x/L)**2)-w2*e0*H/W+.5)]
for i in range(n): f+=[(3*i,3*i+3,3*i+4,3*i+1),(3*i+1,3*i+4,3*i+5,3*i+2)]
mesh('ridge',v,f,snow,True,e)
shot('帐篷',96,768); clear()
for k in range(3):   # 一根柴，三个样子
    random.seed(k+2); e=bpy.data.objects.new('l',None); S.collection.objects.link(e); e.rotation_euler[2]=math.radians(-14); e.location=(0,k*37.3*0,0)
    ln=14+k*.8; r=2.7-.15*k; o=rod((-ln,0,r),(ln,0,r),r,bark,e,28); o.data.transform(__import__('mathutils').Matrix.Translation((k*31.7,k*13.1,0))); o.location-=o.rotation_euler.to_matrix()@Vector((k*31.7,k*13.1,0))
    for x in(-1,1): rod((x*(ln-.02),0,r),(x*(ln+.25),0,r),r*.93,cut,e,28)
    rod((3+k,0,r),(5+k*1.5,3.2,r+1.4),.8,bark,e,12); shot(f'柴{k}',40,320); clear()
# 木墩和斧头
rod((0,0,0),(0,0,5),6.4,bark,None,40); rod((0,0,5),(0,0,5.15),6.0,cut,None,40)
for q in(4.4,2.8,1.3): bpy.ops.mesh.primitive_torus_add(major_radius=q,minor_radius=.13,location=(0,0,5.15)); bpy.context.object.data.materials.append(pole)
rod((1,1,6.4),(14,8,10.5),.62,pole,None,14); mesh('axe',[(-1.6,-1.2,5.0),(.2,-2.9,5.4),(3.2,.6,7.6),(1.4,2.4,7.2),(-1.2,-1.0,5.9),(.6,-2.7,6.3),(3.4,.8,8.5),(1.6,2.6,8.1)],[(0,1,2,3),(4,7,6,5),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],iron)
shot('木墩',44,352); clear()
# 火塘：一圈石头，中间是烧黑的木头
bpy.ops.mesh.primitive_circle_add(vertices=40,radius=10.5,fill_type='NGON',location=(0,0,.15)); bpy.context.object.data.materials.append(ash)
random.seed(9)
for i in range(11):
    a=i/11*2*math.pi+random.random()*.2; bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4,radius=1); o=bpy.context.object; r=2.5+random.random()*1.1
    for q in o.data.vertices: q.co=q.co*(1+.38*noise.noise(q.co*1.2+Vector((i*5,0,0)))); q.co=Vector((q.co.x*r*1.15,q.co.y*r,q.co.z*r*.8))
    o.location=(11*math.cos(a),11*math.sin(a),1); o.rotation_euler[2]=a; o.data.materials.append(rock)
    for p in o.data.polygons:p.use_smooth=True
for a in(.3,1.5,2.6,3.9,5.2): rod((1.2*math.cos(a+.5),1.2*math.sin(a+.5),3.4),(8.5*math.cos(a),8.5*math.sin(a),1.2),1.15,char,None,14)
shot('火塘',48,384)
