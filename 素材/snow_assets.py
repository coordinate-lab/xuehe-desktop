# 把 snow.py 渲的图缩成桌面用的 2 倍图，地上的影子染成雪地的蓝：python snow_assets.py 渲染目录 [输出目录]
from PIL import Image
import numpy as np,sys,os
src=sys.argv[1]; out=sys.argv[2] if len(sys.argv)>2 else os.path.dirname(os.path.abspath(__file__))
for k in range(3):
    for l in range(6):
        a=np.asarray(Image.open(f'{src}/雪{k}{l}.png').convert('RGBA')).astype(float)/255; c,q=a[...,:3],a[...,3:]
        dark=np.clip(1-c.max(-1,keepdims=True)/.12,0,1)   # 纯黑的只有影子
        c=c*(1-dark)+np.array([.30,.38,.54])*dark; q=q*(1-.18*dark)
        p=np.concatenate([c*q,q],-1); n=p.shape[0]//4; p=p.reshape(n,4,n,4,4).mean((1,3)); u=np.where(p[...,3:]>1e-3,p[...,:3]/np.maximum(p[...,3:],1e-3),0)
        Image.fromarray((np.clip(np.concatenate([u,p[...,3:]],-1),0,1)*255+.5).astype('uint8')).save(f'{out}/雪{k}{l}.png')
