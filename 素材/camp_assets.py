# 把 camp.py 渲的大图缩成桌面用的 2 倍图：python camp_assets.py 渲染目录 放大倍数
from PIL import Image,ImageFilter
import sys,os
src,m=sys.argv[1],float(sys.argv[2]); o=os.path.dirname(os.path.abspath(__file__))
for n,s in(('帐篷',96),('柴0',40),('柴1',40),('柴2',40),('木墩',44),('火塘',48)):
    k=round(s*2*m); Image.open(f'{src}/{n}.png').convert('RGBA').resize((k,k),Image.LANCZOS).filter(ImageFilter.GaussianBlur(.5)).save(f'{o}/{n}.png')
