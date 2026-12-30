"""Architecture of an imaginary valley. Authored façades, materials and small features."""
from craft import *
from scipy.spatial import ConvexHull

STONE='928d79';IRON='514f45';ASH='3c4140';SOOT='343739';RUST='845340'
OAK='70513a';BEAM='624c39';ELM='a18059';SAND='c8be9e';TRIM='c7c0aa'
SLATE='555960';TILE='985940';GLASS='404f52';SILL='8d806a';OLIVE='777755'
random.seed(427)
rand=random.uniform

def box(m,p,s,c,R=I,mat=.33):m.box(p,s,c,R,mat)
def wall(m,p,s,c,R=I):box(m,p,s,c,R,.14)
def stone(m,p,s,c=STONE,R=I):box(m,p,s,c,R,.24)
def glass(m,p,s,c,R=I):box(m,p,s,c,R,.81)
def metal(m,p,s,c,R=I):box(m,p,s,c,R,.67)

def window(m,p,R,tall,frame,shutter,cloth,ruin=False,balcony=False):
    p=arr(p)
    def b(x,y,z,w,h,d,c,mat=.33,r=I):
        box(m,p+R@V(x,y,z),(w,h,d),c,R@r,mat)
    h=tall;w=1.23
    b(0,0,.007,w+.25,h+.22,.061,frame,.24)
    b(0,0,.055,w+.08,h+.05,.047,ASH)
    b(0,0,.088,w-.086,h-.086,.028,'161919' if not ruin else '2d2b27',.32)
    b(0,-h*.5-.076,.123,w+.367,.122,.339,SILL,.24)
    b(0,h*.5+.078,.080,w+.353,.129,.227,frame,.24)
    for j in [-1,1]:b(j*w*.47,0,.117,.044,h,.04,cloth)
    if ruin or h<1.3:
        b(0,0,.117,.044,h,.04,cloth)
        for j in range(2):b(0,(j-.5)*h*.32,.121,w,.047,.048,cloth)
    if shutter:
        for s in [-1,1]:
            b(s*.948,0,.061,.512,h*.974,.094,shutter)
            for j in (-1,1):b(s*.948,h*.32*j,.119,.503,.073,.032,tint(shutter,.79))
    if ruin:
        for a in range(3):b(0,a*.309-.436,.189,1.73,.154,.081,tint(ELM,rand(.73,1.09)),r=rz(rand(-.39,.48)))
    if balcony:
        b(0,-h*.5,.457,2.18,.18,1.06,STONE,.24)
        b(0,-h*.5+.86,.986,2.19,.055,.056,IRON,.67)
        for i in range(10):b(-1.04+i*.229,-h*.5+.434,.976,.03,.848,.03,IRON,.67)
        for s in [-1,1]:b(s*1.032,-h*.5+.865,.49,.056,.053,1,IRON,.67)

def door(m,p,R,gated):
    p=arr(p)
    def b(offset,size,c,mat=.33):box(m,p+R@arr(offset),size,c,R,mat)
    w=2.73 if gated else 1.44
    h=2.7 if gated else 2.35
    b((0,h*.5,.02),(w+.36,h+.39,.157),SAND,.24)
    b((0,h*.5,.12),(w+.13,h+.15,.164),SOOT)
    b((0,h*.5,.167),(w,h,.121),OAK)
    for i in range(1,8):b((w*(i/8-.5),h*.5,.23),(.022,h,.019),BEAM)
    for j in range(2):
        b((0,h*(.21+j*.581),.249),(w,.14,.076),BEAM)
        b((w*(j-.5),h*.5,.249),(.124,h,.147),BEAM)
    b((w*.32,h*.46,.278),(.103,.168,.081),IRON,.67)
    b((0,.055,.219),(w+.48,.23,.687),STONE,.24)
    b((0,h+.271,.291),(w+.65,.134,.75),BEAM)
    box(m,p+R@V(0,h+.352,.325),(w+.8,.082,1.031),SLATE,R@rx(.2),.45)

def roof(m,width,depth,h,rise,c,eaves=.412,chimney=True,gable='bdb28e'):
    w,d=width,depth
    pitch=atan2(rise,d*.5)
    for s in (-1,1):
        m.face([(s*w*.5,h-.07,-d*.5),(s*w*.5,h-.07,d*.5),(s*w*.5,h+rise,0)],gable,s*X,.14)
        R=rx(pitch*s)
        span=(d*.5+eaves)/cos(pitch)
        p=V(0,h+rise+.045,0)+R@Z*s*span*.5
        box(m,p,(w+eaves*2,.199,span+.076),c,R,.45)
        box(m,(0,h-.073,s*(d*.5+eaves*.8)),(w+eaves*2,.23,.148),BEAM,I,.33)
        for side in [-1,1]:
            box(m,p+X*side*(w*.5+eaves-.012),( .112,.264,span+.134),BEAM,R,.33)
        m.tube((-w*.5-eaves,h-tan_safe(pitch)*eaves-.04,s*(d*.5+eaves)),(w*.5+eaves,h-tan_safe(pitch)*eaves-.04,s*(d*.5+eaves)),.089,IRON,6,mat=.63)
        m.tube((s*(w*.5-.478),-.15,s*(d*.5+.15)),(s*(w*.5-.478),h-.128,s*(d*.5+.15)),.073,IRON,7,mat=.67)
    m.tube((-w*.5-eaves,h+rise+.128,0),(w*.5+eaves,h+rise+.128,0),.133,tint(c,1.067),8,mat=.42)
    if chimney:
        p=V(-w*.261,h+rise-.62,.791)
        stone(m,p,(.768,3.42,.73),tint(TILE,.861))
        stone(m,p+Y*1.683,(.913,.185,.856),STONE)
        for x in [-.169,.169]:
            q=p+V(x,1.774,0)
            m.tube(q,q+Y*.487,.155,TILE,8,.143,mat=.25)
            m.tube(q+Y*.482,q+Y*.49,.109,SOOT,8,mat=.24)
def tan_safe(x):return sin(x)/cos(x)

def house(i):
    m=Mesh()
    c=['b9ad91','a69377','b8b4a0','9e8668'][i]
    trim=['d2c5a8','beb398','ccc5a6','bdac8a'][i]
    shutters=['56634c','505952','595e67',None][i]
    w,d,h=12.,10.,6.
    stone(m,(0,-.308,0),(w+.24,2.243,d+.22),tint(STONE,.86))
    wall(m,(0,3.34,0),(w,5.32,d),c)
    stone(m,(0,.793,0),(w+.36,.151,d+.345),STONE)
    stone(m,(0,5.838,0),(w+.18,.163,d+.198),trim)
    stone(m,(0,3.114,0),(w+.113,.112,d+.17),SILL)
    for x in [-1,1]:
        for z in [-1,1]:
            for j in range(11):
                s=.332 if j%2 else .511
                stone(m,(x*(w*.5-.103),.976+.456*j,z*(d*.5-.12)),(s,.423,.862-s),tint(trim,rand(.73,1.04)))
    for side,R,span in [(1,I,w),(-1,ry(pi),w),(0,ry(pi/2),d),(0,ry(-pi/2),d)]:
        side_pos=R@V(0,0,d*.5 if side else w*.5)
        for x in [-1,0,1]:
            centre=side_pos+R@X*x*span*.298
            if x==0 and side:door(m,centre,R,i==3)
            else:window(m,centre+Y*1.87,R,1.604,trim,shutters,tint(trim,.75),i==3 or (i==1 and x==1 and side==0))
            if i==3:
                if x==0:
                    for j in range(6):
                        box(m,centre+Y*(4.26+j*.119)+R@Z*.036,(2.23,.088,.084),ASH,R)
                continue
            window(m,centre+Y*4.463,R,1.675,trim,shutters,trim,False,i==1 and x==0 and side>0)
        if side==0:
            p=side_pos+Y*6.849+R@Z*.038
            box(m,p,(.82,1.08,.095),BEAM,R)
            for j in range(4):
                box(m,p+Y*(j*.172-.244)+R@Z*.059,(.68,.082,.065),IRON,R)
    roof(m,w,d,h,2.96 if i!=3 else 2.274,[SLATE,TILE,'714c3d','64605a'][i],chimney=i!=3,gable=c)
    if i in [1,2]:
        for s in (-1,1):
            p=V(s*2.831,6.719,2.767)
            wall(m,p,(1.882,1.531,1.863),c)
            box(m,p+Y*.823,(2.184,.141,2.318),SLATE,rx(.122),.45)
            window(m,p+Z*.93,I,1.01,trim,None,trim)
    return m

def tower():
    m=Mesh()
    stone(m,(0,6,0),(8,14.3,8),'a3987d')
    for a in [0,3.86,8.54,13.3,13.71]:
        stone(m,(0,a,0),(8.579,.425,8.579),SILL)
    for j in range(4):
        R=ry(j*pi/2)
        p=R@Z*4
        for s in [-1,1]:
            stone(m,p+R@X*s*3.729+Y*6.352,(.724,12.92,.692),TRIM,R)
            q=p+R@X*s*1.261+Y*10.961
            stone(m,q,(1.828,3.304,.289),SAND,R)
            box(m,q+R@Z*.135,(1.489,2.824,.19),ASH,R)
            for k in range(12):
                box(m,q+Y*(k*.211-1.132)+R@Z*.239,(1.402,.112,.084),BEAM,R@rx(.31))
        p=p+Y*6.181
        m.tube(p,p+R@Z*.19,1.58,BEAM,32,mat=.67)
        p=p+R@Z*.196
        m.tube(p,p+R@Z*.027,1.405,'d6c9aa',32,mat=.24)
        for k in range(12):
            t=k*pi/6
            box(m,p+R@V(1.228*sin(t),1.228*cos(t),.039),(.082,.206,.044),ASH,R@rz(-t))
        for t,length in [(.638,.973),(2.371,1.327)]:
            m.plank(p+R@Z*.089,p+R@V(length*sin(t),length*cos(t),.089),.078,.098,ASH)
    for s in [-1,1]:
        stone(m,(s*3.764,2.8,3.54),(.941,5.815,1.876),STONE)
    door(m,V(0,0,4),I,True)
    m.loft([contour(13.81,4.538,-4.538,4.538,.2,.2),contour(15.85,3.059,-3.059,3.059,.85,.85),contour(23.65,.148,-.148,.148,.08,.08)],SLATE,.45,False)
    m.sphere((0,23.75,0),(.308,.308,.308),'a1874e',10,6,mat=.7)
    m.tube((0,23.72,0),(0,25.28,0),.047,IRON,8)
    m.tube((-.433,24.79,0),(.433,24.79,0),.044,IRON,8)
    return m

def nave():
    m=Mesh()
    stone(m,(0,3,0),(12,8,18),'9e9279')
    for s in [-1,1]:
        for j in range(5):
            stone(m,(s*6,3,j*4.3-8.6),(.996,7.622,.921),STONE)
            if j<4:
                p=V(s*6,3.855,j*4.3-6.45)
                window(m,p,ry(s*pi*.5),3.481,TRIM,None,IRON)
    another=Mesh()
    roof(another,18.,12.,7,4.7,SLATE,chimney=False)
    R=ry(pi*.5)
    k=len(m.pos)
    m.pos.extend(arr(another.pos)@R.T);m.norm.extend(arr(another.norm)@R.T)
    m.uv.extend(another.uv);m.colors.extend(another.colors);m.i.extend(np.asarray(another.i)+k)
    return m

def mill():
    m=Mesh()
    m.tube((0,-1.4,0),(0,11.92,0),4.01,'c4b598',24,2.887,mat=.14)
    for y in [0,.998,6.41,11.45]:
        r=4.061-(y+1.15)*.083
        m.tube((0,y-.133,0),(0,y+.13,0),r,STONE,24,mat=.24)
    m.tube((0,11.74,0),(0,12.181,0),3.33,BEAM,20)
    m.tube((0,12.151,0),(0,15.647,0),3.452,SLATE,20,.219,mat=.45)
    for j in range(4):
        R=ry(j*pi*.5)
        if j%2==0:door(m,R@Z*3.89,R,False)
        window(m,R@Z*3.478+Y*4.735,R,1.55,SAND,None,BEAM)
        window(m,R@Z*3.17+Y*8.312,R,1.5,TRIM,None,BEAM)
    m.tube((0,11.095,2.36),(0,11.095,4.49),.512,BEAM,12,.36)
    return m

def vanes():
    m=Mesh()
    m.tube((0,0,-.19),(0,0,.323),.646,BEAM,12,.373)
    for j in range(4):
        R=rz(j*pi*.5)
        box(m,R@V(0,4.25,0),(.266,8.692,.201),BEAM,R)
        for i in range(3):
            box(m,R@V(.67+i*.447,5.193,0),(.075,6.63,.104),ELM,R)
        for i in range(16):
            box(m,R@V(.763,1.875+i*.44,.044),(1.641,.061,.073),OAK,R)
        box(m,R@V(.803,5.683,-.064),(1.417,5.513,.033),'bfae86',R)
    return m


def crates():
    m=Mesh()
    def stack(p,w,h,d,R):
        def piece(x,y,z,a,b,l,c,mat=.33):box(m,p+R@V(x,y,z),(a,b,l),c,R,mat)
        piece(0,0,0,w,h,d,BEAM)
        for s in [-1,1]:
            for i in range(5):
                piece(0,h*(i*.195-.39),d*s*.496,w*.99,h*.184,.069,tint(ELM,rand(.73,1.0)))
            for i in [-1,1]:
                piece(i*w*.412,0,d*s*.548,.113,h+.077,.102,OAK)
                piece(i*w*.353,h*.51,0,.047,.047,d+.118,IRON,.67)
                piece(i*w*.353,0,d*s*.539,.047,h+.042,.034,IRON,.67)
        for i in range(6):piece(0,h*.503,d*(i*.163-.405),w,.034,d*.154,tint(ELM,rand(.75,1.02)))
    for j in range(3):
        for i in range(2):stack(V(-1.28+j*1.28,.325,i*.914-.43),1.263,.77,.835,ry(rand(-.05,.05)))
    for j in range(2):stack(V(-.68+j*1.36,1.068,.03),1.296,.69,.981,ry(rand(-.24,.24)))
    return m

def stone_wall():
    m=Mesh()
    stone(m,(0,.39,0),(11.96,2.04,.696),'706a5a')
    for j in range(6):
        x=-6.
        while x<5.999:
            w=min(rand(.591,1.553),6.-x)
            if x+w>5.63:w=6-x
            y=.023+j*.245
            box(m,(x+w*.5,y,0),(w-.029,.223,rand(.736,.829)),tint(STONE,rand(.781,1.14)),ry(rand(-.026,.026)),.24)
            x+=w
    for i in range(10):
        m.bevel((-5.4+i*1.2,1.459,0),(1.184,.141,.91),tint(SILL,rand(.92,1.09)),.022,mat=.24)
    for i in [-1,1]:
        stone(m,(i*5.765,.501,0),(.58,2.229,.94))
        stone(m,(i*5.765,1.663,0),(.703,.168,1.05),TRIM)
    return m

def boulder(seed):
    m=Mesh()
    rg=np.random.default_rng(seed)
    pts=rg.normal(size=(36,3))
    pts/=np.linalg.norm(pts,axis=1,keepdims=True)
    pts=pts*rg.uniform(.72,1.16,(len(pts),1))
    pts[:,1]=pts[:,1]*.716+.315
    hull=ConvexHull(pts)
    smoothed=pts*V(1,.7,1)
    smoothed[:,1]-=.197
    for row,plane in zip(hull.simplices,hull.equations):
        n=plane[:3]
        poly=pts[row]
        m.face(poly,tint('86827a',rand(.82,1.121)),n,.26,[unit(n*.81+unit(v)*.24) for v in smoothed[row]])
    return m

def rail():
    m=Mesh()
    for j in range(3):
        box(m,(0,.408+j*.302,0),(3.68,.128,.061),tint(ELM,rand(.78,.961)),rz(rand(-.018,.018)))
    box(m,(-1.8,.509,.039),(.17,1.641,.143),BEAM,rz(.028))
    m.plank((-1.68,.305,.066),(1.701,1.16,.066),.109,.061,OAK)
    return m

def pole():
    m=Mesh()
    m.tube((0,-1,0),(0,8,0),.159,BEAM,8,.093,mat=.33)
    m.tube((0,-.418,0),(0,1.07,0),.18,SOOT,8,mat=.33)
    for j in range(2):
        y=7.681-j*.614
        box(m,(0,y,.005),(2.148,.125,.164),OAK)
        for s in [-1,1]:
            m.plank((0,y-.542,0),(.637*s,y,0),.061,.061,IRON)
            for k in [.95,.543]:
                m.tube((k*s,y,0),(k*s,y+.164,0),.026,IRON,7)
                m.tube((k*s,y+.13,0),(k*s,y+.256,0),.061,OLIVE,7)
    return m

def hay():
    m=Mesh()
    m.tube((0,0,-.67),(0,0,.67),.819,'b89956',19,.811,mat=.33)
    for s in [-1,1]:
        for i in range(4):
            r=.77-i*.175
            m.tube((0,0,s*(.67+.019*i)),(0,0,s*(.679+.019*i)),r,tint('c2a365',rand(.873,1.12)),19,mat=.33)
        m.tube((0,0,.39*s),(0,0,.42*s),.826,'7a6237',19,mat=.33)
    return m

def road_sign():
    m=Mesh()
    box(m,(0,1.1,0),(.156,2.73,.132),BEAM)
    for j,s in enumerate([-1,1]):
        box(m,(0,2.11-j*.377,.112),(1.679,.301,.111),ELM,rz(s*.036))
        m.face([(.834*s,2.11-j*.377-.149,.17),(1.079*s,2.11-j*.377,.17),(.834*s,2.11-j*.377+.149,.17)],ELM,Z,.33)
        for a in range(4):box(m,(-.466+a*.284,2.11-j*.377,.17),(.188,.047,.012),BEAM,rz(s*.03))
    return m
if __name__=='__main__':
    for i in range(4):house(i).save('house'+str(i))
    for fn,key in [(tower,'tower'),(nave,'nave'),(mill,'mill'),(vanes,'vanes'),(crates,'crate'),(stone_wall,'wall'),(rail,'fence'),(pole,'pole'),(hay,'hay'),(road_sign,'sign')]:fn().save(key)
    for i in range(3):boulder(811+i).save('rock'+str(i))
