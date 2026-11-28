import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
S=1024
def corner_mask(r):
    m=Image.new('L',(S,S),0); ImageDraw.Draw(m).rounded_rectangle([0,0,S-1,S-1],r,fill=255); return np.array(m)>0
def fit_fill(img, inside, sample):
    a=np.asarray(img).astype(float); h,w,_=a.shape
    yy,xx=np.mgrid[0:h,0:w]; X=np.stack([xx.ravel(),yy.ravel(),np.ones(h*w),(xx*yy).ravel()/S,(xx**2).ravel()/S,(yy**2).ravel()/S],1)
    sm=sample.ravel(); out=a.copy().reshape(-1,3)
    for c in range(3):
        coef,*_=np.linalg.lstsq(X[sm],a.reshape(-1,3)[sm,c],rcond=None)
        fit=X@coef; out[~inside.ravel(),c]=fit[~inside.ravel()]
    return out.reshape(h,w,3), X
def fix_rounded(path, r, bgsample_band=(40,140)):
    im=Image.open(path).convert('RGB').resize((S,S),Image.LANCZOS)
    a=np.asarray(im).astype(float)
    inside=corner_mask(r)
    # also treat a thin rim as outside (antialias)
    inside=np.asarray(Image.fromarray((inside*255).astype('uint8')).filter(ImageFilter.MinFilter(9)))>0
    yy,xx=np.mgrid[0:S,0:S]
    lo,hi=bgsample_band
    band=inside&(((xx>lo)&(xx<hi))|((xx>S-hi)&(xx<S-lo))|((yy>lo)&(yy<hi))|((yy>S-hi)&(yy<S-lo)))
    out,_=fit_fill(im, inside, band)
    return Image.fromarray(np.clip(out,0,255).astype('uint8'))
def shrink_on_bg(full, scale, bgfun):
    # place scaled content on extended background so content sits in adaptive safe zone
    bg=bgfun()
    small=full.resize((int(S*scale),)*2,Image.LANCZOS)
    off=(S-small.size[0])//2
    m=Image.new('L',small.size,0); ImageDraw.Draw(m).rounded_rectangle([0,0,small.size[0]-1,small.size[1]-1],int(small.size[0]*0.08),fill=255)
    m=m.filter(ImageFilter.GaussianBlur(small.size[0]*0.04))
    bg.paste(small,(off,off),m); return bg
def grad_bg_from(full):
    a=np.asarray(full).astype(float); yy,xx=np.mgrid[0:S,0:S]
    border=(xx<60)|(xx>S-60)|(yy<60)|(yy>S-60)
    X=np.stack([xx.ravel(),yy.ravel(),np.ones(S*S)],1)
    out=np.zeros((S*S,3))
    for c in range(3):
        coef,*_=np.linalg.lstsq(X[border.ravel()],a.reshape(-1,3)[border.ravel(),c],rcond=None); out[:,c]=X@coef
    return lambda: Image.fromarray(np.clip(out.reshape(S,S,3),0,255).astype('uint8'))
opts={}
a=fix_rounded('src/a.jpg',215); opts['a']=a
d=fix_rounded('src/d.jpg',215); opts['d']=d
for k in 'bcef': opts[k]=Image.open(f'src/{k}.jpg').convert('RGB').resize((S,S),Image.LANCZOS)
names={'a':'A_gradient_check (по умолчанию)','b':'B_calendar','c':'C_navy_circle','d':'D_sprout','e':'E_cat','f':'F_sunrise'}
import os; os.makedirs('options',exist_ok=True); os.makedirs('launcher',exist_ok=True)
for k,im in opts.items():
    im.save(f'options/icon_{names[k].split()[0]}.png')
    # launcher: scale into safe zone for adaptive masks
    sc={'a':0.86,'b':0.9,'c':0.84,'d':0.86,'e':0.84,'f':1.0}[k]
    lim=im if sc==1.0 else shrink_on_bg(im, sc, grad_bg_from(im))
    lim.save(f'launcher/icon_{k}.png')
# presentation sheet with names
font=ImageFont.truetype('/workspace/remember-app/app/assets/fonts/Nunito-800.ttf',44)
small=ImageFont.truetype('/workspace/remember-app/app/assets/fonts/Nunito-600.ttf',28)
W,H=3*420+80, 2*520+200
sheet=Image.new('RGB',(W,H),(238,240,255)); dr=ImageDraw.Draw(sheet)
dr.text((W//2,70),'Remember! — варианты иконки',font=ImageFont.truetype('/workspace/remember-app/app/assets/fonts/Nunito-800.ttf',60),fill=(40,44,90),anchor='mm')
for i,k in enumerate('abcdef'):
    x=40+(i%3)*420+30; y=150+(i//3)*520
    t=opts[k].resize((360,360),Image.LANCZOS); m=Image.new('L',(360,360),0); ImageDraw.Draw(m).rounded_rectangle([0,0,359,359],80,fill=255)
    sh=Image.new('L',(400,400),0); ImageDraw.Draw(sh).rounded_rectangle([20,30,379,389],80,fill=90); sh=sh.filter(ImageFilter.GaussianBlur(14))
    sheet.paste((150,150,210),(x-20,y-20),sh)
    sheet.paste(t,(x,y),m)
    dr.text((x+180,y+410),'Remember!',font=font,fill=(40,44,90),anchor='mm')
    dr.text((x+180,y+458),'ABCDEF'[i]+(' • по умолчанию' if k=='a' else ''),font=small,fill=(110,115,170),anchor='mm')
sheet.save('options/_all_icons_sheet.png')
print('ok')
