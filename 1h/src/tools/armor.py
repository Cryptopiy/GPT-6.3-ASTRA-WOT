"""Original fictional tracked vehicles for Iron Vale."""
from craft import *
import sys
METAL='646359'
BOLT='918e79'
COVER='383f38'
DARK='232526'
GRIME='332e29'
RUBBER='292927'
TRACK='514c40'
EDGE='857e6c'
GLASS='364a4c'
TIMBER='85613b'
RUST='6e4531'
CLOTH='706446'
PAINT='737654'
SHADOW='434a37'
LIGHT='8b8b67'

def setup(foe):
    global PAINT,SHADOW,LIGHT,CLOTH
    if foe:PAINT,SHADOW,LIGHT,CLOTH='83755b','534e3d','a29474','565342'
    else:PAINT,SHADOW,LIGHT,CLOTH='707553','444939','8a8c67','7a7056'

def nut(m,p,axis,r=.028,c=BOLT):
    m.tube(p,p+axis*r*.6,r,c,6,mat=.76,smooth=False)

def lifting(m,p,R,r=.092):
    p=arr(p)
    m.box(p,(r*3,.047,r*.94),SHADOW,R)
    prev=None
    for i in range(9):
        t=i*pi/8
        point=p+R@V(cos(t)*r,sin(t)*r+.013,0)
        if prev is not None:m.tube(prev,point,r*.28,PAINT,6,caps=False)
        prev=point

def grab(m,p,w,R=I,c=METAL,th=.012):
    p=arr(p)
    m.line([p+R@V(x,y,0) for x,y in ((-w/2,0),(-w/2,.045),(-w/2+.022,.065),(w/2-.022,.065),(w/2,.045),(w/2,0))],th,c,6)

def hatch(m,p,r,raised=False):
    p=arr(p)
    m.tube(p-.014*Y,p+.035*Y,r+.042,SHADOW,24)
    if raised:
        m.tube(p+.03*Y,p+.22*Y,r,PAINT,24,r*.92)
        for i in range(8):
            R=ry(i*pi/4)
            q=p+R@V(0,.132,r*.91)
            m.box(q,(.152,.07,.038),GRIME,R)
            m.box(q+R@V(0,.002,.022),(.118,.041,.014),GLASS,R,.8)
        p=p+.19*Y
    m.tube(p+.03*Y,p+.073*Y,r,PAINT,28,r*.974)
    m.tube(p+.073*Y,p+.098*Y,r*.974,LIGHT,28,r*.93)
    m.tube(p+.098*Y,p+.107*Y,r*.93,PAINT,28)
    grab(m,p+V(0,.106,.03),.185,c=LIGHT)
    for s in [-1,1]:
        m.box(p+V(s*r*.46,.107,r*.76),(.1,.064,.122),SHADOW)
        m.tube(p+V(s*r*.46-.06,.128,r*.86),p+V(s*r*.46+.06,.128,r*.86),.034,PAINT,9)
    for i in range(8):
        nut(m,p+V(cos(i*pi/4)*r*.8,.107,sin(i*pi/4)*r*.8),Y,.017,METAL)

def stowage(m,p,w,h,d,R=I):
    p=arr(p)
    m.bevel(p,(w,h,d),SHADOW,.02,R)
    m.bevel(p+R@V(0,h*.31,0),(w+.016,h*.39,d+.016),PAINT,.014,R)
    for s in [-1,1]:
        q=p+R@V(s*w*.31,.02,d*.5+.008)
        m.box(q,(.044,h*.62,.026),COVER,R)
        m.box(q+R@V(0,.018,.018),(.054,.053,.026),EDGE,R,.70)
    grab(m,p+R@V(0,h*.5,0),min(.18,w*.55),R,SHADOW)

def engine(m,foe):
    m.bevel((0,1.738,1.95),(2.03,.09,1.84),SHADOW,.025)
    for s in [-1,1]:
        m.bevel((s*.5,1.787,1.94),(.946,.045,1.74),PAINT,.012)
        m.box((s*.51,1.814,1.87),(.80,.014,1.37),DARK)
        for j in range(14):
            m.box((s*.51,1.833,1.25+j*.094),(.78,.023,.074),tint(PAINT,.89+(.06 if j%2 else 0)),rx(-.39),.57)
        for j in range(4):
            m.box((s*(.195+j*.216),1.861,1.87),(.022,.017,1.43),COVER)
        for i in (-1,1):
            for j in (-1,1):
                nut(m,V(.5*s+i*.409,1.81,1.94+j*.798),Y,.023)
        grab(m,(s*.5,1.822,2.655),.17)
        m.tube((s*.986,1.21,2.96),(s*.986,1.21,3.13),.129,SHADOW,14)
        m.tube((s*.986,1.21,3.13),(s*.986,1.17,3.3),.115,RUST,16,mat=.44)
        m.tube((s*.986,1.17,3.3),(s*.986,1.167,3.311),.091,DARK,16)
        m.bevel((s*.98,1.44,2.988),(.47,.09,.32),PAINT,.02,rx(.04))
        lifting(m,(s*.79,.885,3.045),rx(pi*.5),.102)
        m.box((s*1.31,1.241,3.03),(.225,.19,.077),COVER)
        m.tube((s*1.31,1.266,3.07),(s*1.31,1.266,3.102),.066,'992e1e',12,mat=.76)
    m.bevel((0,1.14,3.01),(1.24,.54,.105),PAINT)
    m.box((0,1.239,3.073),(1.06,.204,.027),COVER)
    for j in range(15):m.box((-.495+j*.071,1.239,3.09),(.018,.20,.025),METAL)
    for s in [-1,1]:
        for a in [-1,1]:nut(m,V(s*.532,1.137+.209*a,3.06),Z)
    # A real log with cut ends and retaining straps across the tail.
    m.tube((-1.285,.78,3.05),(1.285,.775,3.05),.119,'684d37',13,.108,smooth=False)
    for s in [-1,1]:
        m.tube((s*1.285,.778,3.05),(s*1.291,.778,3.05),.093,'b5996a',13)
        m.hoop(V(s*.685,.778,3.05),X,.119,.022,METAL,12,5)
        m.box((s*.685,.79,3.00),(.045,.38,.061),METAL)
    for j in range(6):
        k=j*.48-.9;v=V(0,sin(k),cos(k))
        m.tube(V(-1.25,.78,3.05)+v*.116,V(1.26,.78,3.05)+v*.106,.006,'4d382b',4)

def hull(foe):
    m=Mesh()
    m.loft([contour(.37,.865,-2.42,2.57,.16,.18),contour(.67,1.08,-2.92,2.98,.16,.16),contour(1.25,1.17,-3.09,3.0,.13,.17)],SHADOW)
    m.loft([contour(1.06,1.52,-3.14,3.00,.16,.28),contour(1.16,1.55,-3.14,3.03,.17,.24),contour(1.69,1.23,-2.22 if not foe else -2.65,2.89,.23,.22),contour(1.73,1.21,-2.19 if not foe else -2.62,2.865,.22,.22)],PAINT)
    for s in (-1,1):
        # Track guards and their folded ends.
        for i in range(6):
            z=-2.5+i
            m.bevel((s*1.414,1.175,z),(.564,.073,.981),tint(PAINT,1.02-i*.014),.01)
            m.box((s*1.675,1.124,z),(.046,.112,.986),SHADOW)
            if foe:
                m.bevel((s*1.682,.977,z),(.056,.48,.98),tint(PAINT,.96),.009,rz(s*.02))
            for d in [-1,1]:nut(m,V(s*1.701,1.13,z+d*.39),s*X,.019)
            m.plank((s*1.508,1.205,z-.49),(s*1.236,1.627,z-.49),.04,.052,SHADOW)
        for d in (-1,1):
            m.box((s*1.413,1.038,d*3.086),(.545,.059,.38),PAINT,rx(d*1.08))
            m.box((s*1.414,.857,d*3.166),(.52,.31,.031),RUBBER,rx(-d*.12))
            lifting(m,(s*1.031,1.69,d*1.92),ry(pi*.5),.061)
        # Reinforced suspension arms and return wheels.
        for j in range(5):
            z=-1.905+j*.96
            m.tube((s*.978,.874,z-.246),(s*1.279,.532,z),.121,SHADOW,7)
        for j in range(3):
            z=-1.38+j*1.45
            m.tube((s*1.006,.936,z),(s*1.401,.936,z),.138,DARK,10)
        # Front lighting cage.
        p=V(s*1.247,1.278,-2.855)
        m.box(p,(.255,.167,.185),SHADOW)
        m.tube(p+V(0,.148,.129),p+V(0,.148,-.11),.13,PAINT,16,.114)
        m.tube(p+V(0,.148,-.116),p+V(0,.148,-.13),.092,'acaf93',16,mat=.85)
        for dx in [-.14,.14]:
            m.line([p+V(dx,y,z) for y,z in [(0,-.14),(.26,-.14),(.32,-.09),(.32,.1),(.26,.16),(.08,.16)]],.011,METAL)
        for y in [.124,.2,.32]:m.tube(p+V(-.14,y,-.14),p+V(.14,y,-.14),.009,SHADOW,5)
        stowage(m,(s*1.483,1.392,1.922),1.372,.346,.394,ry(pi*.5*s))
        # Shovel and coiled tow cable on the sponsons.
        m.tube((s*1.545,1.258,-1.961),(s*1.545,1.258,.86),.036,TIMBER,8)
        m.bevel((s*1.545,1.259,-2.104),(.202,.046,.354),METAL,.012)
        for z in [-1.57,-.416,.696]:
            m.box((s*1.545,1.289,z),(.114,.045,.06),COVER)
        m.line([V(s*1.625,1.249,z)+V(0,.046*sin(z*11),0) for z in np.linspace(-1.78,1.08,21)],.017,EDGE,6)
    # Front driver hatch on the sloped plate.
    angle=-.51 if not foe else -.834
    p=V(-.556,1.484,-2.656 if not foe else -2.897)
    R=rx(angle)
    m.bevel(p,(.68,.088,.587),SHADOW,.028,R)
    m.bevel(p+R@V(0,.051,0),(.61,.08,.532),PAINT,.031,R)
    for x in (-.135,.135):
        m.box(p+R@V(x,.124,.077),(.206,.093,.156),COVER,R)
        m.box(p+R@V(x,.153,.004),(.188,.031,.021),GLASS,R)
    for i in range(7):
        m.box((-.68+i*.225,1.073,-3.131),(.193,.274,.13),METAL,rx(-.1))
        m.box((-.68+i*.225,1.081,-3.205),(.184,.056,.027),EDGE)
    m.tube((0,1.717,-.24),(0,1.838,-.24),1.151,SHADOW,28)
    m.hoop(V(0,1.811,-.24),Y,1.117,.034,METAL,32,6)
    engine(m,foe)
    return m

def tower(foe):
    m=Mesh()
    if foe:
        levels=[contour(.04,1.26,-1.26,1.22,.26,.25),contour(.16,1.315,-1.29,1.365,.31,.32),
          contour(1.062,1.06,-1.12,1.166,.237,.32),contour(1.094,1.039,-1.1,1.14,.218,.29)]
    else:
        levels=[contour(.04,1.118,-1.26,1.44,.46,.71),contour(.165,1.295,-1.32,1.56,.565,.82),
          contour(.445,1.305,-1.348,1.55,.593,.837),contour(.945,1.128,-1.182,1.363,.542,.704),
          contour(1.03,1.039,-1.119,1.27,.50,.631),contour(1.044,1.01,-1.09,1.24,.472,.62)]
    m.loft(levels,PAINT)
    roof=levels[-1][0][1]
    m.tube((-.73,.56,-1.232),(.73,.56,-1.232),.458,SHADOW,20)
    m.tube((-.665,.56,-1.261),(.665,.56,-1.261),.442,PAINT,22)
    for s in (-1,1):
        m.tube((s*.708,.56,-1.232),(s*.773,.56,-1.232),.21,PAINT,14)
        for j in range(5):
            a=j*pi*.4
            nut(m,V(s*.773,.56+.148*sin(a),-1.232+.148*cos(a)),X*s)
        for z in [-.506,.652]:
            lifting(m,(s*1.086,roof-.111,z),ry(pi*.5),.077)
        for z in [-.318,.496]:
            grab(m,(s*1.206,.786,z),.39,rz(-pi*.5*s)@ry(pi*.5),SHADOW,.016)
        m.box((s*1.306,.425,.031),(.029,.095,.353),SHADOW)
        for j in range(5):
            nut(m,V(s*1.317,.415,-.116+.06*j),X*s,.012)
        # Smoke canisters.
        for j in range(3):
            p=V(s*(.888+.099*j),.53,-1.085+.157*j)
            axis=unit(V(s*.501,.57,-.88))
            m.tube(p-axis*.135,p+axis*.226,.071,SHADOW,10)
            m.tube(p+axis*.164,p+axis*.232,.079,PAINT,11)
            m.tube(p+axis*.232,p+axis*.244,.06,DARK,11)
        m.tube((s*.823,roof-.009,.612),(s*.823,roof+.091,.612),.089,SHADOW,12)
        m.tube((s*.823,roof+.08,.612),(s*.823,roof+.179,.612),.042,RUBBER,12)
        if s==1:
            m.tube((.823,roof+.157,.612),(.831,roof+2.43,1.09),.013,COVER,6,.006)
            m.sphere((.831,roof+2.43,1.09),(.019,.022,.018),COVER,8,4)
    # Stowage rack, folded tarpaulin and periscope apertures.
    stowage(m,(0,.501,1.58 if not foe else 1.415),1.78,.503,.463)
    for i in range(5):
        p=V(-.77+i*.385,.38,1.827 if not foe else 1.66)
        m.box(p,(.023,.55,.028),METAL)
    for i in range(2):
        m.box((0,.208+.348*i,1.856 if not foe else 1.69),(1.822,.033,.042),SHADOW)
    p=V(.01,.9,1.453 if not foe else 1.321)
    m.tube(p-X*.903,p+X*.87,.179,CLOTH,17,.161)
    for s in (-1,1):
        m.tube(p+X*s*.872,p+X*s*.914,.15,CLOTH,15,.142)
        m.hoop(p+X*s*.914,X,.099,.018,tint(CLOTH,.70),14,5)
        m.tube(p+X*s*.672,p+X*s*.73,.182,COVER,15)
        m.box(p+V(s*.704,0,.183),(.073,.071,.023),METAL)
    hatch(m,(-.434,roof,.289),.354,True)
    hatch(m,(.425,roof,.109),.326,foe)
    m.tube((.28,roof,.8),(.28,roof+.081,.8),.185,SHADOW,17)
    m.tube((.28,roof+.081,.8),(.28,roof+.136,.8),.194,PAINT,17,.161)
    for s in (-1,1):
        m.bevel((s*.492,roof+.073,-.597),(.329,.17,.225),PAINT)
        m.box((s*.492,roof+.102,-.711),(.221,.056,.019),GLASS)
        m.tube((s*.66,roof,-.843),(s*.66,roof+.069,-.843),.062,METAL,10)
    if not foe:
        m.tube((-.855,roof-.029,.085),(-.855,roof+.386,.085),.043,SHADOW,10)
        m.tube((-.855,roof+.386,.394),(-.855,roof+.386,-.177),.052,COVER,10)
        m.bevel((-.855,roof+.425,.074),(.145,.14,.45),METAL,.021)
        m.tube((-.855,roof+.434,-.101),(-.855,roof+.434,-1.08),.032,DARK,10,.021,mat=.69)
        m.tube((-.855,roof+.434,-1.02),(-.855,roof+.434,-1.162),.037,METAL,9)
        m.box((-.98,roof+.371,.098),(.2,.217,.298),SHADOW)
        m.box((-.98,roof+.483,.098),(.207,.04,.315),PAINT)
        for s in (-1,1):
            m.tube((-.855+s*.057,roof+.393,.248),(-.855+s*.057,roof+.451,.492),.016,TIMBER,6)
    return m

def gun(foe):
    m=Mesh()
    def step(a,b,r,s,c):
        m.tube((0,0,-a),(0,0,-b),r,c,18,s,mat=.65)
    step(.759,1.378,.353,.311,SHADOW)
    step(1.341,1.485,.316,.293,PAINT)
    step(1.47,1.688,.224,.19,PAINT)
    step(1.657,1.76,.201,.195,EDGE)
    step(1.752,2.57,.165,.123,PAINT)
    step(2.57,4.214,.122,.094,tint(PAINT,.87))
    step(2.07,2.186,.168,.163,SHADOW)
    step(3.18,3.334,.134,.125,LIGHT)
    step(4.12,4.254,.121,.124,COVER)
    if foe:
        step(4.25,4.65,.145,.141,METAL)
    else:
        for d in [-1,1]:
            m.box((0,d*.113,-4.46),(.203,.061,.419),COVER)
        for z in [4.26,4.46,4.667]:
            step(z-.029,z+.028,.165,.166,METAL)
    step(4.62,4.729,.14,.132,SHADOW)
    step(4.729,4.733,.094,.094,DARK)
    for i in range(10):
        t=i*pi*.2
        nut(m,V(sin(t)*.25,cos(t)*.25,-1.483),-Z,.031)
    return m

def wheel(gear=False):
    m=Mesh()
    def disk(x1,x2,r,c,tip=None,n=20):
        m.tube((x1,0,0),(x2,0,0),r,c,n,tip)
    if not gear:
        disk(-.149,.149,.336,SHADOW)
        disk(-.196,.196,.425,RUBBER,n=24)
        for s in [-1,1]:
            disk(s*.189,s*.209,.421,GRIME,.404,24)
            disk(s*.202,s*.222,.351,METAL,.343,22)
            disk(s*.221,s*.23,.303,SHADOW,.311)
            disk(s*.225,s*.255,.262,PAINT,.174)
            disk(s*.248,s*.285,.127,SHADOW,.114,12)
            disk(s*.28,s*.298,.098,PAINT,.075,12)
            for j in range(8):
                a=j*pi*.25
                q=V(s*.248,.19*sin(a),.19*cos(a))
                nut(m,q,X*s,.022,EDGE)
                a+=.19
                q=V(s*.234,.256*sin(a),.256*cos(a))
                m.tube(q-X*s*.011,q+X*s*.01,.033,DARK,7)
    else:
        disk(-.19,.19,.249,GRIME,n=16)
        for s in [-1,1]:
            disk(s*.123,s*.19,.297,METAL,.293)
            disk(s*.19,s*.203,.245,PAINT,.231)
            disk(s*.201,s*.246,.137,SHADOW,.116)
            disk(s*.244,s*.265,.091,PAINT,n=10)
            for j in range(13):
                a=j*2*pi/13
                q=V(s*.15,.294*cos(a),.294*sin(a))
                m.box(q,(.067,.065,.058),EDGE,rx(a))
                q=V(s*.206,.189*cos(a),.189*sin(a))
                m.tube(q-X*s*.01,q+X*s*.01,.035,GRIME,6)
    return m

def link(quick=False):
    m=Mesh()
    m.box((0,0,0),(.56,.07,.183),TRACK,mat=.61)
    if not quick:
        m.box((0,.038,0),(.51,.042,.048),EDGE,mat=.64)
        for s in (-1,1):
            m.box((s*.261,.026,0),(.038,.071,.137),METAL,mat=.64)
            m.tube((s*.219,-.014,.092),(s*.303,-.014,.092),.035,SHADOW,6,mat=.7)
            m.tube((s*.298,-.014,.092),(s*.317,-.014,.092),.023,EDGE,6,mat=.72)
            m.box((s*.061,-.046,0),(.049,.06,.05),GRIME)
    return m

if __name__=='__main__':
    for foe,suffix in [(False,'_a'),(True,'_b')]:
        setup(foe)
        hull(foe).save('hull'+suffix)
        tower(foe).save('tower'+suffix)
        gun(foe).save('gun'+suffix)
        wheel().save('wheel'+suffix)
        wheel(True).save('idler'+suffix)
    link().save('shoe')
    link(True).save('shoe_lod')
