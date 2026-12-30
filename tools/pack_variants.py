from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import colorsys
p=Path("recovered/assets")
original=Image.open(p/"pack.png").convert("RGBA")
w,h=original.size
fontpath="/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
# Retain the original photographed foil, fingerprint, tag, logos, and texture detail.
# Only isolate red printed ink and change its hue, then replace the series lettering.
for suffix,title,hue in [("_case","CASE FILES",0.58),("_person","PERSON RECORDS",0.80)]:
    im=original.copy()
    px=im.load()
    for y in range(h):
        for x in range(w):
            r,g,b,a=px[x,y]
            hi=max(r,g,b)
            if a and hi and r>g*1.27 and r>b*1.20 and r-min(g,b)>24:
                _,sat,val=colorsys.rgb_to_hsv(r/255,g/255,b/255)
                rr,gg,bb=colorsys.hsv_to_rgb(hue,sat,val)
                px[x,y]=(round(rr*255),round(gg*255),round(bb*255),a)
    # Coordinates are normalized to the source art's 609x812 reference.
    d=ImageDraw.Draw(im)
    pts=[(int(x*w/609),int(y*h/812)) for x,y in [(120,476),(480,476),(464,501),(105,501)]]
    d.polygon(pts, fill=(12,17,25,255))
    font=ImageFont.truetype(fontpath,max(12,int(w*0.038)))
    label="/  "+title+"  /"
    bounds=d.textbbox((0,0),label,font=font)
    center_x=int(w*0.48); center_y=int(h*0.602)
    d.text((center_x-(bounds[2]-bounds[0])/2,center_y-(bounds[3]-bounds[1])/2-bounds[1]),label,font=font,fill=(235,239,245,255))
    im.save(p/f"pack{suffix}.png",optimize=True)
    seal=Image.open(p/"pack_seal.png")
    body=Image.open(p/"pack_body.png")
    split=round(h*seal.height/(seal.height+body.height))
    im.crop((0,0,w,split)).resize(seal.size,Image.Resampling.LANCZOS).save(p/f"pack_seal{suffix}.png",optimize=True)
    im.crop((0,split,w,h)).resize(body.size,Image.Resampling.LANCZOS).save(p/f"pack_body{suffix}.png",optimize=True)
    print(suffix,title,im.size,seal.size,body.size,flush=True)
