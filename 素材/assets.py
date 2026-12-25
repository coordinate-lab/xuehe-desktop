# 把 scene.py 渲的大图缩成桌面用的 2 倍图：python assets.py 渲染目录
from PIL import Image,ImageFilter
import os,sys
r=sys.argv[1]; o=os.path.dirname(os.path.abspath(__file__))+'/'
for n in('船','船_灯'): Image.open(f'{r}/{n}.png').resize((232,232),Image.LANCZOS).filter(ImageFilter.GaussianBlur(.6)).save(o+n+'.png')
for i in range(4): Image.open(f'{r}/石{i}.png').resize((68,68),Image.LANCZOS).filter(ImageFilter.GaussianBlur(.6)).save(o+f'石{i}.png')
