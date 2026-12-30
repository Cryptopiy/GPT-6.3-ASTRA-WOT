"""Iron Vale. Rails, millwork, riverside masonry and the abandoned stone pit."""
from craft import *

rng=random.Random(11731)
rust='7d4631'; iron='404240'; ink='252829'; zinc='656c68'; brass='b18c55'
warm='c2aa89'; slate='565a61'; stone='908776'; smoke='363839'; moss='70684c'
beam='5c4332'; oak='866445'; ash='b29269'; brick='90533c'; red='9b4233'
milk='ded2af'; teal='436058'; pane='384a50'; tar='343839'
S=.24; W=.35; M=.66; T=.46; G=.84
def b(p,d,c,mat=M,R=I):m.box(p,d,c,R,mat)
def bar(a,e,t,c,mat=M):m.plank(a,e,t,t,c,mat)
def ladder(x,y,z,h,width=.58):
    for k in (-1,1): b((x+width*.5*k,y+h*.5,z),(.046,h,.063),iron)
    for j in range(int(h/.36)): b((x,y+.175+.36*j,z),(width,.043,.044),zinc)
def pitched(y,w,d,r,t,roof):
    for s in [-1,1]:
        m.face([(s*w*.5,y-.15,-d*.5),(s*w*.5,y-.15,d*.5),(s*w*.5,y+r,0)],t,s*X,W)
        k=atan2(r,d*.5)
        a=rx(s*k)
        span=(d*.5+.68)/cos(k)
        p=V(0,y+r,0)+a@Z*s*span*.5
        b(p,(w+1.45,.195,span+.1),roof,T,a)
        for side in [-1,1]: b(p+X*(w/2+.55)*side,(.18,.39,span+.08),beam,W,a)
        b((0,y-.29,s*(d/2+.56)),(w+1.47,.22,.17),tar)
        for x in np.arange(-w/2+.34,w/2,1.28):
            b((x,y-.42,s*(d*.5+.33)),(.12,.164,.75),beam,W,a)
    b((0,y+r+.09,0),(w+1.46,.25,.25),tint(roof,1.16),T)
def vent(x,y,z,w,h,s):
    b((x,y,z), (w+.28,h+.29,.11),warm,S)
    b((x,y,z+s*.081),(w,h,.119),tar)
    b((x,y,z+s*.15),(w-.1,h-.13,.03),pane,G)
    for j in [-.25,0,.25]: b((x+w*j,y,z+s*.19),(.055,h,.04),teal)
    b((x,y,z+s*.175),(w,.061,.047),milk)
    b((x,y-h/2-.08,z+s*.144),(w+.4,.16,.36),stone,S)
def gate(x,y,z,w,h,s,color):
    b((x,y+h/2,z),(w+.25,h+.23,.2),ink)
    b((x,y+h/2,z+s*.14),(w,h,.18),color,W)
    for j in (-1,1):
        center=x+j*w*.25
        for k in (.12,.91): b((center,y+k*h,z+s*.26),(w*.49,.143,.084),beam,W)
        bar((center-w*.22,y+.12*h,z+s*.26),(center+w*.22,y+h*.91,z+s*.26),.167,beam,W)
        b((x+j*w*.485,y+h/2,z+s*.25),(.15,h,.16),beam,W)
        b((x+j*w*.043,y+h*.44,z+s*.311),(.168,.28,.04),ink)
    b((x,y+h/2,z+s*.241),(.083,h,.098),tar)
    b((x,y+h+.25,z+.21*s),(w+.7,.24,.44),tint(oak,.78),W)

# Two rusted running rails on creosote-soaked sleepers. Twelve-metre units.
m=Mesh()
for i in range(16):
    b((-5.625+.75*i,.01,0),(.23,.146,2.76),tint(beam,rng.uniform(.71,1.17)),W)
for s in [-1,1]:
    b((0,.084,.77*s),(12,.063,.17),iron)
    b((0,.165,.77*s),(12,.125,.068),rust)
    b((0,.231,.77*s),(12,.061,.105),'90867a')
m.save('rails')
m=Mesh()
b((0,3.18,0),(.29,6.68,.286),milk)
for k in range(4):b((0,.846+k*.64,0),(.305,.317,.31),tar)
b((0,3.09,.26),(.14,6.24,.14),iron)
ladder(0,.22,-.23,5.96,.46)
b((.77,5.95,.33),(2.03,.37,.14),red)
b((1.38,5.95,.33),(.288,.38,.16),milk)
m.tube((-.24,5.92,-.41),(-.24,5.92,.54),.358,ink,12)
m.tube((-.24,5.92,.53),(-.24,5.92,.556),.235,'bf3926',12,mat=G)
m.save('signal')

# Box car with a sprung two-axle underframe and a sliding freight door.
m=Mesh()
b((0,1.11,0),(10.91,.42,2.98),iron)
b((0,2.63,0),(10.74,2.61,2.86),tint(brick,.83),W)
for s in [-1,1]:
    for x in (-3.66,3.66):
        m.tube((x,.657,.662*s),(x,.657,.864*s),.449,ink,16)
        m.tube((x,.657,.862*s),(x,.657,1.102*s),.143,zinc,10)
        b((x,.75,s*1.077),(.38,.41,.209),iron)
        for k in range(3):b((x,.929+k*.066,s*1.105),(1.64-k*.179,.057,.167),tar)
    for i in range(9):
        x=(i-4)*1.308
        b((x,2.63,s*1.472),(.139,2.58,.125),iron)
    for y in (1.38,3.82):b((0,y,s*1.459),(10.89,.147,.15),tar)
    for d in [-1,1]:
        bar((d*5.136,1.44,s*1.511),(d*2.73,3.73,s*1.511),.13,iron)
        b((d*5.43,2.534,s*.95),(.12,2.41,.141),tar)
        m.tube((5.39*s,1.16,d*.88),(5.71*s,1.16,d*.88),.125,iron,8)
        m.tube((5.67*s,1.16,d*.88),(5.79*s,1.16,d*.88),.242,tar,10)
    b((0,2.56,1.54*s),(3.35,2.39,.09),oak,W)
    for k in (-1,1):
        b((1.59*k,2.56,s*1.61),(.1,2.39,.088),tar)
        b((0,2.56+1.09*k,s*1.61),(3.3,.142,.11),tar)
    b((1.13,2.455,s*1.66),(.104,.51,.108),tar)
    for k in range(5):b((-4.52,2.94-k*.097,1.484*s),(.69-k*.076,.043,.024),milk)
    b((0,4.,s*.743),(10.98,.166,1.622),slate,M,rx(s*.099))
    b((s*5.45,1.55,0),(.147,.086,2.67),iron)
m.save('wagon')

# Freight hall: brick piers, deep canopy, loading bays, clerestories and stove flues.
m=Mesh()
b((0,-.3,0),(28.33,2.56,10.3),stone,S)
b((0,3.103,0),(28,5.45,10),brick,S)
for s in [-1,1]:
    for x in [-13.4,-7,0,7,13.4]:
        b((x,3.04,5*s),(.564,5.87,.4),tint(brick,.79),S)
        b((x,4.996,s*5),(.72,.21,.554),warm,S)
    for x in [-10.25,-3.49,3.49,10.25]:
        gate(x,.69,5*s,4.33,3.07,s,teal if abs(x)<7. else oak)
        vent(x,4.858,s*5,3.55,.88,s)
        for k in [-1,1]:
            bar((x+2.63*k,2.987,5*s),(x+2.63*k,4.005,6.17*s),.093,iron)
    b((0,.37,5.37*s),(28.77,.88,1.16),stone,S)
    b((0,4.082,5.691*s),(28.89,.123,1.676),zinc,M,rx(.126*s))
    b((0,5.672,5.*s),(28.48,.195,10.34*.037),warm,S)
    for k in range(7):b((s*14.05,3.,(k-3)*1.329),(.16,4.91,.25),tint(brick,.86),S)
    b((s*14.17,3.61,0),(.167,1.9,3.46),teal,W)
    b((s*14.283,3.61,-.82),(.115,1.32,.26),milk)
    b((s*14.277,4.232,.54),(.115,.172,.966),milk)
    bar((s*14.289,4.205,.98),(s*14.289,2.98,.311),.19,milk)
    b((s*10.,7.2,-1.88),(.9,3.91,.88),tint(brick,.82),S)
    b((s*10.,9.17,-1.88),(1.18,.24,1.22),iron)
pitched(5.77,28,10,2.,warm,slate)
m.save('station')

# Riveted tank on a tapered masonry plinth, access hatch and external filling pipe.
m=Mesh()
m.tube((0,-1.55,0),(0,10.71,0),3.04,tint(brick,.956),20,tip=2.38,mat=S,smooth=False)
for y,r in ((.44,3.08),(1.14,3.02),(8.87,2.69),(10.,2.7),(10.49,3.24)):
    m.tube((0,y-.15,0),(0,y+.15,0),r,warm,20,smooth=False,mat=S)
m.tube((0,10.56,0),(0,15.58,0),3.37,teal,24)
for y in [10.57,10.88,12.19,13.68,15.34,15.58]:
    m.tube((0,y,0),(0,y+.127,0),3.44,iron,24)
m.tube((0,15.68,0),(0,16.94,0),3.69,slate,24,tip=.26,smooth=False)
m.tube((0,16.61,0),(0,17.52,0),.147,ink,8)
for k in range(12):
    x=sin(k*pi/6);z=cos(k*pi/6)
    b((3.37*x,13.01,3.37*z),(.054,4.4,.069),iron,M,ry(k*pi/6))
    if k%2:b((2.57*x,7.66,2.57*z),(.49,1.71,.122),pane,G,ry(k*pi/6))
m.line([(3.4,-.4,0),(3.4,9.63,0),(3.229,10.15,0),(3.06,10.56,0)],.188,iron,10)
ladder(0,.07,-3.61,15.79)
gate(0,0,2.933,1.37,2.51,1,oak)
m.save('standpipe')

m=Mesh()
# Headframe with crossed braces, winding drums, wire rope and split-level gallery.
b((0,1.37,0),(10.4,5.47,10.21),stone,S)
b((0,3.41,0),(10.6,.62,10.47),ink)
gate(0,0,5.16,4.51,3.12,1,rust)
for s in (-1,1):
    for u in (-1,1):
        bar((4.61*s,3.59,4.53*u),(2.13*s,15.32,1.86*u),.55,iron)
        b((4.59*s,3.95,4.56*u),(1,.77,.95),rust)
        for j in range(3):
            y=3.73+j*3.83; w=4.53-j*.82
            bar((w*s,y,u*w),(s*(w-.82),y+3.82,-u*(w-.82)),.196,rust)
            bar((w*s,y,u*w),(-s*(w-.82),y+3.82,u*(w-.82)),.184,rust)
            b((w*s,y,0),(.24,.32,2*w),iron)
            b((0,y,w*s),(2*w,.31,.25),iron)
    b((0,15.16,s*2.76),(7.74,.389,.32),rust)
    b((0,16.22,s*2.76),(7.73,.062,.08),iron)
    for j in range(9): b((j*.952-3.8,15.7,s*2.77),(.07,1.,.07),iron)
    hub=V(1.24*s,16.72,0)
    m.hoop(hub,X,1.79,.196,iron,28,6)
    for j in range(10):
        a=j*pi*.2
        bar(hub,hub+V(0,cos(a)*1.76,sin(a)*1.76),.128,rust)
    m.tube(hub-X*.312,hub+X*.312,.31,iron,12)
    for k in (-1,1):bar(hub+Z*1.74*k,(hub[0],3.82,1.74*k),.039,ink)
b((0,15.16,0),(7.96,.4,5.64),iron)
m.tube((-2.84,16.72,0),(2.84,16.72,0),.17,iron,12)
ladder(0,3.51,-3.,11.52)
m.save('derrick')

# Concrete crushing plant and weathered aggregate hoppers.
m=Mesh()
b((0,.77,0),(12.23,4.11,7.34),'888675',S)
for k in (-1,1):
    x=3.01*k
    m.tube((x,2.68,0),(x,5.41,0),.77,rust,16,tip=2.86,smooth=False)
    m.tube((x,5.4,0),(x,9.63,0),2.86,tint(zinc,.92),16,smooth=False)
    for y in [5.46,7.11,9.48]:m.tube((x,y,0),(x,y+.16,0),2.962,iron,16,smooth=False)
    for i in range(12):
        a=i*pi/6
        b((x+2.848*sin(a),7.51,2.848*cos(a)),(.088,4.26,.082),rust,M,ry(a))
    for s in (-1,1):
        b((5.77*s,4.,2.98*k),(.44,8.8,.411),iron)
        bar((.16*s,2.7,k*3.12),(5.65*s,5.63,k*3.12),.225,iron)
    b((0,5.24,3.*k),(12.15,.45,.24),iron)
ladder(0,.06,3.41,9.86)
b((0,9.81,0),(12.16,.2,1.12),slate)
m.save('bunker')

# Heavy timber farm buildings and a little circular well with windlass.
m=Mesh()
b((0,-.38,0),(17.62,2.3,10.78),stone,S)
b((0,2.69,0),(17.4,4.86,10.6),tint(oak,.91),W)
for s in (-1,1):
    gate(0,.04,5.31*s,5.73,4.54,s,teal)
    for k in (-1,1):
        for h in [1.01,4.54]:
            b((k*5.84,h,s*5.39),(5.82,.2,.19),beam,W)
        for x in (3.24,5.89,8.53):b((x*k,2.66,s*5.4),(.217,5.17,.234),beam,W)
        bar((k*3.29,1.14,s*5.4),(k*5.8,4.45,s*5.4),.155,ash,W)
        bar((k*5.88,4.45,s*5.4),(k*8.42,1.14,s*5.4),.155,ash,W)
        for j in (-1,1):b((s*8.73,2.49,j*2.44),(.15,4.94,.258),beam,W)
    for j in range(-3,4):b((s*8.73,5.79,j*.246),(.145,.88,.143),ink,W)
pitched(5.02,17.4,10.6,2.62,oak,'7c513b')
m.save('barn')
m=Mesh()
m.tube((0,-1.1,0),(0,1.,0),1.14,stone,14,mat=S,smooth=False)
m.tube((0,.995,0),(0,1.11,0),1.195,warm,14,mat=S,smooth=False)
m.tube((0,1.11,0),(0,1.124,0),.91,ink,14)
for s in [-1,1]:
    b((s*.828,1.74,0),(.162,2.7,.16),beam,W)
    b((0,3.235,.63*s),(2.921,.19,1.57),rust,T,rx(.49*s))
m.tube((-1.19,2.14,0),(1.27,2.14,0),.168,oak,10,mat=W)
bar((1.22,2.14,0),(1.22,1.54,0),.054,iron)
bar((0,2.,0),(0,1.,0),.053,ash,W)
m.save('well')

# Dressed bridge parapet segments. Dark waterline, pale cap and end piers.
m=Mesh()
b((0,-1.66,0),(.71,4.97,8.986),'7e786c',S)
b((0,.864,0),(.759,.21,9.001),warm,S)
for k in [-1,1]:
    b((0,-1.22,4.276*k),(.91,4.48,.426),stone,S)
    b((0,1.033,4.28*k),(.981,.179,.473),warm,S)
b((0,-2.37,0),(.765,.255,8.987),'534d42',S)
m.save('parapet')

# Tufts of dwarf cattails on the river margin.
m=Mesh()
for j in range(13):
    foot=V(rng.uniform(-.51,.51),-.26,rng.uniform(-.32,.32))
    tip=foot+V(rng.uniform(-.28,.28),rng.uniform(.76,1.55),rng.uniform(-.26,.26))
    m.tube(foot,tip,.032,tint('828043',rng.uniform(.74,1.11)),3,tip=.009,caps=False)
    if j%4==0:m.tube(tip-(tip-foot)*.23,tip,.037,'725137',5)
m.save('reed')
