"""Original branching silhouettes and herbarium cards for the wet valley."""
from palette import *
import math
import random
from math import sin,cos,pi
from wear import create,BARK

N=384
W=N*2
rng=random.Random(244757)
u=rng.uniform
def byte(c):return max(0,min(255,int(c)))
def tint(c,f):
    return tuple(byte(a*f) for a in c)+(255,)
def sheet():
    return Image.new('RGBA',(W,W),(0,0,0,0))
def grow(t,x,y,a,length,waist,pigment):
    dx,dy=cos(a),sin(a)
    p=(x+length*dx,y+length*dy)
    q=(x+length*.52*dx-waist*dy,y+length*.52*dy+waist*dx)
    g=(x+length*.39*dx+waist*.85*dy,y+length*.39*dy-waist*.85*dx)
    if waist<4.25:
        t.polygon([(x,y),q,p,g],pigment)
    else:
        def at(f,s):return x+length*f*dx-waist*s*dy,y+length*f*dy+waist*s*dx
        t.polygon([(x,y),at(.14,.63),at(.31,.93),q,at(.58,.78),at(.71,.73),p,at(.69,-.61),g,at(.18,-.7)],pigment)
        t.line([at(.0,0),at(.47,-.07),at(.86,0)],fill=tint(pigment[:3],1.22),width=max(1,int(waist*.055)))
def cut(im):
    # Bleed edge colour under zero alpha to preserve the distant canopy
    # under anisotropic mip filtering.
    out=im.resize((N,N),Image.Resampling.LANCZOS)
    rgba=np.asarray(out,dtype='f')
    alpha=rgba[...,3].copy()
    idx=ndi.distance_transform_edt(alpha<36,return_distances=False,return_indices=True)
    for j in range(3):
        rgba[...,j]=rgba[...,j][tuple(idx)]
    rgba[...,3]=sat(alpha/255*1.17)*255
    return raw(rgba)

def spray(k):
    im=sheet()
    t=ImageDraw.Draw(im)
    pigments={1:[(85,101,46),(107,119,57),(137,132,54),(152,140,60)],
              2:[(145,102,38),(164,110,33),(185,136,46),(193,153,57)],
              3:[(65,85,47),(83,97,52),(99,114,64),(120,119,59)],
              5:[(86,99,44),(123,124,54),(145,129,46),(168,150,54)],
              6:[(73,96,49),(98,112,57),(118,119,48),(149,133,61)],
              7:[(77,99,51),(88,107,50),(103,121,52),(138,124,44)]}
    def shoot(x,y,angle,length,rad,depth,origin):
        bend=u(-.22,.21)
        b=x+length*.43*cos(angle),y+length*.43*sin(angle)
        end=b[0]+.57*length*cos(angle+bend),b[1]+.57*length*sin(angle+bend)
        t.line([(x,y),b,end],fill=tint((83,66,43),u(.81,1.14)),width=max(2,int(rad)))
        if depth:
            count=4 if depth>=2 else 3
            for j in range(count):
                off=(j+u(.12,.91))/count
                a=mix(x,end[0],off)
                c=mix(y,end[1],off)
                phi=angle+bend+(-1 if j%2 else 1)*u(.43,1.04)
                shoot(a,c,phi,length*u(.31,.56),rad*.48,depth-1,origin)
            shoot(*end,angle+bend*.57,length*u(.4,.68),rad*.49,depth-1,origin)
        else:
            pigment=rng.choice(pigments[k])
            for j in range(14):
                phi=angle+u(-2.5,2.5)
                radius=u(.3,1.0)
                a=end[0]+u(-1,1)*23*radius
                c=end[1]+u(-1,1)*23*radius
                ln=u(18,39) if k!=5 else u(15,30)
                grow(t,a,c,phi,ln,ln*u(.19,.4),tint(pigment,u(.76,1.27)*(.68+.29*(1.-c/W)+origin*.12)))
            if k==6 and rng.random()<.034:
                a,c=end
                t.ellipse((a-7,c-5,a+7,c+7),fill=tint((137,51,25),u(.72,1.23)))
    for j in range(4):
        shoot(W*.5+u(-5,5),W*.98,-pi*.5+(j-1.5)*.37,u(.285,.415)*W,W*.013,3 if j==2 else 2,j/3)
    return cut(im)
def spruce():
    im=sheet()
    t=ImageDraw.Draw(im)
    def twig(x,y,a,length,rad,depth):
        dx,dy=cos(a),sin(a)
        x1,y1=x+length*dx,y+length*dy
        t.line([(x,y),(x1,y1)],tint((82,74,50),u(.64,.99)),int(rad)+1)
        if depth:
            count=18 if depth==2 else 9
            for j in range(count):
                off=(j+u(.25,.95))/count
                for side in [-1,1]:
                    phi=a+side*u(.44,1.38)
                    twig(mix(x,x1,off),mix(y,y1,off),phi,length*(1-off*.84)*u(.24,.51),rad*.35,depth-1)
        else:
            c=rng.choice([(44,66,46),(53,69,45),(62,82,55),(70,84,54),(74,91,61)])
            for j in range(27):
                f=u(.02,1.)
                phi=a+u(-1.32,1.32)
                grow(t,x+length*f*dx,y+length*f*dy,phi,u(7,21),u(1.6,3.4),tint(c,u(.73,1.28)))
    twig(W*.5,W*.98,-pi*.5,W*.9,10,2)
    return cut(im)
def plant(k):
    im=sheet()
    t=ImageDraw.Draw(im)
    n={13:88,14:71,15:67,16:82,17:65,18:60,19:34,20:6,21:48}[k]
    bunch=[(u(.12,.31),u(.027,.08)),(u(.38,.62),u(.044,.118)),(u(.62,.88),u(.044,.099))]
    for j in range(n):
        zone,sigma=rng.choice(bunch)
        a=W*min(.96,max(.04,rng.gauss(zone,sigma)))
        b=W*u(.96,1.07)
        lean=u(-.12,.15)*W
        if k==19:
            grow(t,a,u(.05,.95)*W,u(-pi,pi),u(.056,.161)*W,u(.016,.045)*W,tint(rng.choice([(126,79,26),(145,103,44),(107,62,33),(170,126,39)]),u(.66,1.32)))
            continue
        if k==20:
            a=(j+u(.39,.61))/6*W
            c,b1=a+lean*.43,W*u(.137,.44)
            t.line([(a,b),((a+c)*.5,(b+b1)*.5),(c,b1)],(84,98,41,255),8)
            for idx in range(9):
                f=idx/11+.18
                x,y=mix(a,c,f),mix(b,b1,f)
                grow(t,x,y,(.14 if idx%2 else 3.1)+u(-.52,.65),u(40,91),u(13,31),tint((87,107,52),u(.56,1.06)))
            for i in range(27):
                phi=2*pi*i/27
                grow(t,c,b1,phi,u(41,65),u(5,12),tint((199,139,26),u(.71,1.24)))
            t.ellipse((c-36,b1-35,c+36,b1+35),(69,49,24,255))
            for i in range(81):
                phi=u(-pi,pi)
                rad=u(0,35)
                x,y=c+rad*cos(phi),b1+rad*sin(phi)
                t.point((x,y),tint((146,112,56),u(.67,1.18)))
            continue
        c=max(.01,1-(abs(a/W-.5)*2.)**1.84)
        ht=W*u(.35,.98)*(.24+.76*c)
        if k==15:
            ht=W*u(.18,.57)
            lean*=.75
        if k in (17,18):
            lean*=.68
        base=rng.choice([(92,106,42),(110,112,55),(118,125,59),(156,135,61)]) if k in (13,16,17,18,21) else rng.choice([(148,122,59),(176,146,79),(166,134,61),(193,161,83)])
        w=u(2.3,6.1) if k in (13,14,16) else u(1.9,4.4)
        if k==21:
            ht=W*u(.42,.86)
            lean*=.42
        px,py=a,b
        for idx in range(1,7):
            f=idx/6
            x=a+lean*(f*.41+f*f*.59)
            y=b-f*ht
            w1=w*(1.11-(f-.16)*.89)
            w2=w*(1.11-f*.95)
            t.polygon([(px-w1,py),(px+w1,py),(x+w2,y),(x-w2,y)],fill=tint(base,(.49+.62*f)*u(.91,1.15)))
            if 1<idx<5 and rng.random()<.51:
                grow(t,x,y,-pi*.5+u(-1.22,1.22),u(24,135),u(3,8),tint(base,u(.63,.97)))
            px,py=x,y
        if k in (13,14,15,21) and rng.random()<(.24 if k!=21 else .94):
            for idx in range(9):
                phi=-pi*.5+(-1 if idx%2 else 1)*u(.18,.53)
                grow(t,x,y-idx*4,phi,u(12,30),u(1.4,3.9),tint((177,150,88),u(.77,1.17)))
        if k==16 and rng.random()<.13:
            grow(t,x,y,-pi*.5+lean/W,W*.13,7,tint((110,79,39),u(.68,1.17)))
        if k in (17,18) and rng.random()<.37:
            rad=u(7,14) if k==17 else u(11,23)
            fill=tint(rng.choice([(198,185,157),(199,166,53),(210,207,161)]) if k==17 else rng.choice([(151,45,23),(182,49,27),(204,64,30)]),u(.78,1.15))
            for idx in range(6):grow(t,x,y,idx*pi/3,rad,rad*.43,fill)
            t.ellipse((x-4,y-4,x+4,y+4),(68,53,23,255))
    return cut(im)
def stand(k,tiles):
    im=sheet()
    t=ImageDraw.Draw(im)
    trunk=tint((69,62,44),.88)
    if k!=12:
        t.polygon([(W*.47,W),(W*.484,W*.44),(W*.51,W*.11),(W*.516,W*.56),(W*.53,W)],trunk)
    def stamp(a,b,index,rad,angle):
        im1=tiles[index].resize((int(rad*W),int(rad*W)),Image.Resampling.LANCZOS).rotate(angle,resample=Image.Resampling.BICUBIC,expand=True)
        im.alpha_composite(im1,(round(a*W-im1.width/2),round(b*W-im1.height/2)))
    if k==9:
        for i in range(18):
            f=i/18
            ht=.12+.76*f
            for s in [-1.,1.]:
                for j in range(2):
                    stamp(.5+s*(.042+u(.128,.215)*f),ht+u(-.055,.011),4,u(.111,.192)+.241*f,u(-19,23)-s*86)
    else:
        for i in range(64 if k!=10 else 35):
            th=u(-pi,pi)
            d=u(.1,1)**.56
            a=.5+.312*d*cos(th)
            b=(.36 if k in (8,10) else .41)+(.237 if k!=10 else .298)*d*sin(th)
            if k==10:a=.5+(a-.5)*(.66+.54*b)
            if k==12:b+=.21
            t.line([(W*.5,W*(.64 if k!=12 else 1)),(W*a,W*b)],trunk,5 if i%3 else 9)
            stamp(a,b,({8:1,10:5,11:6,12:7}[k] if i%4 else 3),u(.19,.38),u(-49,49))
    return cut(im)
if __name__=='__main__':
    tiles=[raw(create(BARK)[0]).resize((N,N))]
    for k in range(1,22):
        if k==4:img=spruce()
        elif k<=7:img=spray(k)
        elif k<=12:img=stand(k,tiles)
        else:img=plant(k)
        tiles.append(img)
    layers('canopy',tiles,5)
