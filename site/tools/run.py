# Frames the website's pictures: python3 site/tools/run.py [name prefixes...] (all when none given).
# Web pictures are read from CAPTURE (PNGs written by capture-web.mjs), the rest from site/shots/*.webp.
import sys, os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from frame import *
CAP=os.environ.get('CAPTURE','/tmp/shots')+'/'
used=set()
def S(k):
    used.add(k)
    # an app picture: a fresh one from the app's CI (website-shots artifact) when there is one, else the kept copy
    if os.path.exists(CAP+k+'.png'):
        im=Image.open(CAP+k+'.png').convert('RGB'); im.save(SH+k+'.webp','WEBP',quality=86,method=5); return im
    return Image.open(SH+k+'.webp').convert('RGB')
P=S
def SB(im,h=96):
    # room for the phone's status bar and camera above the app. The app is captured that much shorter
    # than the phone's screen, so nothing is cut off at the bottom (its tab bar).
    out=Image.new('RGB',(im.width,min(im.height+h,round(im.width*2424/1080))),im.getpixel((4,4))); out.paste(im,(0,h)); return out
def FC(im,dx=44):
    # an open Pixel fold's camera sits in the top right corner: its status icons go left of it
    w=im.width; box=(w-60,2,w-14,26); icons=im.crop(box); out=im.copy()
    out.paste(im.getpixel((w-70,14)),box); out.paste(icons,(box[0]-dx,box[1])); return out
IPH='Bezel-iPhone-18/PNG/iPhone 18 Pro/iPhone 18 Pro - Black - Portrait.png'
IPAD='Bezel-iPad-Pro-(M5)/PNG/iPad Pro (M5) 13" - Space Black - Landscape.png'
AW='Bezel-Apple-Watch-Series-11-2025/PNG/Sport Band/Apple Watch S11 - 46mm - Aluminum Jet Black + Sport Band Black.png'
only=sys.argv[1:]
def want(n): return not only or any(n.startswith(o) for o in only)
for L in ['fa','en']:
    for m in ['light','dark']:
        if want('web'): save(pixelbook(P(f'web-{L}-{m}'),1400),f'web-{L}-{m}')
        if want('pins') and os.path.exists(CAP+f'pins-{L}-{m}.png'):  # the table alone, no frame (cards have a radius of 12 px)
            im=Image.open(CAP+f'pins-{L}-{m}.png').convert('RGB'); rounded(im,round(im.width*12/380)).save(SH+f'w/pins-{L}-{m[0]}.webp',quality=88)
    if want('wtab'): save(android('pixel_tablet',P(f'wtab-{L}'),1300),f'wtab-{L}')
    if want('wphone'): save(android('pixel_9',SB(P(f'wphone-{L}')),560),f'wphone-{L}')
    if want('export'): save(android('pixel_9',SB(P(f'export-{L}')),560),f'export-{L}')
    if want('and-phone'): save(android('pixel_9',SB(S(f'and-phone-{L}'),140),560),f'and-phone-{L}')
    for k in ['and-coming','and-wmonth','tile']:
        if want(k): S(f'{k}-{L}')  # a widget on its wallpaper: shown as it is, no frame
    if want('fold') and os.path.exists(CAP+f'fold-open-{L}.png'): save(android('pixel_10_pro_fold/default',FC(S(f'fold-open-{L}')),1100),f'fold-open-{L}')
    if want('tablet'): save(android('pixel_tablet',S(f'tablet-{L}'),1300),f'tablet-{L}')
    for k in ['wear','wear-dates']:
        if want(k): save(android('wearos_large_round',S(f'{k}-{L}'),420),f'{k}-{L}')
    for k in ['iphone','ios-month','ios-export','ios-yalda','ios-year','pinned']:
        import os
        if want(k) and os.path.exists(SH+f'{k}-{L}.webp') and k!='pinned': save(apple(IPH,S(f'{k}-{L}'),560),f'{k}-{L}')
    if want('ipad') and L=='en': save(apple(IPAD,S('ipad-en'),1300),'ipad-en')
    if want('awatch'):
        save(apple(AW,S(f'awatch-today-{L}'),420),f'awatch-today-{L}'); save(apple(AW,S(f'awatch-month-{L}'),420),f'awatch-month-{L}')
    if want('garmin') and os.path.isdir(GM):
        for k,f in [('garmin','venu3s-%s-1-today'),('garmin-coming','instinct3amoled45mm-%s-2-coming'),('garmin-dates','fr965-%s-3-dates'),('garmin-glance','fenix9pro51mm-%s-0-glance')]:  # a different model each
            if os.path.exists(GM+(f%L)+'.png'): save(garmin(GM+(f%L)+'.png',480),f'{k}-{L}')
    if want('mac-bar'): S(f'mac-bar-{L}')  # a whole Mac screen: shown as it is, no frame
    if want('mac'): save(macbook(S(f'mac-{L}'),1400),f'mac-{L}')
    if want('win-tray'): S(f'win-tray-{L}')  # the flyouts beside the widgets: shown as it is, no frame
    for k in ['win','gnome','kde']:
        if want(k): save(pixelbook(S(f'{k}-{L}'),1400,wall=True),f'{k}-{L}')
if not only and os.path.isdir(CAP):  # a new picture of the site that no line above takes would stay old
    for f in sorted(os.listdir(CAP)):
        k,e=os.path.splitext(f)
        if e=='.png' and k not in used and os.path.exists(SH+k+'.webp'): print(f'::warning::{k}: a new picture, but run.py does not use it')
