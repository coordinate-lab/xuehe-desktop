# 三个额度雪堆：每家六档，5=满，0=化完露出地面。每堆认一样小东西：Claude 橙叶，GPT 松枝，反重力蓝羽毛
import os,sys
src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'camp.py')).read().replace("os.path.abspath(__file__)",repr(os.path.join(os.path.dirname(os.path.abspath(__file__)),'camp.py')))
exec(src[:src.index("# 帐篷：")])
SIZE=60
def fade(m,lo,hi):   # 贴地的边化进雪地里，不留一圈硬边
    t=m.node_tree; b=t.nodes['Principled BSDF']; o=next(n for n in t.nodes if n.type=='OUTPUT_MATERIAL')
    a=t.nodes.new('ShaderNodeAttribute'); a.attribute_name='edge'; r=t.nodes.new('ShaderNodeMapRange'); r.inputs[1].default_value=lo; r.inputs[2].default_value=hi; r.interpolation_type='SMOOTHSTEP'
    x=t.nodes.new('ShaderNodeMixShader'); q=t.nodes.new('ShaderNodeBsdfTransparent')
    t.links.new(a.outputs['Fac'],r.inputs[0]); t.links.new(r.outputs[0],x.inputs[0]); t.links.new(q.outputs[0],x.inputs[1]); t.links.new(b.outputs[0],x.inputs[2]); t.links.new(x.outputs[0],o.inputs[0]); return m
white=fade(mat('white',(.66,.685,.735),rough=.9),.05,1.3); earth=fade(mat('earth',(.135,.100,.072),rough=.6),.0,.55)
t=earth.node_tree; b=t.nodes['Principled BSDF']   # 土色深浅不匀，靠上的雪沿投下一道影子
co=t.nodes.new('ShaderNodeTexCoord'); no=t.nodes.new('ShaderNodeTexNoise'); no.inputs['Scale'].default_value=.55; no.inputs['Detail'].default_value=8; no.inputs['Roughness'].default_value=.75
cr=t.nodes.new('ShaderNodeValToRGB'); cr.color_ramp.elements[0].position=.34; cr.color_ramp.elements[0].color=(.050,.036,.026,1); cr.color_ramp.elements[1].position=.68; cr.color_ramp.elements[1].color=(.235,.180,.130,1)
lp=t.nodes.new('ShaderNodeAttribute'); lp.attribute_name='lip'; mu=t.nodes.new('ShaderNodeMix'); mu.data_type='RGBA'; mu.inputs[7].default_value=(.022,.022,.030,1)
t.links.new(co.outputs['Object'],no.inputs['Vector']); t.links.new(no.outputs['Fac'],cr.inputs['Fac']); t.links.new(lp.outputs['Fac'],mu.inputs[0]); t.links.new(cr.outputs[0],mu.inputs[6]); t.links.new(mu.outputs[2],b.inputs['Base Color'])
leaf=mat('leaf',(.72,.20,.035),rough=.6); vein=mat('vein',(.40,.09,.02)); pine=mat('pine',(.045,.125,.075),rough=.7); blue=mat('blue',(.10,.26,.55),rough=.55); quill=mat('quill',(.75,.78,.82))
def grid(n,R,z,edge,m,A=96,B=40):
    v=[];e=[];f=[]
    for i in range(B+1):
        for j in range(A):
            a=2*math.pi*j/A; r=R(a)*i/B; x,y=r*math.cos(a),r*math.sin(a); v.append((x,y,z(x,y,i/B))); e.append(edge(x,y,i/B))
    f=[(i*A+j,(i+1)*A+j,(i+1)*A+(j+1)%A,i*A+(j+1)%A) for i in range(B) for j in range(A)]
    o=mesh(n,v,f,m,True); d=o.data.attributes.new('edge','FLOAT','POINT')
    for k,q in enumerate(e): d.data[k].value=q
    return o
def pile(seed,t):
    # 几团雪挨在一起，坡脚慢慢伏进雪地；化的时候小团先没，只剩中间一捧
    N=lambda x,y,s,k=0: noise.noise(Vector((x*s+seed*17,y*s+k,seed*3.1)))
    random.seed(seed*7+1); s=.42+.58*t**.8; H=6.1*(.36+.64*t); lumps=[(0,0,15.5,1)]
    for i in range(4): a=i*1.62+seed+random.random()*.7; q=5.5+3*random.random(); lumps.append((q*math.cos(a),q*.85*math.sin(a),9+2.5*random.random(),(.42+.22*random.random())*min(1,.25+t)))
    def z(x,y,u=0):
        x,y=x/s,y/s; h=0
        for cx,cy,r,k in lumps:
            d=math.hypot(x-cx,y-cy)/r
            if d<1: h=(h**2.2+(k*(1-d*d)**1.7)**2.2)**(1/2.2)
        w=min(1,h*5); return .03+H*h*(1+.16*N(x,y,.16,9))+w*(.55*N(x,y,.38,2)+.28*N(x,y,1.0,4)+.10*N(x,y,2.4,6))
    if t<.7:   # 露出的地：一侧先露，边上湿雪过渡
        m=(.7-t)/.7; ox,oy=1.5*math.cos(seed*2.1),-1.2
        def g(x,y,u): return (.35+.75*m-math.hypot((x-ox)/15,(y-oy)/12.5)+.42*N(x,y,.10,5)+.16*N(x,y,.30,8))*2.6
        o=grid('earth',lambda a:24,lambda x,y,u:.02,g,earth,160,64); d=o.data.attributes.new('lip','FLOAT','POINT')
        for i,q in enumerate(o.data.vertices): d.data[i].value=max(0,min(.9,1.25-g(q.co.x,q.co.y+2.2,0)*1.6))
    grid('snow',lambda a:23*s,z,lambda x,y,u:z(x,y)*.9,white,120,56); return z
def tilt(e,p,spin,lean,up): e.location=p; e.rotation_euler=(math.radians(lean),math.radians(up),math.radians(spin))
def empty(): e=bpy.data.objects.new('e',None); S.collection.objects.link(e); return e
def sign(k,p):
    e=empty()
    if k==0:   # 一片橙叶
        L=8.2; v=[];f=[]; n=22
        for i in range(n+1):
            u=i/n; w=2.9*math.sin(math.pi*u**.78)**.9*(1+.10*math.sin(u*46)); c0=1.6*u*u
            v+=[(L*u,-w,c0+.5*w*.35),(L*u,0,c0),(L*u,w,c0+.5*w*.35)]
        for i in range(n): a=3*i; f+=[(a,a+3,a+4,a+1),(a+1,a+4,a+5,a+2)]
        mesh('leaf',v,f,leaf,True,e); rod((-3.2,0,-.2),(L*.9,0,1.5),.17,vein,e,8); tilt(e,p,32,-10,-14)
    if k==1:   # 一截松枝
        rod((-5,0,0),(6.5,0,1.2),.30,bark,e,10); random.seed(4)
        for i in range(74):
            u=random.random(); x=-3+10*u; a=random.choice((-1,1))*(math.radians(38+random.random()*26)); l=3.6*(1-.45*u)+random.random(); h=random.random()*1.6
            rod((x,0,.2+u),(x+l*math.cos(a),l*math.sin(a),.4+u+h),.13,pine,e,5)
        tilt(e,p,148,6,-6)
    if k==2:   # 一根蓝羽毛：羽轴浅色、略弯，一侧裂开两道
        L=13; v=[];f=[]; n=60; mid=lambda u:1.9*math.sin(u*2.0); up=lambda u:.4+1.1*math.sin(u*2.4)
        for i in range(n+1):
            u=i/n; w=2.5*min(1,(u/.16)**.8)*(1-u**3.2)**.8+.05; cut_=.45 if .40<u<.44 or .66<u<.69 else 1
            v+=[(L*u-1.5*w*.6,mid(u)-w*cut_,up(u)+.15*w),(L*u,mid(u),up(u)),(L*u-1.5*w*.6,mid(u)+w*.75,up(u)+.15*w)]
        for i in range(n): a=3*i; f+=[(a,a+3,a+4,a+1),(a+1,a+4,a+5,a+2)]
        mesh('vane',v,f,blue,True,e)
        for i in range(12): u0,u1=-.22+i*.092,-.22+(i+1)*.092; rod((L*u0,mid(max(0,u0)),up(max(0,u0))+.18),(L*u1,mid(max(0,u1)),up(max(0,u1))+.18),.21*(1-.5*max(0,u0)),quill,e,8)
        tilt(e,(p[0]-3.2,p[1]-2.2,p[2]),52,0,-5)
which=[int(x) for x in os.environ.get('PICK','0,1,2').split(',')]
for k in which:
    for lv in range(6):
        t=lv/5; z=pile(k+1,t); x,y=((-1.5,-2),(2,-1),(-1,-3))[k]; sign(k,(x,y,z(x,y)+.35)); shot(f'雪{k}{lv}',SIZE,480); clear()
