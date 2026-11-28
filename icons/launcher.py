import numpy as np
from PIL import Image, ImageDraw, ImageFilter
S=1024
def feats(x,y): return np.stack([x,y,np.ones_like(x),x*y/S,x*x/S,y*y/S],-1)
def extend(path, scale, out):
    im=Image.open(path).convert('RGB'); im=im.crop((6,6,S-6,S-6)).resize((S,S),Image.LANCZOS)
    a=np.asarray(im).astype(float); yy,xx=np.mgrid[0:S,0:S].astype(float)
    band=((xx<110)|(xx>S-110)|(yy<110)|(yy>S-110))
    F=feats(xx,yy)[band]; coefs=[np.linalg.lstsq(F,a[...,c][band],rcond=None)[0] for c in range(3)]
    off=S*(1-scale)/2; u=(xx-off)/scale; v=(yy-off)/scale
    bg=np.stack([feats(u,v)@coefs[c] for c in range(3)],-1)
    small=np.asarray(im.resize((int(round(S*scale)),)*2,Image.LANCZOS)).astype(float)
    n=small.shape[0]; o=int(round(off))
    m=np.zeros((n,n)); fe=int(n*0.10)
    r=np.minimum.reduce([np.arange(n)[None,:].repeat(n,0),np.arange(n)[:,None].repeat(n,1),n-1-np.arange(n)[None,:].repeat(n,0),n-1-np.arange(n)[:,None].repeat(n,1)])
    m=np.clip(r/fe,0,1)[...,None]
    res=bg.copy(); res[o:o+n,o:o+n]=small*m+bg[o:o+n,o:o+n]*(1-m)
    Image.fromarray(np.clip(res,0,255).astype('uint8')).save(out)
for k,sc in dict(a=0.80,b=0.84,c=0.80,d=0.84,e=0.80).items():
    extend(f'options/icon_{dict(a="A_gradient_check",b="B_calendar",c="C_navy_circle",d="D_sprout",e="E_cat")[k]}.png',sc,f'launcher/icon_{k}.png')
Image.open('options/icon_F_sunrise.png').save('launcher/icon_f.png')
print('ok')
