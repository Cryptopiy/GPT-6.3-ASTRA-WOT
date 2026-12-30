"""Shared tools for the valley's hand-authored procedural materials.
The outputs are raw, tagged PNG buffers, independent of editor imports.
"""
import numpy as np
from PIL import Image,ImageDraw
from scipy import ndimage as ndi
from pathlib import Path
from io import BytesIO
import struct

OUT=Path(__file__).resolve().parent.parent
HERE=OUT/'lab'
def sat(x):
    return np.clip(x,0.,1.)
def smooth(x):
    a=sat(x)
    return a*a*(3-2*a)
def mix(a,b,x):
    return a+(b-a)*x
def paint(rgb,color,f):
    f=sat(f)
    color=np.asarray(color,dtype='f')
    for i in range(3):
        rgb[...,i]=mix(rgb[...,i],color[i] if color.ndim==1 else color[...,i],f)
    return rgb
def color(c,brightness):
    return np.array(c,dtype='f')[None,None,:]*brightness[...,None]
def noise(dim,period,seed,order=3):
    if np.isscalar(dim):dim=(dim,dim)
    stride=np.broadcast_to(period,(2,)).astype('f')
    rng=np.random.default_rng(seed)
    sz=np.maximum(1,np.rint(np.divide(dim,stride)).astype(int))
    raw=rng.standard_normal(sz,dtype='f')
    if tuple(sz)==tuple(dim):return raw
    return ndi.zoom(raw,np.divide(dim,sz),order=order,mode='grid-wrap',grid_mode=True)
def fnoise(dim,seed,bands):
    out=0.
    for i,(p,w) in enumerate(bands):
        out=out+w*noise(dim,p,seed+231*i)
    return out
def normmap(height,roughness,metal=0.,power=1.):
    dy=(np.roll(height,1,0)-np.roll(height,-1,0))*power
    dx=(np.roll(height,1,1)-np.roll(height,-1,1))*power
    length=np.sqrt(dx**2+dy**2+1)
    out=np.empty((*height.shape,4),'f')
    out[...,0]=127.5+dx/length*127.5
    out[...,1]=127.5-dy/length*127.5
    out[...,2]=sat(roughness)*255
    out[...,3]=sat(metal)*255
    return out
def rgba(rgb,a):
    return np.dstack((rgb,np.broadcast_to(a,rgb.shape[:2])))
def raw(a):
    if isinstance(a,Image.Image):return a
    return Image.fromarray(np.clip(a,0,255).astype(np.uint8))
def save(name,a,preview=False):
    im=raw(a)
    im.save(OUT/(name+'.bin'),format='PNG',compress_level=3)
    if preview:im.save(HERE/(name+'.png'))
def layers(name,maps,contact=0):
    with (OUT/(name+'.bin')).open('wb') as f:
        f.write(struct.pack('<I',len(maps)))
        if contact:
            sheet=Image.new('RGB',(contact*224,224*((len(maps)+contact-1)//contact)),(77,81,76))
        for i,a in enumerate(maps):
            im=raw(a).convert('RGBA')
            buf=BytesIO()
            im.save(buf,format='PNG',compress_level=3)
            data=buf.getvalue()
            f.write(struct.pack('<I',len(data)))
            f.write(data)
            if contact:
                tile=im.resize((224,224),Image.Resampling.LANCZOS)
                sheet.paste(tile,(i%contact*224,i//contact*224),tile)
        if contact:sheet.save(HERE/(name+'.png'))
def strokes(im,coords,shade,w=1):
    draw=ImageDraw.Draw(im)
    size=im.width
    lim=np.array(coords)
    mn=lim.min(axis=0)
    mx=lim.max(axis=0)
    for dx in [0]+([size] if mn[0]<0 else [])+([-size] if mx[0]>=size else []):
        for dy in [0]+([size] if mn[1]<0 else [])+([-size] if mx[1]>=size else []):
            draw.line([(float(x+dx),float(y+dy)) for x,y in coords],fill=shade,width=int(w))
