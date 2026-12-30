"""Tiling material library. Pixel size represents roughly one metre per 80 px.
Masonry, roofs, sawn wood and oxidised iron use independent height fields.
"""
from palette import *
import math
import random

PLASTER,SAND,LIME,AGED,BRICK,MASONRY,ROCK,TILE,SLATE,TIN,BOARD,DARK,ASH,OAK,IVORY,GREEN,BLUE,REDDISH,IRON,BLACK,TRUSS,SILO,METAL,GLASS,DEPTH,STRAW,BARK,END,CAST,CANVAS,IVOR,STONE,CURTAIN,DECK,DRUM,LAMP=range(36)
PIGMENTS=[
    (196,185,149),(182,143,106),(156,163,132),(181,172,152),
    (134,77,56),(125,116,93),(113,109,97),(124,69,46),
    (78,82,80),(103,105,103),(110,81,55),(67,55,43),
    (137,129,113),(117,92,65),(203,195,168),(70,92,78),
    (80,101,113),(124,68,47),(92,72,53),(48,50,47),
    (79,96,91),(162,158,136),(119,125,120),(62,80,86),
    (29,28,24),(162,125,64),(83,74,59),(165,137,99),
    (137,136,123),(112,102,69),(203,198,175),(94,94,91),
    (56,54,48),(105,93,75),(83,92,75),(209,158,74)]
n=256
y,x=np.mgrid[0:n,0:n].astype('f')
def tile_rows(k,cols,rows,offset=.5,warp=.6):
    pw,ph=n/cols,n/rows
    u=x+noise(n,21,33+k)*warp
    v=y+noise(n,26,43+k)*warp
    row=np.floor(v/ph)
    u+=pw*offset*(row%2)
    col=np.floor(u/pw)
    rng=np.random.default_rng(855+k)
    fleck=rng.standard_normal((rows,cols),dtype='f')[row.astype(int)%rows,col.astype(int)%cols]
    ux=(u%pw)
    vy=(v%ph)
    seam=np.minimum(np.minimum(ux,pw-ux),np.minimum(vy,ph-vy))
    return seam,ux/pw,vy/ph,fleck
def create(k):
    rng=random.Random(544+k)
    base=PIGMENTS[k]
    cloud=fnoise(n,18+k,[(71,.52),(28,.28),(9,.25),(4,.16),(2,.12)])
    dust=noise(n,1,123+k)
    grit=fnoise(n,411+k,[(7,.4),(3,.32),(1,.37)])
    drip=noise(n,(57,3),232+k)
    stain=noise(n,(68,25),55+k)
    chips=sat((cloud+.4*grit-1.01)*3.15)
    value=1+.099*cloud+.088*grit+.032*dust+.034*drip
    rgb=color(base,value)
    height=.125*grit+.079*cloud
    rough=.82+.064*grit+.05*cloud
    metal=0.
    if k in (PLASTER,SAND,LIME,AGED,BRICK,MASONRY):
        seam,u,v,variation=tile_rows(k,6 if k==MASONRY else 9,9 if k==MASONRY else 18,.5,1.22 if k==MASONRY else .43)
        mortar=smooth((seam+.31*grit-.21)/1.93)
        stone=color(PIGMENTS[MASONRY if k==MASONRY else BRICK],.83+.15*variation+.13*cloud+.067*dust+.12*grit)
        paint(stone,[169,158,128],sat(.22*variation+.15*cloud))
        exposed=smooth(1.36*(cloud+drip*.085+stain*.43+grit*.22-(.58 if k==AGED else 1.11)))
        if k in (MASONRY,BRICK):exposed=np.ones_like(x)
        paint(rgb,color([143,136,113],value),exposed)
        paint(rgb,stone,mortar*exposed)
        height+=exposed*(mortar*.63-1.04+.08*variation)
        paint(rgb,[96,93,73],sat((drip*.25+stain*.52-.54)*.44))
        paint(rgb,[67,62,50],sat((.04-v)*7.2)*mortar*exposed)
        # A few branching hairline cracks in the limewash.
        if k<=AGED:
            flaws=Image.new('L',(n,n),0)
            for _ in range(5):
                a,b=rng.uniform(0,n),rng.uniform(0,n)
                points=[(a,b)]
                for j in range(rng.randrange(4,16)):
                    a+=rng.uniform(-5,5)
                    b+=rng.uniform(1,7)
                    points.append((a,b))
                strokes(flaws,points,rng.randrange(72,185))
            mark=ndi.gaussian_filter(np.asarray(flaws,dtype='f')/255,.42,mode='wrap')
            paint(rgb,[75,64,51],mark)
            height-=mark*.6
    elif k in (TILE,SLATE):
        seam,u,v,variation=tile_rows(k,18 if k==TILE else 12,10 if k==TILE else 14,.0 if k==TILE else .5,.32)
        bevel=smooth((seam+.12*grit)/1.39)
        flute=np.cos(u*np.pi*2)*.5 if k==TILE else 0.
        value=(.81+.081*variation+.05*cloud+.073*dust+.055*grit+.114*flute)*(.61+.39*bevel)
        rgb=color(base,value*(.71+.29*smooth(v*6)))
        paint(rgb,[121,122,89],sat((cloud+.13*drip-.95)*.58))
        height+=bevel*.41+v*.77+flute*1.48
        rough-=.18
    elif k in (BOARD,DARK,ASH,OAK,IVORY,GREEN,BLUE,REDDISH,BARK,DECK):
        freq=13 if k!=BARK else 21
        grain=fnoise(n,342+k,[((57,8),.37),((25,2),.39),((11,1),.31)])
        seams=(x+drip*.25+cloud*.12)%(n/freq)
        hollow=smooth((1.59-np.minimum(seams,n/freq-seams))*.82)
        knots=noise(n,(10,5),212+k)
        splits=sat((noise(n,(27,1.2),923+k)-1.14)*1.31)
        fib=np.sin(3.73*x+.91*drip+1.26*grain+cloud*.65+np.maximum(0.,knots-1.6)*3)
        timber=(.98+.068*fib+.09*cloud+.18*grain+.054*drip+.043*dust-.23*splits)
        rgb=color(base,timber)
        if k in (IVORY,GREEN,BLUE,REDDISH):
            wear=sat((grain+.34*cloud+.24*grit+.21*knots-.72)*1.36)
            paint(rgb,color([122,98,72],timber),wear)
            height-=wear*.29
            rough-=.18
        if k==BARK:
            paint(rgb,[146,141,108],sat((knots+.22*drip+cloud-1.07)*.51))
            height+=.46*grain-.21*splits
        else:
            veil=.55 if k in (BOARD,ASH,DECK) else .06
            height-=hollow*veil
            rgb*=(1-veil*hollow)[...,None]
        height+=.15*grain-.18*splits+.046*fib
    elif k in (IRON,BLACK,TRUSS,SILO,METAL,TIN,DRUM):
        rust=sat((cloud+.44*grit+.15*stain+.085*drip-(.14 if k==IRON else .92))*1.88)
        mask=np.zeros_like(x)
        if k in (SILO,METAL):
            seam,u,v,var=tile_rows(k,2,2,0.,.09)
            mask=sat(1.3-seam)
            rivet=sat(2.17-np.hypot((y+4)%16-8,(x+1)%128-6))
            mask=np.maximum(mask,rivet*.56)
            rgb*=np.maximum(.47,1-.35*mask+.056*var)[...,None]
            height-=mask*.54-rivet*.86
            rust=sat(rust+.14*mask*drip)
        if k==TIN:
            ribs=np.cos(x*2*np.pi/16)
            height+=.91*ribs
            rgb*=(.9+.12*ribs)[...,None]
        paint(rgb,color([131,73,41],.94+.19*cloud+.15*grit),rust)
        paint(rgb,[74,48,31],sat((rust-.76)*2.89)*sat(1-grit))
        height*=.38
        height+=rust*.14
        rough=.42+.047*cloud+.043*grit+.48*rust
        metal=sat(.52-.46*rust) if k!=BLACK else .42
    elif k in (ROCK,CAST,STONE):
        shard=fnoise(n,723+k,[(25,.49),(8,.33),(3,.14),(1,.12)])
        crack=sat((.23-np.abs(shard))*.99)
        joints=1.
        if k==CAST:
            seam,u,v,var=tile_rows(k,2,5,0,.65)
            joints=smooth((seam+.25*grit)*.7)
            height+=joints*.22
            rgb*=(.89+.11*joints+.042*var)[...,None]
        else:
            height+=.53*shard+.33*crack
            paint(rgb,[153,151,133],crack*2)
        paint(rgb,[86,85,67],sat((cloud+.18*grit+.14*drip-.48)*.67))
        paint(rgb,[177,156,122],sat((grit+.43*stain-.92)*.78))
    elif k==STRAW:
        fuzz=fnoise(n,63,[((8,1),.55),((14,2),.59),((34,5),.31)])
        rgb=color(base,.9+.14*fuzz+.09*grit+.068*cloud)
        height+=.25*fuzz
    elif k==END:
        rings=np.hypot(x-133,y-121)
        split=np.sin(rings*1.36+.95*cloud)
        rgb=color(base,.96+.14*split+.093*grit+.054*cloud)
        paint(rgb,[93,78,57],smooth((rings-112)*.16))
        height+=.13*split
    elif k in (GLASS,CURTAIN):
        # Old float glass with reflections of the bright overcast horizon.
        pane=smooth((.66-y/n+.071*cloud)*5)
        rgb=color(base,.84+.44*pane+.042*cloud+.024*drip+.012*grit)
        paint(rgb,[161,167,152],sat((drip+grit*.32-1.)*.16))
        paint(rgb,[147,158,154],sat((y/n-.24+x/n*.45)*30)*sat((.31-x/n*.45-y/n)*30)*.26)
        height*=.056
        rough=.17+.032*stain
        metal=.32
    elif k in (IVOR,LAMP):
        rough=.26+.05*grit
        height*=.16
        metal=.31 if k==LAMP else .15
    elif k==CANVAS:
        height+=np.sin(y*math.pi*.5)*.025
    return rgba(rgb,255),normmap(height,rough,metal,1.29)

if __name__=='__main__':
    tiles=[create(k) for k in range(len(PIGMENTS))]
    layers('joinery',[t[0] for t in tiles],6)
    layers('grain',[t[1] for t in tiles])
