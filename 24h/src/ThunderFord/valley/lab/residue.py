"""Shell scars, tread blocks, water rings and fragments of glazing."""
from palette import *
import random
from math import pi,cos,sin

n=384
y,x=np.mgrid[0:n,0:n].astype('f')
x=x/n*2-1
y=y/n*2-1
r=np.hypot(x,y)
a=np.arctan2(y,x)
cloud=fnoise(n,1938,[(48,.51),(24,.45),(9,.32),(3,.24),(1,.14)])
fine=fnoise(n,3563,[(8,.52),(4,.46),(1,.4)])
grain=noise(n,1,574)
large=noise(n,38,3423)
def tread():
    # Four alternating shoes with raised grousers and a chewed, wet edge.
    vx=np.abs(x+.016*cloud+.006*grain)
    t=((y+1)*2+.31*vx+.032*fine)%1.
    block=smooth((t-.088)/.08)*smooth((.93-t)/.071)
    pads=block*smooth((.78-vx)/.061)
    edge=smooth((.925-vx)/.12)
    ridge=(smooth((t-.13)/.034)-smooth((t-.263)/.078))*.52
    cross=sat(1-np.abs(t-.68)*9)*sat(1-np.abs(vx-.42)*4)
    groove=sat(1-np.abs(vx-.554)*22)*.56+sat(1-vx*14)
    tinge=(.96+.25*cloud+.15*fine+.095*grain-.23*pads-ridge+groove*.15-cross*.21)
    rgb=color([84,68,48],tinge)
    paint(rgb,[161,136,92],sat((1-edge+.14*cloud)*1.18+groove*.22))
    paint(rgb,[115,111,98],sat((.3-cloud*.12)*pads))
    alpha=smooth((1-vx+cloud*.087+fine*.05)/.18)*sat(.416+.26*pads+.095*edge+.14*ridge+.082*fine-.06*large)
    return rgba(rgb,alpha*255)
def crater():
    radius=r+.032*cloud+.011*fine+.025*np.sin(a*12)*r
    spokes=(.5+.5*np.sin(a*27+.29*cloud))*(.5+.5*np.sin(a*49+.135*large))*.24
    dark=smooth((.402-radius)/.18)
    rim=np.exp(-((radius-.446)/.106)**2)
    dust=smooth((.94-radius)/.47)*sat(1.1-.67*cloud)
    alpha=sat(.34*dust+.89*dark+.82*rim+smooth((.83-radius+spokes*1.63+.189*fine)/.39)*.61)*smooth((1.-r)/.15)
    value=.78+.31*rim-.481*dark+.23*fine+.116*grain+.18*cloud
    rgb=color([109,79,51],value)
    paint(rgb,[39,37,30],dark*.34)
    paint(rgb,[168,143,111],sat((fine*.62+cloud*.49-.77)*.88)*rim)
    return rgba(rgb,alpha*252)
def blast():
    smoke=smooth((.97-r+.063*cloud+.12*large)/.51)*smooth((1-r)/.16)
    glow=sat((.86-r+.12*cloud+.093*fine)*1.33)
    rgb=color([57,46,35],.92+.17*grain+.114*cloud-.61*glow)
    return rgba(rgb,smoke*sat(.83+.21*cloud+.09*grain)*247)
def armor(wood=False):
    angle=np.arctan2(y,x)
    stretch=np.hypot(x*1.58,y) if wood else r
    radial=stretch+.044*cloud+.012*fine+.029*np.cos(16*a)
    dark=smooth((.301-radial)*14)
    halo=smooth((.624-radial)*3.8)
    bright=sat(1-np.abs(radial-.271)*11.)
    striations=(np.cos(angle*23+cloud*.14)*.5+.5)*(np.cos(a*71)*.5+.5)
    smoke=sat((.8-radial+striations*.41)*2.1)
    rgb=color([128,91,53] if wood else [101,103,98],.54+.28*cloud+.13*grain+.78*bright-.381*dark)
    paint(rgb,[167,123,65] if wood else [146,137,111],sat(striations*.91+bright*.63)*smoke)
    paint(rgb,[21,20,18],dark*.87)
    return rgba(rgb,sat(.94*halo+.81*dark+smoke*striations+.26*smoke)*smooth((1-r)/.16)*255)
def glass():
    rng=random.Random(9145)
    im=Image.new('RGBA',(n,n),(22,25,23,253))
    pen=ImageDraw.Draw(im)
    center=(n*.46,n*.55)
    for i in range(27):
        angle=(i+rng.uniform(-.14,.14))*2*pi/27
        length=rng.uniform(.34,.56)
        tip=(center[0]+n*length*cos(angle),center[1]+n*length*sin(angle))
        edge=(center[0]+n*.85*cos(angle-.16),center[1]+n*.85*sin(angle-.16))
        point=(center[0]+n*.79*cos(angle+.16),center[1]+n*.79*sin(angle+.16))
        ink=rng.choice([(64,73,72,235),(138,159,163,217),(56,64,67,248)])
        pen.polygon([edge,point,tip],fill=ink,outline=(184,182,151,230))
        if rng.random()<.48:
            cut=(center[0]+n*.67*cos(angle),center[1]+n*.67*sin(angle))
            pen.line([tip,cut],fill=(161,173,152,178),width=2)
    for u in [n*.04,n*.96]:
        pen.line([(u,0),(u,n)],fill=(81,76,64,250),width=18)
    pen.line([(n*.5,0),(n*.5,135),(n*.515,158)],fill=(173,162,131,247),width=13)
    pen.line([(0,n*.365),(n*.27,n*.371)],fill=(171,163,136,250),width=12)
    return im
def splash():
    depth=r+.032*cloud+.034*np.sin(a*9)
    veil=np.exp(-((depth-.68)/.066)**2)+np.exp(-((depth-.51)/.14)**2)*.39
    alpha=veil*sat(.66+.278*fine+.11*cloud)*smooth((1-r)*4)
    return rgba(color([158,185,183],1+.11*grain),alpha*223)
def splash_mud():
    radius=np.hypot(x*1.13,y+.07*cloud)
    edge=smooth((1-radius+.14*fine+.19*cloud)*1.31)*smooth((1-r)/.093)
    return rgba(color([73,65,52],1+.16*grain+.18*cloud+.12*fine),sat(edge*.94)*226)
def splinters():
    im=Image.new('RGBA',(n,n),(72,63,51,0))
    pen=ImageDraw.Draw(im)
    rng=random.Random(56436)
    for i in range(73):
        a=rng.uniform(0,pi*2)
        rad=rng.uniform(.08,.79)
        pigment=rng.choice([(117,103,81,221),(103,89,64,235),(96,72,47,222),(127,118,96,230)])
        px=n*(.5+.5*rad*cos(a))
        py=n*(.5+.5*rad*sin(a))
        pen.polygon([(px+cos(t+a)*rng.uniform(4,25),py+sin(t+a)*rng.uniform(2,13)) for t in [0,1.7,3.4,4.9]],fill=pigment)
    return im
if __name__=='__main__':
    layers('residue',[tread(),crater(),blast(),armor(),armor(True),glass(),splash(),splash_mud(),splinters()],3)
