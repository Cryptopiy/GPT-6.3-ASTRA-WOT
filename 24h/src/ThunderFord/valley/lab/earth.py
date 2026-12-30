"""Author the relief, hydrography and object register used by both the
renderer and simulation. Run here with Python, NumPy, SciPy and Pillow.

All rasters are north up. Cells in the simulation DEM are *vertices*, one
metre apart. The extra margin lets the chase camera travel past the fence.
"""
from pathlib import Path
import math as m
import random as rand
import struct
import numpy as np
from scipy import ndimage as ndi
from scipy.interpolate import CubicSpline
from PIL import Image,ImageDraw

BASE=Path(__file__).resolve().parent.parent
R=640
SIZE=2*R+1
HOUSE,BARN,SHED,CHURCH,SILO,MILL,LOGS,WALL,STONE,BEAM,FENCE,POLE,OAK,FIR,POPLAR,APPLE,HAZEL,HAY,BOX,BLOCK,CHIMNEY,CART,DRUM=range(23)
STRONG=(HOUSE,BARN,CHURCH,SILO,MILL,LOGS,WALL,STONE,BEAM,BLOCK,CHIMNEY)
NAMES=[(0,-215),(-330,-225),(330,-215),(-330,260),(0,270),(350,300),(0,-56),(0,0),(-345,0),(350,0)]
rand.seed(294417)
r=rand.uniform
choice=rand.choice
z,x=np.mgrid[-R:R+1,-R:R+1].astype('f')
def flood(x):
    return (15*np.sin(x*.016+1.4)+8*np.sin(x*.031-1.6))*np.sin(x*(np.pi/348))
def width(x):
    return 17.+2.9*np.cos(x*.041)+1.8*np.sin(x*.074)
def sat(a):return np.clip(a,0,1)
def ease(a):
    a=sat(a)
    return a*a*(3-2*a)
def blend(a,b,f):return a+(b-a)*f
def noise(period,seed):
    n=int(2*R/period+2)
    g=np.random.default_rng(seed).standard_normal((n,n),dtype='f')
    return ndi.zoom(g,SIZE/n,order=3,mode='reflect')
def ellipse(cx,cz,rx,rz):
    return np.exp(-((x-cx)/rx)**2-((z-cz)/rz)**2)
def section(cx,cz,rx,rz):
    return np.s_[max(0,int(R+cz-rz)):min(SIZE,int(R+cz+rz+2)),max(0,int(R+cx-rx)):min(SIZE,int(R+cx+rx+2))]

# Distance field per road class and cross-road coordinate, also used to
# place muddy parallel wheel ruts without stitching decals at every turn.
roads=np.full(x.shape,-100.,'f')
axis=np.full(x.shape,100.,'f')
track=np.zeros(x.shape,'f')
grade=np.zeros(x.shape,'u1')
def road(hw,points,kind=1):
    p=np.array(points)
    d=np.r_[0,np.linalg.norm(np.diff(p,axis=0),axis=1).cumsum()]
    cs=CubicSpline(d,p,bc_type='natural')
    p=cs(np.linspace(0,d[-1],int(d[-1]/6)+2))
    for (ax,az),(bx,bz) in zip(p[:-1],p[1:]):
        sl=section(ax,az,hw+21,hw+21)
        u,v=x[sl]-ax,z[sl]-az
        dx,dz=bx-ax,bz-az
        f=sat((u*dx+v*dz)/(dx*dx+dz*dz))
        dist=np.hypot(u-dx*f,v-dz*f)
        hit=(hw-dist)>roads[sl]
        roads[sl][hit]=(hw-dist)[hit]
        grade[sl][hit]=kind
        axis[sl][hit]=dist[hit]
        track[sl][hit]=(np.sign(v*dx-u*dz)*dist)[hit]

def roads_and_rails():
    road(5.7,[(84,680),(48,512),(9,405),(0,310),(0,256),(-1,205),(1,153),(.3,90),(0,42),(0,0),(0,-42),(0,-95),(-1,-152),(0,-215),(-4,-295),(-31,-365),(-98,-463),(-113,-574),(-102,-680)],3)
    road(4.5,[(-690,-199),(-514,-176),(-412,-199),(-330,-225),(-254,-230),(-177,-205),(-130,-202),(-77,-215),(0,-215),(80,-212),(163,-226),(237,-229),(330,-215),(407,-206),(520,-245),(670,-264)],2)
    road(3.7,[(-370,670),(-349,474),(-375,347),(-330,260),(-312,206),(-343,91),(-345,44),(-345,0),(-345,-45),(-330,-129),(-330,-225),(-314,-298),(-361,-397),(-426,-490),(-572,-670)])
    road(4.0,[(571,677),(513,462),(440,345),(449,259),(460,171),(443,98),(389,64),(350,45),(350,0),(350,-44),(330,-144),(330,-215),(343,-287),(378,-359),(440,-485),(468,-677)])
    road(3.25,[(-698,302),(-510,310),(-416,277),(-330,260),(-199,276),(-131,259),(-61,250),(0,270),(88,276),(142,290),(238,322),(350,318),(440,345)])
    road(2.65,[(-683,55),(-551,71),(-408,131),(-336,130),(-211,90),(-90,83),(0,98),(93,118),(168,112),(252,78),(305,54),(350,45),(411,54),(537,83),(678,89)])
    road(2.8,[(-671,-87),(-550,-66),(-433,-85),(-337,-99),(-206,-88),(-122,-58),(-62,-55),(0,-72),(65,-67),(144,-60),(230,-81),(312,-103),(341,-92),(450,-74),(525,-104),(670,-117)])
    road(2.05,[(-569,683),(-523,530),(-456,459),(-321,405),(-156,389),(-32,374),(69,403),(233,428),(385,411),(486,414),(673,491)])
    road(2.6,[(-173,394),(-131,259),(-113,192),(-129,128),(-130,86),(-184,60)])
    road(1.95,[(-409,290),(-431,234),(-409,131),(-433,67)])
    road(2.8,[(138,288),(193,226),(188,166),(207,93)])
    road(3.25,[(-172,-203),(-159,-279),(-132,-320),(-56,-329),(17,-330),(105,-317),(166,-290),(286,-295),(343,-287),(436,-299),(552,-333),(695,-374)])
    road(2.75,[(-205,-88),(-152,-116),(-84,-134),(-42,-134),(0,-128),(82,-126),(144,-136),(235,-163),(330,-144),(441,-126)])
    road(2.45,[(-82,-50),(-74,-94),(-82,-135),(-78,-216),(-77,-265),(-57,-329)])
    road(2.55,[(94,-61),(76,-131),(80,-212),(70,-281),(65,-324),(90,-417),(219,-505),(264,-655)])
    road(2.1,[(-127,-266),(-77,-265),(-5,-272),(70,-281),(146,-276)])
    road(2.0,[(-597,-558),(-471,-460),(-380,-425),(-243,-427),(-98,-463),(73,-450),(181,-434),(329,-491),(449,-522),(657,-551)])
    road(2.15,[(-479,-459),(-482,-338),(-514,-176),(-550,-66)])
    road(2.2,[(460,171),(543,144),(614,159),(681,193)])
    road(2.3,[(266,-151),(270,-225),(268,-295),(285,-384),(329,-491)])
    road(2.4,[(-259,-229),(-250,-168),(-270,-102)])
    road(2.4,[(-332,-128),(-384,-121),(-433,-85)])
    road(2.2,[(145,-136),(163,-226),(166,-290),(181,-435)])
    # Rail spur on an embankment approaching the elevator from the east.
    road(2.3,[(322,-255),(405,-253),(486,-260),(566,-302),(688,-315)],4)
    for a,b,rx,rz in [(0,-215,23,17),(330,-214,21,16),(-327,261,24,19),(-331,-225,14,13),(-19,270,18,16),(350,318,20,22)]:
        s=section(a,b,rx+9,rz+9)
        roads[s]=np.maximum(roads[s],(1-np.hypot((x[s]-a)/rx,(z[s]-b)/rz))*min(rx,rz))

roads_and_rails()
river=np.abs(z-flood(x))
bank=river-width(x)
ford=ease(np.maximum(22-np.abs(x+345),20-np.abs(x-350))/8)
main=ease((49-np.abs(x))/41)
range_mask=ease((182-np.abs(x-350))/96)*ease((212-np.abs(z-199))/73)
ground=(2.6+np.minimum(river,395)*.036
        +30*ellipse(-348,-293,146,153)+8*ellipse(-189,-128,72,60)
        +13*ellipse(228,-317,177,113)+18*ellipse(468,-133,105,87)
        +19*ellipse(-264,271,155,163)+7*ellipse(-152,88,57,67)
        +15*ellipse(200,188,91,109)+12*ellipse(493,399,140,132)
        +29*ellipse(-550,434,128,122)+23*ellipse(606,-483,170,180)
        +11*ellipse(-8,-476,117,122)+26*ellipse(174,566,198,169)
        +14*ellipse(-555,-247,102,156)+9*ellipse(549,51,85,92)
        +7*ellipse(542,223,104,67)+21*ellipse(-434,-640,158,161)
        +6*ellipse(-99,174,46,41)+4*ellipse(81,234,43,37)
        +5*ellipse(126,-117,56,38))
high=noise(70,336)
mid=noise(20,88)
low=noise(6,112)
rough=noise(2.1,301)
edges=ease((-roads+1)/8)
ground+=(2.45*high+.84*mid*edges)*ease((river-23)/55)
ground=np.maximum(ground,1.4+.018*river)
ground=blend(ground,3.25+.036*np.maximum(np.abs(z)-35,0)+.24*mid*edges,main)
ground=blend(ground,3.6+(z-60)*.032,range_mask)
ground+=(.18*low+.046*rough)*(.08+.92*edges)*(1-.75*range_mask)
ground=blend(-1.85+.07*mid,ground,ease((bank+7+low*.5)/24))
ground=blend(ground,-.34+.04*low+.015*rough+np.maximum(river-13,0)*.119,ford*ease((68-river)/29))
terrace=ease((20-np.abs(x))/10)*ease((np.abs(z)-22)/9)
ground=blend(ground,3.25+.036*np.maximum(np.abs(z)-35,0),terrace)
ground+=.1*ease((roads+1)/3)*ease((river-35)/8)
ground=ground.astype('f')

def h(a,b):
    return float(ground[min(max(round(b+R),0),SIZE-1),min(max(round(a+R),0),SIZE-1)])
def rd(a,b):
    return float(roads[min(max(round(b+R),0),SIZE-1),min(max(round(a+R),0),SIZE-1)])

# Property record: kind / x / z / base elevation / half-width / half-depth /
# height / yaw in radians / seed / auxiliary (wire terminus or style).
props=[]
lots=[]
def item(kind,a,b,w,d,t,yaw=0,y=None,aux=-1):
    if y is None:y=h(a,b)
    props.append((kind,a,b,y,w/2,d/2,t,yaw,rand.randrange(65535),aux))
    if kind<=STONE or kind in (CHIMNEY,CART):
        lots.append((a,b,w*.5,d*.5,m.cos(yaw),m.sin(yaw)))
    return len(props)-1
def occupied(a,b,rad):
    for aa,bb,w,d,c,s in lots:
        u,v=a-aa,b-bb
        if abs(u)>w+d+rad or abs(v)>d+w+rad:continue
        if abs(u*c-v*s)<w+rad and abs(u*s+v*c)<d+rad:return True
    return False
def protected(a,b):
    return (262<a<438 and 61<b<338) or (abs(a)<9 and -225<b<301) or any((a-u)**2+(b-v)**2<95 for u,v in NAMES)
def building(k,a,b,w,d,t,yaw=0,aux=-1):
    # Cut and fill an actual level foundation; cap grades uphill.
    sec=section(a,b,w+d+5,d+w+5)
    u,v=x[sec]-a,z[sec]-b
    c,s=m.cos(yaw),m.sin(yaw)
    f=ease(1-np.maximum(np.abs(u*c-v*s)-w/2,np.abs(u*s+v*c)-d/2)/6)
    y=h(a,b)
    ground[sec]=blend(ground[sec],y,f)
    return item(k,a,b,w,d,t,yaw,y,aux)
def fence(a,b,u,v,wall=False,style=0):
    length=m.hypot(u-a,v-b)
    n=max(1,round(length/(6.8 if wall else 4.2)))
    yaw=m.atan2(b-v,u-a)
    for i in range(n):
        cx=a+(u-a)*(i+.5)/n
        cz=b+(v-b)*(i+.5)/n
        if rd(cx,cz)>-1.6 or protected(cx,cz) or occupied(cx,cz,.36):continue
        item(WALL if wall else FENCE,cx,cz,length/n+.055,.55 if wall else .16,(1.86 if style else 1.4) if wall else (1.58 if style else 1.14),yaw,aux=style)
def poles(coords):
    prev=-1
    for a,b in coords:
        if protected(a,b) or occupied(a,b,.6) or rd(a,b)>-.25:prev=-1;continue
        id=item(POLE,a,b,.36,.36,7.65,r(-.06,.06))
        if prev>=0:
            props[prev]=(*props[prev][:-1],id)
        prev=id
def tree(a,b,kind=None,scale=1,force=False):
    if abs(a)>635 or abs(b)>635 or protected(a,b) or h(a,b)<-.08 or rd(a,b)>-1.75:return
    if not force and occupied(a,b,1.75):return
    if kind is None:kind=choice((OAK,OAK,FIR,FIR,HAZEL))
    ht={OAK:11.8,FIR:16.,POPLAR:17.,APPLE:5.9,HAZEL:2.34}[kind]*scale*r(.74,1.24)
    w=ht*{OAK:.042,FIR:.024,POPLAR:.025,APPLE:.05,HAZEL:1.27}[kind]
    return item(kind,a,b,w,w,ht,r(-3.14,3.14))
def lot(k,a,b,style=0):
    if k==HOUSE:return building(k,a,b,r(10,15),r(7.5,9.8),choice((6.9,7.5,9.8,10.1)),r(-.15,.15)+style*m.pi/2)
    if k==BARN:return building(k,a,b,r(14,20),r(8,11),r(7.2,9.1),r(-.15,.15)+style*m.pi/2)
    if k==SHED:return building(k,a,b,r(5,8),r(4,5.8),r(3.9,5.2),r(-.15,.15)+style*m.pi/2)
    return item(k,a,b,r(7,10),r(3.8,5),r(2.6,3.45),r(-.16,.16)+style*m.pi/2)

def settlements():
    # Winding centre street, a public square with a bell tower and walled yards.
    for a,b in [(-16,-95),(19,-108),(-26,-116),(-18,-146),(22,-146),(-21,-176),(18,-177),(15,-196),(-38,-196),(36,-197),(-17,-239),(15,-245),(-16,-283),(13,-293),(-59,-147),(52,-145),(-57,-185),(56,-176),(-52,-234),(50,-237),(51,-266),(-59,-280),(-57,-299),(43,-311),(103,-197),(118,-238),(-101,-233),(-117,-183),(-130,-221),(-150,-192),(-27,-316)]:
        lot(HOUSE,a,b,int(abs(a)<25))
    building(CHURCH,-34,-241,12.4,12.4,25.2,-.06)
    building(HOUSE,-36,-260,12,20,11.8,-.06,8)
    building(BARN,-47,-92,19.5,11,8.4,-.19)
    for a,b in [(-52,-118),(64,-99),(109,-146),(96,-250),(50,-292),(-99,-158),(-97,-298),(-114,-255),(142,-196),(-115,-110)]:
        lot(BARN,a,b)
    for a,b in [(31,-164),(-37,-147),(-36,-176),(-41,-107),(48,-113),(-59,-166),(58,-200),(-110,-198),(-71,-235),(62,-253),(94,-289),(118,-185),(-18,-258),(29,-277),(28,-232),(-94,-197),(-97,-251)]:
        lot(SHED,a,b)
    for row in [(-22,-81,-58,-72),(11,-90,42,-87),(-12,-140,-39,-140),(11,-113,30,-115),(-67,-163,-28,-164),(10,-182,10,-207),(-13,-200,-27,-199),(-24,-226,-63,-227),(25,-224,58,-225),(-69,-245,-69,-258),(23,-254,65,-256),(-49,-286,-49,-318),(93,-203,142,-202),(-119,-231,-156,-234)]:
        fence(*row,True,rand.randrange(2))
    for row in [(-9,-101,-9,-128),(9,-141,9,-169),(-68,-176,-69,-208),(42,-180,39,-205),(69,-146,68,-206),(94,-173,140,-170),(-61,-227,-60,-255),(-28,-275,-29,-309),(46,-300,14,-304),(-133,-166,-88,-176),(30,-96,34,-121),(-101,-94,-157,-87),(113,-115,169,-125)]:
        fence(*row,False,rand.randrange(2))
    # West orchards, hillside wine barns and landing stage.
    for a,b in [(-367,-212),(-308,-244),(-354,-266),(-301,-132),(-272,-205),(-372,-151),(-312,-64),(-413,-182),(-476,-282),(-369,-87)]:
        lot(HOUSE,a,b)
    for a,b in [(-364,-232),(-301,-264),(-279,-176),(-373,-173),(-382,-72),(-287,-109),(-386,-287),(-434,-201),(-234,-239)]:
        lot(BARN,a,b)
    for a,b in [(-346,-190),(-314,-199),(-354,-122),(-364,-54),(-324,-246),(-310,-79),(-404,-225)]:
        lot(SHED,a,b)
    for row in [(-348,-206,-351,-168),(-277,-151,-310,-153),(-350,-55,-376,-62),(-305,-211,-297,-174),(-312,-233,-266,-244)]:
        fence(*row,True)
    # Eastern elevator massing, boiler stack, sidings and repair shop.
    building(MILL,299,-249,20,19,30,-.025)
    for a in [286,295,304,313]:
        for b in [-264,-273]:
            building(SILO,a,b,8.6,8.6,r(19.4,20.1),0)
    building(CHIMNEY,319,-276,4.2,4.2,35)
    building(MILL,355,-235,34,14,12,-.025)
    building(MILL,390,-238,22,14,10.8,.01)
    building(BARN,305,-187,28,14,9.6,.07)
    for a,b in [(281,-194),(358,-173),(378,-191),(391,-275),(398,-143),(310,-98),(362,-77),(325,-55),(421,-189)]:
        lot(HOUSE,a,b)
    for a,b in [(350,-285),(371,-274),(391,-159),(372,-50),(294,-129),(257,-211),(295,-74)]:
        lot(BARN,a,b)
    for a,b in [(321,-236),(383,-173),(281,-170),(347,-151),(359,-119),(381,-93),(325,-80),(405,-221)]:
        lot(SHED,a,b)
    for row in [(311,-227,321,-225),(336,-222,396,-219),(338,-195,397,-189),(282,-204,311,-202),(369,-107,387,-75),(342,-54,325,-47)]:
        fence(*row,True,1)
    # Southern staging lanes, lumber yard, range sheds and a few distant farms.
    building(BARN,-19,275,19,10.6,8.8,1.45)
    building(HOUSE,24,248,14,8.8,7.4,-1.45)
    building(SHED,-20,232,8,5.5,4.7,-.13)
    building(HOUSE,38,181,13.8,8.7,7.8,.13)
    building(BARN,-43,138,18.3,11,9.2,.02)
    building(SHED,-29,126,8.2,5,4.4,.1)
    building(SHED,62,77,7,5,4.4,.16)
    building(HOUSE,-24,63,12,8,7,.2)
    building(SHED,22,42,7.1,4.8,4.6,.19)
    for a,b in [(-305,281),(-338,222),(-370,285),(-381,244),(-291,234),(-359,52),(286,362),(429,353),(221,98),(116,149),(-173,117),(-135,210),(-465,104),(-523,296),(183,403),(94,299),(-232,314)]:
        lot(BARN,a,b)
    for a,b in [(-351,242),(-352,295),(-294,257),(-324,59),(-302,145),(-210,111),(-102,228),(109,132),(186,257),(241,306),(122,310),(212,410),(28,369),(-181,357),(-510,366),(-150,124),(449,52)]:
        lot(HOUSE,a,b)
    for a,b in [(-313,238),(-319,285),(-389,257),(-298,218),(-353,87),(-369,67),(401,358),(239,117),(86,137),(-166,91),(145,248),(-99,93),(-157,222)]:
        lot(SHED,a,b)
    for a,b in [(-347,274),(-361,266),(-360,255),(-311,266),(-304,270),(-328,239),(-365,237),(-339,202),(-379,208),(-295,193),(-363,115),(-323,91),(-369,45),(-332,40),(-19,293),(-20,219),(-27,183),(-22,135),(25,90),(-59,76),(49,215),(125,177),(207,123),(180,289),(248,322),(440,124),(382,-224),(315,-200)]:
        lot(LOGS,a,b,rand.randrange(2))
    for row in [(-9,274,-10,312),(-10,260,-11,224),(9,232,13,184),(17,167,74,174),(-65,153,-11,152),(-11,142,-12,119),(15,123,59,127),(-16,84,-55,79),(-42,58,-53,40),(-305,241,-302,262),(-368,280,-392,280),(-335,80,-326,125),(-326,70,-312,69),(371,55,392,69),(248,303,237,203),(249,194,242,110),(-192,141,-201,253),(-106,199,-102,243),(-228,122,-254,198),(64,338,151,349)]:
        fence(*row,False,rand.randrange(2))
    for row in [(11,261,37,258),(-28,199,-12,200),(11,153,25,155),(-23,75,-11,75),(10,56,34,61),(-15,-42,-42,-45),(17,-62,37,-57),(-332,49,-313,46),(-353,64,-370,70)]:
        fence(*row,True,rand.randrange(2))
    for a,b in [(-543,-437),(-448,-421),(-322,-383),(-210,-400),(-109,-528),(93,-440),(240,-465),(407,-398),(535,-341),(571,-159),(509,222),(361,439),(173,465),(-132,379),(-381,398),(-447,361),(-545,160),(-551,-101),(-539,-263)]:
        lot(HOUSE,a,b)
        if rd(a-22,b+7)<-6:lot(BARN,a-22,b+7)

def furniture():
    # Solid parapets, truss posts and upper chords use independent volumes.
    for side in (-1,1):
        item(BEAM,side*8.68,0,.86,64,1.22,0,3.25,0)
        for i in range(9):
            item(BEAM,side*8.68,-31.6+7.9*i,.67,.68,6.95,0,3.25,1)
        item(BEAM,side*8.68,0,.76,64,.72,0,9.64,2)
        for b in (-30.6,30.6):item(BLOCK,side*8.82,b,1.6,3.8,2.2,0,2.85)
        for b in (-34,34):
            for a in (10.7,14.5):item(BLOCK,side*a,b,3.85,1.55,1.28,0,3.1)
    for b in (-31.6,-15.8,0,15.8,31.6):item(BEAM,0,b,17.1,.47,.58,0,9.58,3)
    poles([(7.9,365),(8,327),(8.65,291),(8.35,257),(7.5,219),(8.7,178),(9.4,139),(8.8,101),(8.7,65),(9.1,37)])
    poles([(9,-37),(8.3,-66),(8.4,-103),(7.5,-137),(7.4,-170),(8.5,-201),(7.1,-229),(5.6,-264),(4,-300),(-6,-333)])
    poles([(-380,-200),(-351,-211),(-319,-220),(-285,-225),(-248,-221),(-220,-212),(-186,-199),(-146,-194),(-110,-199),(-71,-210),(-38,-209),(-8,-207)])
    poles([(19,-206),(53,-205),(88,-205),(122,-208),(162,-218),(196,-220),(227,-222),(258,-218),(293,-212),(321,-208),(356,-206),(394,-199),(429,-200),(465,-211)])
    poles([(-360,259),(-326,252),(-297,256),(-251,265),(-211,271),(-174,263),(-139,254),(-106,244),(-71,243),(-35,252)])
    poles([(-351,38),(-353,68),(-349,103),(-340,135),(-327,169),(-317,207),(-326,241),(-342,268),(-364,305)])
    for a,b in [(24,285),(30,214),(-64,200),(-92,168),(92,224),(-232,188),(-243,-142),(202,-185),(-429,144),(-391,-113),(-270,-263),(-312,-175),(-188,-154),(-200,-285),(161,-62),(120,-100),(55,149),(72,41),(146,131),(-69,48),(44,-42),(237,235),(145,340),(416,47)]:
        for i in range(rand.randrange(2,6)):
            u,v=a+r(-14,14),b+r(-13,13)
            if rd(u,v)<-2.2 and not occupied(u,v,2) and not protected(u,v):
                item(HAY,u,v,r(2.4,3.75),r(2.3,3.4),r(2,3.1),r(-.42,.42))
    for k,a,b,y,w,d,t,yaw,seed,aux in props[:]:
        if k not in (BARN,SHED,MILL,LOGS,HOUSE):continue
        for j in range(rand.randrange(1,5)):
            u,v=r(-w,w),choice([-1,1])*(d+r(1,3))
            ax=a+u*m.cos(yaw)+v*m.sin(yaw)
            bz=b-u*m.sin(yaw)+v*m.cos(yaw)
            if rd(ax,bz)>-.95 or protected(ax,bz) or occupied(ax,bz,.7):continue
            typ=choice((BOX,BOX,DRUM,CART))
            sz={BOX:(1.27,1.1,r(.87,1.38)),DRUM:(.76,.76,1.14),CART:(3.3,1.8,1.76)}[typ]
            if typ==CART and occupied(ax,bz,1.7):continue
            item(typ,ax,bz,*sz,yaw+r(-.3,.3))
    for a,b in [(-46,242),(63,204),(59,159),(-27,116),(37,68),(-150,77),(-242,58),(-379,48),(-306,101),(-327,174),(-364,199),(-422,320),(166,183),(238,133),(256,282),(182,-121),(242,-55),(-57,-81),(-69,-125),(-171,-104),(-228,-148),(-291,-60),(-372,-41),(-398,-146),(-421,-222),(-122,-245),(-18,-344),(202,-354),(331,-352),(361,-114),(429,-90),(456,188),(472,283),(-518,-288),(535,-320)]:
        for i in range(rand.randrange(3,7)):
            u,v=a+r(-9,9),b+r(-9,9)
            if rd(u,v)>-3 or occupied(u,v,2.2) or protected(u,v):continue
            w=r(2.1,5.4)
            item(STONE,u,v,w,w*r(.65,1.25),w*r(.49,.79),r(-3,3))

def groves():
    # Hand-positioned near field silhouettes frame the view along the road.
    for a,b,k in [(-12,280,POPLAR),(-13,258,OAK),(-18,247,POPLAR),(-23,245,POPLAR),(16,271,OAK),(31,255,FIR),(36,254,FIR),(-18,229,OAK),(-15,217,HAZEL),(-14,211,HAZEL),(14,236,HAZEL),(18,221,POPLAR),(15,200,OAK),(22,196,HAZEL),(-14,177,POPLAR),(-15,169,POPLAR),(15,141,HAZEL),(-15,129,OAK),(-12,110,HAZEL),(19,95,POPLAR),(15,86,POPLAR),(-16,69,POPLAR),(-20,44,OAK),(27,46,POPLAR),(-27,-38,POPLAR),(22,-52,OAK),(16,-47,HAZEL),(-16,-82,OAK),(29,-116,FIR),(20,-201,POPLAR),(-32,-208,POPLAR)]:
        tree(a,b,k,1,True)
    for a,b,w,d,yaw in [(-412,-261,52,77,-.29),(-296,-160,59,68,.33),(-376,-115,62,43,-.12),(-270,-202,62,36,.27),(-142,-274,45,53,.08)]:
        for u in np.arange(-w/2,w/2,9.3):
            for v in np.arange(-d/2,d/2,9.2):
                if r(0,1)<.145:continue
                tree(a+u*m.cos(yaw)+v*m.sin(yaw)+r(-.7,.7),b-u*m.sin(yaw)+v*m.cos(yaw)+r(-.6,.6),APPLE)
    for a,b,u,v in [(-357,108,-329,194),(-315,83,-272,61),(-232,135,-204,248),(-178,165,-139,206),(-138,82,-186,48),(-159,228,-187,303),(-75,121,-69,227),(48,243,91,285),(70,146,63,222),(97,78,152,156),(211,198,211,254),(249,160,254,293),(-205,-166,-248,-196),(-215,-106,-199,-204),(-310,-314,-410,-351),(-31,-321,-99,-332),(41,-151,43,-193),(-70,-157,-64,-102),(118,-158,126,-213),(231,-103,290,-147),(278,-241,279,-303),(367,-57,416,-91),(446,131,452,268),(387,345,242,375),(-327,291,-172,313),(-232,344,-120,392)]:
        for f in np.arange(0,1,4.9/m.hypot(a-u,b-v)):
            if r(0,1)<.21:continue
            tree(a+(u-a)*f+r(-1.8,1.8),b+(v-b)*f+r(-1.7,1.7),choice((POPLAR,HAZEL,HAZEL,OAK)))
    for i in range(468):
        a=r(-630,630)
        b=flood(a)+choice((-1,1))*(width(a)+r(2,14))
        if min(abs(a),abs(a+345),abs(a-350))<24:continue
        tree(a,b,choice((POPLAR,OAK,HAZEL,HAZEL)),r(.71,1.0))
    patches=[(-431,302,71,130,195),(-260,330,63,109,136),(-420,176,36,86,95),(-261,176,66,42,57),(-235,244,37,32,29),(-192,191,26,53,33),(-112,133,32,28,20),(139,193,33,40,34),(205,157,40,32,22),(207,295,40,35,14),(-506,-139,60,85,86),(-231,-309,53,53,41),(204,-268,34,34,27),(396,-129,24,42,17),(135,-304,34,47,26),(536,232,70,144,95),(119,391,77,58,53),(-168,484,133,65,115),(-473,-434,101,83,108),(8,-455,118,57,75),(300,-459,95,69,69),(552,-364,85,133,105),(-572,92,38,54,21),(-556,472,88,133,145),(430,479,142,105,192),(-380,-556,133,66,119),(12,585,166,80,148),(144,-592,200,51,136)]
    for a,b,w,d,n in patches:
        for i in range(n):
            t=r(0,6.283)
            e=r(.045,1.15)**.58
            tree(a+w*e*m.cos(t),b+d*e*m.sin(t),choice((FIR,FIR,FIR,OAK,OAK,HAZEL)),r(.79,1.21))
    for i in range(260):
        a,b=r(-230,224),r(-300,315)
        if abs(a)<23:continue
        tree(a,b,choice((OAK,HAZEL,HAZEL,POPLAR)),r(.67,1.17))

settlements()
# Smooth sharp transitions between cut foundations and the natural terrain.
# A grade-limited envelope avoids artificial cliffs alongside the roads.
def grades():
    global ground
    f=ground.copy()
    for _ in range(18):
        g=ndi.minimum_filter(f,size=3)+.33
        b=ndi.maximum_filter(f,size=3)-.33
        f=np.minimum(g,np.maximum(b,f))*.5+np.maximum(b,np.minimum(g,f))*.5
    ground=blend(ground,f,ease((river-24)/20))
    ground=blend(ground,ndi.gaussian_filter(ground,2.2),ease((roads+6)/5)*ease((river-35)/12)*.85)
    for i,(k,a,b,y,w,d,t,p,sd,aux) in enumerate(props):
        props[i]=(k,a,b,h(a,b),w,d,t,p,sd,aux)
grades()
furniture()
groves()
def road_silhouettes():
    # Keep trees outside the clear lane, including the enlarged hardstand.
    for a,b,k,ht in [(-11.6,282,POPLAR,15.2),(-12.7,256,OAK,12.6),(13.4,268,OAK,12.7),
                     (-16.4,305,FIR,18.8),(-10.8,303,HAZEL,2.2),(17.6,242,HAZEL,2.6),
                     (-10.8,286,HAZEL,2.2),(-12.1,252,HAZEL,1.9),(19.7,280,POPLAR,16.7)]:
        w=ht*{OAK:.042,FIR:.024,POPLAR:.025,HAZEL:1.18}[k]
        item(k,a,b,w,w,ht,r(-3,3))
    def connect(points):
        ids=[]
        for a,b in points:
            match=next((i for i,(k,u,v,*_) in enumerate(props) if k==POLE and abs(a-u)+abs(b-v)<.01),-1)
            if match>=0:ids.append(match)
            else:ids.append(item(POLE,a,b,.36,.36,7.65,r(-.05,.05)))
        for a,b in zip(ids[:-1],ids[1:]):props[a]=(*props[a][:-1],b)
    connect([(7.9,365),(8,327),(8.65,291),(8.35,257),(7.5,219),(8.7,178),(9.4,139),(9.1,108),(8.7,65),(9.1,37)])
    connect([(9,-37),(8.3,-66),(8.4,-103),(7.5,-137),(7.4,-170),(8.5,-201),(7.1,-229),(5.6,-264)])
road_silhouettes()
def save():
    # Simulation uses the same vertices as the close terrain mesh.
    traction=np.maximum(67,np.minimum(89,79+mid*3+high*3+low*1.4))
    traction=blend(traction,57,ease((6-bank)/6))
    traction=blend(traction,106,ease((roads+.3)/1.25))
    traction[roads>=.1]=np.maximum(traction[roads>=.1],97)
    traction[ground<0]=45
    bed=ground.copy()
    bed[(np.abs(x)<9.1)&(np.abs(z)<=32)]=3.25
    # Row spans give resolve() exact one-step projections on a deep bank.
    lo=np.empty(SIZE,'f')
    hi=np.empty(SIZE,'f')
    for i in range(SIZE):
        cells=np.flatnonzero(bed[:,i]<-.68)
        if len(cells):
            lo[i]=cells[0]-R-.5
            hi[i]=cells[-1]-R+.5
        else:lo[i],hi[i]=4000,-4000
    with (BASE/'river.bin').open('wb') as out:
        out.write(struct.pack('<4I',0x53414646,SIZE,len(props),1))
        ground.astype('<f').tofile(out)
        (traction.astype('u1')+128*((roads>=-.02).astype('u1'))).tofile(out)
        lo.tofile(out)
        hi.tofile(out)
        np.asarray(props,'<f').tofile(out)
        peak=ndi.maximum_filter(bed,size=19)[8:-1:16,8:-1:16]
        np.maximum(peak,.001).astype('<f').tofile(out)
        # 4 m route grid. Dynamic solids are rasterised in Land at startup.
        gy,gx=np.gradient(ground)
        cost=1.37+np.minimum(.7,np.hypot(gy,gx)**2*3)
        cost[roads>=-.3]=1.17
        cost[roads>.8]=1.
        cost[ground<.02]=1.86
        cost[(np.abs(x)<8.3)&(np.abs(z)<=32)]=1
        cost[ndi.minimum_filter(bed,size=7)<-.68]=0
        cost[40:-40:4,40:-40:4].astype('<f').tofile(out)
    print('Basin:',len(props),'props.',(BASE/'river.bin').stat().st_size,'bytes')
    np.savez(BASE/'lab/survey.npz',h=ground,roads=roads,axis=axis,track=track,grade=grade,props=np.asarray(props,'f'),high=high,low=low,mid=mid,rough=rough,bank=bank)
    survey()
def survey():
    j=np.s_[40:-40,40:-40]
    sz=1200
    # Cartographic hillshade, warm linen highlights, older blue-green ink.
    yz,yx=np.gradient(ndi.gaussian_filter(ground,2.6))
    val=24*(yx+yz)*2.3 + mid*3 + rough*3 + high*4
    ink=np.dstack([165+val,160+val,126+val])
    ink-=np.exp(-(ground/2.)**2)[:,:,None]*np.array([46,23,4])
    ink-=np.maximum(0,(.43-np.abs((ground+3.5)%7-3.5)))[:,:,None]*35
    ink[ground<-.015]=[87,122,127]
    ink[roads>-.65]=[111,94,76]
    ink[roads>.4]=[207,186,140]
    ink[(roads>-.6)&(grade==4)]=[81,73,68]
    ink[(np.abs(x)<9.1)&(np.abs(z)<=32)]=[212,196,154]
    im=Image.fromarray(np.clip(ink[j],0,255).astype('uint8')).resize((sz*2,sz*2))
    pen=ImageDraw.Draw(im,'RGBA')
    def pt(u,v):return (2*(u+600),2*(v+600))
    for trees in [True,False]:
        for k,a,b,y,w,d,t,p,sd,aux in props:
            if trees and k in (OAK,FIR,POPLAR,APPLE,HAZEL):
                rad=t*(.19 if k in (FIR,POPLAR) else .34)
                pen.ellipse([pt(a-rad,b-rad),pt(a+rad,b+rad)],fill=(52,82,68,169))
                pen.ellipse([pt(a-rad,b-rad),pt(a+.5*rad,b+.5*rad)],fill=(100,117,80,150))
            if trees or k not in STRONG+(SHED,):continue
            c,s=m.cos(p),m.sin(p)
            rect=[pt(a+u*c+v*s,b-u*s+v*c) for u,v in ((-w,-d),(w,-d),(w,d),(-w,d))]
            pen.polygon(rect,fill=(112,78,57,238) if k<=MILL else (90,83,70,211),outline=(65,59,51,238))
    im=im.resize((sz,sz),Image.Resampling.LANCZOS)
    im.save(BASE/'map.bin',format='PNG')
    im.save(BASE/'lab/overview.png')
if __name__=='__main__':save()
