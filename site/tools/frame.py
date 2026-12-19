# Puts screenshots into pictures of real devices for the website (site/shots/f/).
#   Android and Pixelbook art: site/tools/device-art (Android Studio device-art-resources, Apache 2.0).
#   Apple bezels (Apple Design Resources) are not in the repository (their licence allows them only around
#   apps for Apple devices): set APPLE_BEZELS to the folder they were extracted into, only for Apple pictures.
#   GARMIN_SHOTS: the Connect IQ simulator window pictures from the Garmin CI.
import re, sys, os
from PIL import Image, ImageDraw, ImageFilter, ImageChops
HERE=os.path.dirname(os.path.abspath(__file__))
SH=os.path.join(HERE,'..','shots')+'/'
OUT=SH+'f/'; os.makedirs(OUT,exist_ok=True)
DA=os.path.join(HERE,'device-art')+'/'
AP=os.environ.get('APPLE_BEZELS','/tmp/bz/x')+'/'
GM=os.environ.get('GARMIN_SHOTS','/mnt/project-files/screenshots/2026-12-19-garmin/per-watch')+'/'

def rr_mask(size,r):
    m=Image.new('L',size,0); ImageDraw.Draw(m).rounded_rectangle((0,0,size[0]-1,size[1]-1),r,fill=255); return m

def place(shot,size,bg=None):
    """Scale shot to cover size; crop small aspect differences, pad big ones with the shot's own edge colour."""
    W,H=size; w,h=shot.size; ra=(w/h)/(W/H)
    if 0.95<ra<1.05:
        s=max(W/w,H/h); im=shot.resize((round(w*s),round(h*s)),Image.LANCZOS)
        x=(im.width-W)//2; return im.crop((x,0,x+W,H))
    s=min(W/w,H/h); im=shot.resize((round(w*s),round(h*s)),Image.LANCZOS)
    c=bg or shot.convert('RGB').getpixel((w//2,h-2))
    can=Image.new('RGBA',size,c); can.paste(im,((W-im.width)//2,0 if im.height<H else (H-im.height)//2)); return can

def android(dev,shot,out_w,layout=0):
    d=DA+dev+'/'; L=open(d+'layout').read()
    dw=int(re.search(r'display\s*\{[^}]*?width\s+(\d+)',L).group(1)); dh=int(re.search(r'display\s*\{[^}]*?height\s+(\d+)',L).group(1))
    cr=re.search(r'corner_radius\s+(\d+)',L); cr=int(cr.group(1)) if cr else 0
    lay=L[L.index('layouts'):]; px=int(re.search(r'part2\s*\{[^}]*?x\s+(\d+)',lay).group(1)); py=int(re.search(r'part2\s*\{[^}]*?y\s+(\d+)',lay).group(1))
    bimg=re.search(r'image\s+(\S+)',L).group(1); mimg=re.search(r'mask\s+(\S+)',L).group(1)
    back=Image.open(d+bimg).convert('RGBA'); mask=Image.open(d+mimg).convert('RGBA')
    can=back.copy()
    scr=place(shot,(dw,dh)).convert('RGBA')
    a=rr_mask((dw,dh),cr) if cr<min(dw,dh)//2-20 else Image.new('L',(dw,dh),0)
    if cr>=min(dw,dh)//2-20: ImageDraw.Draw(a).ellipse((0,0,dw-1,dh-1),fill=255)
    scr.putalpha(ImageChops.multiply(scr.getchannel('A'),a))
    can.alpha_composite(scr,(px,py)); can.alpha_composite(mask,(px,py))
    if 'bezel' in bimg: pass
    return fin(can,out_w)

def apple(path,shot,out_w):
    bz=Image.open(AP+path).convert('RGBA'); A=bz.getchannel('A')
    b=A.point(lambda v:255 if v<128 else 0); ImageDraw.floodfill(b,(bz.width//2,bz.height//2),128)
    hole=b.point(lambda v:255 if v==128 else 0); box=hole.getbbox()
    W,H=box[2]-box[0],box[3]-box[1]
    scr=place(shot,(W,H)).convert('RGBA')
    inv=ImageChops.invert(A).crop(box); hm=hole.crop(box).filter(ImageFilter.MaxFilter(5))
    scr.putalpha(ImageChops.multiply(inv,hm))
    can=Image.new('RGBA',bz.size,(0,0,0,0)); can.alpha_composite(scr,box[:2]); can.alpha_composite(bz)
    return fin(can,out_w)

def desktop(shot,size,top=0):
    W,H=size; can=Image.new('RGBA',size)
    g=Image.linear_gradient('L').resize(size).rotate(0)
    c1,c2=(111,143,207),(231,166,181)
    grad=Image.composite(Image.new('RGBA',size,c2+(255,)),Image.new('RGBA',size,c1+(255,)),Image.linear_gradient('L').resize((W,H)).transpose(Image.ROTATE_90).resize((W,H)))
    can=grad
    w=int(W*0.9); s=w/shot.width; h=int(shot.height*s)
    if h>(H-top)*0.9: h=int((H-top)*0.9); s=h/shot.height; w=int(shot.width*s)
    im=shot.convert('RGBA').resize((w,h),Image.LANCZOS)
    x=(W-w)//2; y=top+((H-top)-h)//2
    sh=Image.new('RGBA',size,(0,0,0,0)); ImageDraw.Draw(sh).rounded_rectangle((x,y+12,x+w,y+h+12),14,fill=(0,0,0,110)); sh=sh.filter(ImageFilter.GaussianBlur(24))
    can.alpha_composite(sh); m=rr_mask((w,h),12); im.putalpha(ImageChops.multiply(im.getchannel('A'),m)); can.alpha_composite(im,(x,y)); return can

def pixelbook(shot,out_w,wall=False):
    d=DA+'pixelbook_go/land_'; back=Image.open(d+'back.png').convert('RGBA'); shd=Image.open(d+'shadow.png').convert('RGBA')
    size=(1920,1080); scr=desktop(shot,size) if wall else place(shot,size).convert('RGBA')
    can=Image.new('RGBA',back.size,(0,0,0,0)); can.alpha_composite(shd); can.alpha_composite(back); can.alpha_composite(scr,(134,158))
    return fin(can,out_w)

def macbook(shot,out_w):
    path='Bezel-MacBook-Air-M5/PNG/MacBook Air M5 13-inch Midnight.png'
    bz=Image.open(AP+path).convert('RGBA'); A=bz.getchannel('A')
    b=A.point(lambda v:255 if v<128 else 0); ImageDraw.floodfill(b,(bz.width//2,bz.height//2),128)
    hole=b.point(lambda v:255 if v==128 else 0); box=hole.getbbox(); W,H=box[2]-box[0],box[3]-box[1]
    scr=desktop(shot,(W,H),top=int(H*0.045))
    bar=Image.new('RGBA',(W,int(H*0.045)),(240,240,245,150)); scr.alpha_composite(bar)
    can=Image.new('RGBA',bz.size,(0,0,0,0)); can.alpha_composite(scr,box[:2]); can.alpha_composite(bz)
    return fin(can,out_w)

def garmin(src,out_w):
    im=Image.open(src).convert('RGB'); w,h=im.size
    im=im.crop((0,28,w,h-28))
    # transparent: near-white region connected to the border
    g=im.convert('L').point(lambda v:255 if v>244 else 0)
    for p in [(0,0),(im.width-1,0),(0,im.height-1),(im.width-1,im.height-1),(im.width//2,0),(im.width//2,im.height-1)]:
        if g.getpixel(p)==255: ImageDraw.floodfill(g,p,128)
    bgm=g.point(lambda v:255 if v==128 else 0).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(1))
    rgba=im.convert('RGBA'); rgba.putalpha(ImageChops.invert(bgm))
    return fin(rgba.crop(rgba.getbbox()),out_w)

def fin(can,out_w):
    can=can.crop(can.getbbox()); s=out_w/can.width
    return can.resize((out_w,round(can.height*s)),Image.LANCZOS)

def save(im,name): im.save(OUT+name+'.webp','WEBP',quality=86,method=5); print(name,im.size)
