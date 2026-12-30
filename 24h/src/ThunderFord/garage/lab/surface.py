"""Numerical wear fields and hand-drawn stencils. No source photographs or fonts."""
from forms import *
from scipy.ndimage import gaussian_filter
from PIL import Image,ImageDraw
def pack(name,array):
    data=array.tobytes()
    (ROOT/(name+'.dat')).write_bytes(struct.pack('<I',len(data))+zlib.compress(data,6))

def surface():
    rng=np.random.default_rng(170562)
    n=1024
    def noise(s):
        a=rng.standard_normal((n,n)).astype(np.float32)
        a=gaussian_filter(a,s,mode='wrap')
        return a/max(.00001,a.std())
    def unit8(a):return np.clip(a,0,255).astype(np.uint8)
    def fractal(freq,c):
        a=sum(a*noise(s) for s,a in zip(freq,c))
        return a/max(.00001,a.std())
    mottling=fractal([.53,1.7,4,11,26,58],[.25,.27,.30,.36,.51,.65])
    grit=fractal([.27,.75,1.43,3.3,6.,15.],[.74,.44,.39,.29,.24,.17])
    flakes=fractal([.28,.59,1.25,3.1,5.,17],[.38,.52,.53,.44,.36,.39])
    gravity=fractal([(22,.93),(8,.9),(54,1.8),(20,4.)],[.32,.47,.44,.68])
    pits=fractal([.45,.75,1.33,4.,7.,24.],[.16,.36,.38,.53,.47,.38])
    rng=np.random.default_rng(8129)
    cuts=Image.new('L',(n,n))
    draw=ImageDraw.Draw(cuts)
    for i in range(1237):
        x,y=rng.uniform(-18.,n+18.,2)
        theta=rng.uniform(-pi,pi) if i%3 else rng.uniform(-.09,.09)
        u,w=cos(theta),sin(theta)
        length=min(144.,rng.exponential(8.4)+1.3)
        value=int(rng.integers(40,225))
        points=[(x,y),(x+length*.47*u+rng.uniform(-.66,.66),y+length*.47*w+rng.uniform(-.6,.6)),(x+length*u,y+length*w)]
        for a in ([0,-n,n] if min(x,n-x)<length else [0]):
            for b in ([0,-n,n] if min(y,n-y)<length else [0]):
                draw.line([(x+a,y+b) for x,y in points],fill=value,width=2 if i%39==0 else 1)
    cuts=np.array(cuts,dtype=float)/255
    chip=flakes*34+mottling*11+cuts*196
    field=np.stack([unit8(128+mottling*42+grit*11),unit8(125+gravity*21+pits*31+grit*12),unit8(117+chip),unit8(127+grit*31+pits*16-flakes*14-cuts*111)],axis=-1)
    pack('foundry',field)

def stencil():
    # Twelve 80 x 128 cells. Spaced bridges hold the metal template together.
    size=4
    W=80
    H=128
    canvas=Image.new('L',(W*12*size,H*size),0)
    g=ImageDraw.Draw(canvas)
    def line(seq,w=12,ink=255):
        g.line([((i*W+a)*size,b*size) for a,b in seq],fill=ink,width=w*size,joint='curve')
    def rect(x0,y0,x1,y1,val=255):
        g.rectangle(((i*W+x0)*size,y0*size,(i*W+x1)*size,y1*size),fill=val)
    data=[
        [(15,26),(25,14),(54,14),(65,26),(65,102),(54,114),(25,114),(15,102),(15,26)],
        [(13,34),(36,14),(45,14),(45,114)],
        [(15,38),(15,26),(25,14),(55,14),(65,26),(65,48),(15,95),(15,114),(69,114)],
        [(15,32),(15,25),(26,14),(55,14),(65,25),(65,49),(52,63),(35,63),(52,63),(65,73),(65,103),(54,114),(26,114),(15,103),(15,95)],
        [(54,119),(54,14),(47,14),(12,80),(12,86),(72,86)],
        [(68,14),(16,14),(16,58),(23,54),(54,54),(65,65),(65,103),(54,114),(25,114),(15,103),(15,94)],
        [(65,29),(53,14),(27,14),(15,28),(15,102),(27,114),(55,114),(65,102),(65,72),(54,60),(16,60)],
        [(11,31),(11,14),(68,14),(68,24),(32,116)],
        [(26,63),(15,53),(15,25),(26,14),(54,14),(65,25),(65,53),(54,63),(26,63),(15,74),(15,102),(26,114),(54,114),(65,102),(65,74),(54,63)],
        [(15,99),(26,114),(52,114),(65,101),(65,26),(53,14),(26,14),(15,25),(15,55),(26,67),(63,67)]
    ]
    for i,path in enumerate(data):
        line(path,13)
        if i==1:line([(23,114),(66,114)],11)
        if i in (0,6,8,9):
            rect(37,4,41,24,0);rect(37,103,41,124,0)
        if i in (2,3,5,7):
            rect(36,5,40,22,0)
        if i in (4,6,8,9):rect(34,52,38,77,0)
    i=10
    line([(10,105),(34,24)],11)
    line([(42,105),(67,24)],11)
    i=11
    line([(40,19),(69,64),(40,109),(11,64),(40,19)],9)
    line([(13,64),(67,64)],8)
    pack('stencil',np.asarray(canvas.resize((W*12,H),Image.Resampling.LANCZOS)))
if __name__=='__main__':
    stencil()
    surface()

