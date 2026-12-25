# 从壁纸量出河道：读当前目录的 wall.png（3024×1964），写出 河.bin、水.png 和检查用的 st.png。中心线 main、creek 是照着这张壁纸描的
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from scipy.interpolate import splprep, splev
from scipy.spatial import cKDTree
W,H=1512,982
im=Image.open('wall.png').convert('RGB'); a2=np.asarray(im).astype(np.float32); print(a2.shape)
a=np.asarray(im.resize((W,H),Image.LANCZOS)).astype(np.float32)
dark=nd.gaussian_filter(a.mean(2),.7)<120
def line(p,n):
    p=np.array(p,float); t,_=splprep(p.T,s=0,k=3); return np.stack(splev(np.linspace(0,1,n),t),1)
def arc(c): return np.r_[0,np.cumsum(np.hypot(*np.diff(c,axis=0).T))]
main=[(505,-40),(512,0),(522,50),(545,100),(575,150),(607,200),(650,255),(690,312),(715,370),(726,430),(726,490),(714,550),(690,600),(655,652),(610,702),(560,752),(505,803),(460,852),(420,905),(394,955),(380,1020)]
creek=[(1530,-14),(1482,8),(1464,40),(1477,66),(1495,88),(1480,108),(1452,126),(1434,162),(1400,200),(1365,232),(1325,241),(1288,238),(1268,262),(1276,300),(1240,335),(1200,365),(1158,388),(1115,435),(1060,468),(1038,440),(1036,395),(1056,372),(1070,350),(1056,322),(1028,342),(985,350),(940,378),(900,405),(888,440),(895,500),(914,550),(932,575),(925,603),(890,609),(872,582),(850,570),(815,597),(757,626),(715,655),(672,690)]
yy,xx=np.mgrid[0:H,0:W]; P=np.stack([xx.ravel(),yy.ravel()],1)+.5
def poly(p):
    i=Image.new('L',(W,H)); ImageDraw.Draw(i).polygon(p,fill=1); return np.asarray(i)>0
keep=poly([(462,-1),(475,37),(487,69),(500,94),(531,125),(562,156),(572,212),(604,256),(635,312),(654,369),(675,431),(692,458),(684,530),(655,600),(612,668),(585,700),(500,780),(425,800),(396,806),(390,832),(381,882),(362,920),(356,983),(800,983),(800,250),(700,170),(640,175),(520,-1)])
out={}
for n,g,w in(('c',creek,22),('m',main,120)):
    c=line(g,2500); c=c[np.r_[True,np.hypot(*np.diff(c,axis=0).T)>0]]
    if n=='c':  # 溪流：把中心线推到水面正中
        for _ in range(4):
            tg=np.gradient(c,axis=0); tg/=np.hypot(*tg.T)[:,None]; nm=np.stack([-tg[:,1],tg[:,0]],1); o=np.arange(-12,13)
            q=c[:,None]+nm[:,None]*o[None,:,None]; v=nd.map_coordinates(dark.astype(float),[q[...,1]-.5,q[...,0]-.5],order=1,mode='nearest')
            sh=(v*o).sum(1)/np.maximum(v.sum(1),1); c=c+nm*nd.gaussian_filter1d(np.where(v.sum(1)>2,sh,0),25)[:,None]
        c=nd.gaussian_filter1d(c,8,axis=0,mode='nearest')
    s=arc(c); dist,i=cKDTree(c).query(P)
    tg=np.gradient(c,axis=0); tg/=np.hypot(*tg.T)[:,None]; r=P-c[i]
    lat=(r*np.stack([-tg[i,1],tg[i,0]],1)).sum(1)
    out[n]=(s[i].reshape(H,W),lat.reshape(H,W),dist.reshape(H,W)<w,s[-1],c)
mouth=poly([(719,612),(702,645),(676,678),(720,700),(830,620),(830,560),(728,560)]); mm=dark&out['m'][2]&keep&~mouth; mc=dark&out['c'][2]&~mm
mm=nd.binary_opening(nd.binary_closing(mm,iterations=2),iterations=2)
lab,_=nd.label(mm); mm=lab==np.bincount(lab[mm]).argmax()
mc=nd.binary_closing(mc|(out['c'][0]*0+(np.abs(out['c'][1])<2.2)>0)&out['c'][2]&~mm,iterations=2)&~mm
wat=mm|mc; bank=nd.distance_transform_edt(wat)
S=np.where(mm,out['m'][0],out['c'][0]+4000); lat=np.where(mm,out['m'][1],out['c'][1])
# 掩膜外也要有连续的 s，双线性才不串：按最近的水面归属
near=nd.distance_transform_edt(~wat,return_indices=True)[1]; ism=mm[near[0],near[1]]
S=np.where(ism,out['m'][0],out['c'][0]+4000); lat=np.where(ism,out['m'][1],out['c'][1])
np.stack([S,lat,bank,ism.astype(float)],-1)[::2,::2].astype(np.float32).tofile('河.bin')
# 2 倍的水面遮罩，边缘吃进照片里真实的岸线
big=lambda x:np.asarray(Image.fromarray(x.astype(np.float32)).resize((W*2,H*2),Image.BICUBIC))
hard=nd.gaussian_filter(a2.mean(2),1.2); wide=big(nd.binary_dilation(wat,iterations=2))>.5
m=np.clip((128-hard)/22,0,1)*wide; m=np.maximum(m,np.clip((big(bank)-2.5)/2,0,1)); m=nd.gaussian_filter(m,.8)
Image.fromarray((m*255).astype('uint8')).save('水.png')
print('main',out['m'][3],'creek',out['c'][3],'water',wat.sum()/wat.size)
v=a.copy()*.75; col=np.stack([128+100*np.sin(S/12),128+100*np.sin(lat/4),np.where(ism,60,220)],-1); mk=np.asarray(Image.open('水.png').resize((W,H)))[...,None]/255
Image.fromarray((v*(1-mk)+col*mk).clip(0,255).astype('uint8')).save('st.png')
