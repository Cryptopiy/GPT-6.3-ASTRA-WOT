"""Personal kit, drop-forged recovery hardware and armour trim. Local Y up."""
from craft import *
strap='4d4431'; leather='846146'; metal='767267'; steel='484742'; brass='a3966d'
rope='77766b'; dark='292c28'; cloth='9d8967'; coal='32332f'; red='974d39'; enamel='d3c79f'
def can(m,p,R,c):
    def point(x,y,z):return p+R@V(x,y,z)
    m.bevel(p,(.34,.413,.159),c,.034,R,.57)
    for z in (-.081,.081):
        for s in [-1,1]:
            m.plank(point(s*-.109,-.134,z),point(s*.109,.134,z),.015,.011,tint(c,1.14))
        m.box(point(0,.017,z),(.067,.099,.018),c,R)
    for y in [-.13,.0]:m.box(point(0,y,.087),(.37,.035,.014),strap,R,.38)
    for z in [-.046,.041]:
        m.line([point(-.064,.194,z),point(-.043,.252,z),point(.108,.252,z),point(.15,.193,z)],.012,tint(c,1.06),5)
    m.tube(point(-.104,.199,0),point(-.104,.235,0),.045,steel,8)
    m.box(point(.044,.004,.098),(.047,.036,.011),brass,R,.69)
def bag(m,p,width,height,depth,base,rot=I):
    # Hand-stitched bags, pinched under the webbing at two cross sections.
    rings=[];n=14
    for t in [-.98,-.87,-.64,-.574,-.512,-.31,0,.249,.518,.58,.648,.87,.98]:
        k=1.-.23*max(0,(abs(t)-.77)/.21)**2-.116*math.exp(-((abs(t)-.58)*25)**2)
        ring=[]
        for j in range(n):
            a=j*2*pi/n
            def shape(u):return math.copysign(abs(u)**.69,u)
            r=k*(1+.073*sin(5*a+.7*t)+.044*cos(13*t-a))
            ring.append(p+rot@V(t*width/2,shape(cos(a))*height*r/2,shape(sin(a))*depth*r/2))
        rings.append(ring)
    for i,(a,b) in enumerate(zip(rings,rings[1:])):
        for j in range(n):
            q=(j+1)%n
            ns=a[j]-p
            m.face([a[j],b[j],b[q],a[q]],tint(base,.96+.09*sin(j*3.1+i)),ns,.276)
    for s,u in [(-1,0),(1,-1)]:
        m.face(rings[u],tint(base,.86),rot@X*s,.27)
        v=rings[3 if s==-1 else 9]
        m.line(v+[v[0]],.017,strap,5,.33)
        m.box(p+rot@V(s*width*.287,.028,depth*.464),(.049,.042,.019),brass,rot,.7)
def shackle(m,p,s=1):
    for k in [-1,1]:m.box(p+V(k*.059,.02,0),(.048,.123,.141),steel)
    m.tube(p-X*.109,p+X*.109,.033,metal,8,mat=.74)
    m.tube(p-X*.102,p-X*.123,.043,steel,6,mat=.67)
    m.hoop(p+V(0,-.079,.057),X,.082,.021,metal,12,6,.73)
def deck(heavy):
    m=Mesh()
    green='777045' if heavy else '565e47'
    for side in [-1,1]:
        shackle(m,V(.921*side,.981,3.027))
        shackle(m,V(1.014*side,1.015,-3.033))
        # Different packs on each rear corner, clear of the traversing turret.
        at=V(side*1.445,1.585,2.127)
        if (side<0)==heavy:
            m.box(at+V(0,-.021,.1),(.423,.056,.574),steel)
            for j in range(2):can(m,at+V(0,.206,-.061+j*.193),ry(side*.032),green if j==0 else tint(green,1.24))
            m.box(at+V(0,.185,.231),(.424,.046,.032),strap)
        else:
            bag(m,at+V(0,.119,.019),.905,.334,.394,cloth if heavy else '827459',ry(side*1.562))
            m.box(at+V(.215*side,.024,.012),(.034,.069,1.113),steel)
        m.bevel((side*1.23,1.367,2.997),(.124,.119,.12),steel,.01)
        m.tube((1.233*side,1.367,3.05),(1.233*side,1.367,3.064),.036,metal,6,mat=.79,smooth=False)
        m.box((side*1.41,.929,3.186),(.416,.054,.024),enamel,mat=.48)
        if heavy:
            for j in range(6):
                z=-2.51+j
                m.box((side*1.719,.968,z),(.027,.033,.88),steel)
                m.box((side*1.713,1.016,z),(.021,.059,.21),tint(green,1.41))
                for a in [-1,1]:m.tube((1.713*side,.955,z+.346*a),(1.741*side,.955,z+.346*a),.022,metal,6,mat=.74)
    # Two overlapping tow ropes, with individually bound eyelets on the rear armour.
    for n in [0,1]:
        path=[]
        for j in range(29):
            t=j/28.
            arch=sin(t*pi)
            path.append(V(-1.19+t*2.38,1.053-.17*arch+.061*n+.029*sin(t*7.+n),3.137+.021*arch+.008*sin(11*t)))
        m.line(path,.019,rope if n else metal,6,.71)
        for i,point in enumerate([path[0],path[-1]]):
            m.hoop(point+X*(1 if i else -1)*.054,Z,.061,.018,metal,12,5,.71)
            m.tube(point-X*.035,point+X*.035,.024,coal,8)
    m.box((0,1.083,3.185),(.052,.32,.033),strap)
    m.box((0,1.034,3.208),(.072,.062,.018),brass,mat=.78)
    # Smaller inspection panels and bay fasteners between engine slats.
    for side in [-1,1]:
        for j in range(5):
            m.tube((side*1.075,1.724,1.774+j*.212),(side*1.075,1.762,1.774+j*.212),.026,metal,6,mat=.73,smooth=False)
        for j in range(6):
            m.box((side*1.021,1.752,1.942+j*.132),(.022,.013,.051),tint(green,1.25))
    m.save('pack_b' if heavy else 'pack_a')
def turret(heavy):
    m=Mesh()
    z=1.672 if heavy else 1.839
    for sign in [-1,1]:
        # Riveted strap ends either side of the painted crew number.
        m.box((sign*.461,.436,z+.022),(.048,.384,.039),strap)
        m.bevel((sign*.461,.416,z+.049),(.072,.084,.029),metal,.01,mat=.77)
        m.box((sign*.461,.416,z+.067),(.045,.036,.018),dark)
        for k in range(3):
            m.box((sign*.691,.421+k*.036,z+.022),(.209,.018,.009),tint(enamel,.79),mat=.34)
        s=sign
        m.tube((s*1.065,.218,.60),(s*1.152,.282,.941),.031,steel,8)
        m.tube((s*1.152,.282,.941),(s*.854,.306,1.398),.031,steel,8)
        for i in (0,1,2):
            u=s*(.61+.15*i)
            m.box((u,.267,z+.026),(.097,.041,.028),steel)
    if heavy:
        bag(m,V(-.54,1.14,.854),.762,.29,.41,'847451',ry(-.11))
    else:
        m.bevel((.382,1.083,.928),(.32,.14,.19),steel,.016)
        m.bevel((.382,1.145,.964),(.291,.049,.221),tint(steel,1.42),.018)
        m.box((.382,1.111,1.024),(.229,.049,.012),'365655',mat=.86)
    m.save('basket_b' if heavy else 'basket_a')
for heavy in (False,True):
    deck(heavy)
    turret(heavy)
