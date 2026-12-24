import sys, os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from frame import *
import numpy as np
D=DA+'watch_round/'
K=2
back=Image.open(D+'back.png').convert('RGBA').crop((0,0,370,372)); back=back.resize((370*K,372*K),Image.LANCZOS)
mask=Image.open(D+'mask.png').convert('RGBA').getchannel('A').crop((0,0,370,372)).resize((370*K,372*K),Image.LANCZOS)
fore=Image.open(D+'fore.png').convert('RGBA').crop((0,0,370,372)).resize((370*K,372*K),Image.LANCZOS)
CW,CH=back.size
def strap(W,H,top):
    # silicone band: tapered, rounded end, lit from the middle
    w0,w1=int(W*0.56),int(W*0.50)
    m=Image.new('L',(W,H),0); d=ImageDraw.Draw(m)
    pts=[((W-w0)/2,0),((W+w0)/2,0),((W+w1)/2,H),((W-w1)/2,H)]
    if top: pts=[((W-w1)/2,0),((W+w1)/2,0),((W+w0)/2,H),((W-w0)/2,H)]
    d.polygon(pts,fill=255)
    m=m.filter(ImageFilter.GaussianBlur(1.2))
    x=np.linspace(-1,1,W)[None,:].repeat(H,0)
    base=np.array([38,38,42],float)
    shade=(1-0.55*np.abs(x)**2.2)[...,None]
    y=np.linspace(0,1,H)[:,None].repeat(W,1)
    near=(y if top else 1-y)  # 1 near case
    shade=shade*(1-0.35*np.clip((near-0.75)/0.25,0,1))[...,None]
    rgb=np.clip(base*shade*1.25,0,255).astype('uint8')
    im=Image.fromarray(rgb,'RGB').convert('RGBA'); im.putalpha(m); return im
def wearframe(shot,out_w=420):
    pad=0; W=CW+60; H=CH+2*pad
    can=Image.new('RGBA',(W,H),(0,0,0,0))
    can.alpha_composite(back,(30,pad))
    s=place(shot,(320*K,320*K)).convert('RGBA')
    a=mask.crop((25*K,26*K,345*K,346*K)); s.putalpha(a)
    can.alpha_composite(s,(30+25*K,pad+26*K))
    f=fore.copy(); f.putalpha(f.getchannel('A').point(lambda v:int(v*0.35))); can.alpha_composite(f,(30,pad))
    return fin(can,out_w)
for L in ['fa','en']:
    for k in ['wear','wear-dates']:
        save(wearframe(Image.open(SH+f'{k}-{L}.webp').convert('RGB')),f'{k}-{L}')
