"""Truss bridge, shore batteries, village clutter and utility lines."""
from homestead import *
from scipy.interpolate import CubicSpline

def bridge(m,lod):
    # Elevation measured from the road surface. The two independent trusses
    # carry a plank roadway on stringers, bedded into splayed abutments.
    m.box((0,-.359,0),(18.12,.718,64.4),DECK,omit='d',scale=6.4)
    if lod<2:
        m.panel((0,.009,0),(0,0,64.32),(14.65,0,0),DECK,UP,.93,(8.84,2.44))
        for s in [-1.,1.]:
            m.box((s*7.83,.066,0),(.18,.159,64.3),BLACK)
            for lane in [1.19,3.77,6.37]:
                m.panel((s*lane,.017,0),(.17,0.,0.),(0.,0.,64.21),IRON,UP,.76)
        for z in np.arange(-31.,32.1,2.):
            m.box((0,-.747,z),(18.3,.49,.324),TRUSS,.78)
    for s in (-1.,1.):
        x=8.68*s
        m.box((x,.757,0),(.412,.823,63.81),TRUSS)
        m.box((x,.127,0),(.754,.38,64.11),TRUSS)
        m.box((x,6.738,0),(.622,.712,64.15),TRUSS)
        if lod<2:
            for y in (.339,1.156,6.398,7.078):m.box((x,y,0),(.824,.115,64.18),IRON,.94)
            m.box((s*8.19,-.882,0),(.389,.834,63.84),TRUSS,.72)
        for j in range(9):
            z=-31.6+j*7.9
            m.box((x,3.558,z),(.52,6.88,.62),TRUSS)
            if j<8:
                # Diagonals alternate between compression and tension.
                start,end=((x,1.,z),(x,6.61,z+7.9)) if j%2==0 else ((x,6.61,z),(x,1.,z+7.9))
                m.beam(start,end,.41,.32,TRUSS)
                if lod==0:
                    for d in [-.22,.22]:
                        m.beam(add(start,(d,0,0)),add(end,(d,0,0)),.059,.423,IRON,.81)
            if lod>=2:continue
            for y in [.875,6.46]:
                m.box((x,y,z),(.78,.96,1.06),TRUSS,.91)
                if lod==0:
                    for yy in [-.31,0.,.31]:
                        for zz in [-.33,.33]:
                            m.cyl((x-s*.39,y+yy,z+zz),(x-s*.467,y+yy,z+zz),.065,.055,BLACK,6,closed=True)
            if lod==0:
                for dz in (-.305,.305):m.box((x,3.67,z+dz),(.66,5.72,.077),IRON,.81)
                for y in [1.28,3.61,5.89]:
                    m.box((x,y,z),(.61,.091,.73),TRUSS,.89)
        for z in [-30.7,30.7]:
            m.box((x,1.94,z),(1.17,.213,1.24),MASONRY)
            m.post(x,z,1.92,2.84,.183,.136,BLACK,6)
            m.post(x,z,2.82,3.33,.228,.231,LAMP,6)
            m.post(x,z,3.31,3.5,.321,.061,BLACK,6)
    for j in range(5):
        z=-31.6+j*15.8
        m.box((0,6.674,z),(17.43,.697,.439),TRUSS)
        if lod<2:
            for s in (-1.,1.):
                m.beam((s*8.4,4.29,z),(s*5.52,6.61,z),.17,.24,TRUSS)
                m.box((s*8.45,6.59,z),(.83,.99,.89),IRON)
            if j<4:
                m.beam((-8.48,6.987,z),(8.48,6.987,z+15.81),.111,.127,TRUSS)
                m.beam((8.48,6.91,z),(-8.48,6.91,z+15.81),.111,.127,TRUSS)
    for s in (-1.,1.):
        m.box((0,-3.28,s*29.66),(18.23,6.19,4.31),MASONRY,omit='d')
        for k in (-1.,1.):
            m.box((k*9.38,-3.12,s*31.44),(1.56,6.66,7.28),MASONRY,omit='d')
    m.box((0,-3.37,0),(19.33,5.65,2.73),MASONRY,omit='d')
    for x in [-9.48,9.48]:m.post(x,0,-6.44,-.68,1.54,1.34,CAST,9)

def logs(m,lod):
    if lod==2:
        m.box((0,1.31,0),(8.4,2.84,4.24),DARK)
        return
    rand=random.Random(8435)
    for row in range(5 if lod==0 else 3):
        rad=.32 if lod==0 else .57
        for j in range((7 if lod==0 else 4)-row):
            z=(j-(6-row)*.5)*.613 if lod==0 else (j-(3-row)*.5)*1.062
            y=.219+row*rad*1.69
            r=rad*rand.uniform(.88,1.093)
            m.cyl((-4.18+rand.uniform(-.2,.21),y,z),(4.18+rand.uniform(-.24,.211),y+.051,z+.06),r,r*.927,BARK,9 if lod==0 else 5,rand.uniform(.79,1.24),cap=END)
    if lod==0:
        for sign in [-1,1]:
            for side in [-1,1]:m.beam((sign*2.74,-.213,side*2.31),(sign*2.74,1.49,side*2.29),.169,.193,ASH)
def wall(m,lod):
    m.box((0,.482,0),(6.8,1.715,.55),MASONRY,omit='d')
    if lod==2:return
    m.box((0,1.326,0),(6.84,.183,.66),STONE)
    m.box((-3.11,.544,0),(.624,2.03,.77),MASONRY,omit='d')
    m.box((-3.11,1.556,0),(.78,.165,.881),CAST)
    if lod==0:
        rng=random.Random(515)
        for i in range(12):
            m.box((-2.48+i*.51,1.451,0),(.484,rng.uniform(.061,.119),.627),ROCK,rng.uniform(.72,1.09),omit='d')
def rock(m,lod,style):
    rng=random.Random(4177+style*23)
    count=(10,7,5)[lod]
    levels=[(-.8,1.85),(.67,2.16),(2.01,1.58),(2.57,.83)] if lod==0 else [(-.6,2.14),(1.83,1.89),(2.52,.98)]
    rings=[]
    for j,(h,rad) in enumerate(levels):
        ring=[]
        for i in range(count):
            t=2*pi*(i+rng.uniform(-.16,.16))/count
            r=rad*rng.uniform(.77,1.15)
            ring.append((r*cos(t)+.131*j,h+rng.uniform(-.25,.13),r*sin(t)))
        rings.append(ring)
    for j,row in enumerate(rings[:-1]):
        above=rings[j+1]
        for i in range(count):
            k=(i+1)%count
            for tri in [(row[i],above[i],row[k]),(row[k],above[i],above[k])]:
                m.poly(tri,ROCK if (i+j)%4 else STONE,shade=rng.uniform(.78,1.08))
    m.poly(rings[-1],ROCK,UP)
def fence(m,lod,style):
    if style==1:
        if lod>0:
            m.box((0,.742,0),(4.19,1.5,.118),BOARD,.84,omit='d')
        else:
            rng=random.Random(333)
            for j in range(17):
                x=-1.971+j*.246
                high=rng.uniform(1.258,1.59)
                m.box((x,high*.5,-.065),(.205,high+.02,.083),ASH if j%5 else BOARD,rng.uniform(.7,1.03),omit='d',scale=2.2)
                m.poly([(x-.101,high,-.019),(x+.101,high,-.019),(x+.022,high+.122,-.019)],ASH,SOUTH)
    m.box((-1.902,.514,0),(.165,1.702,.164),DARK,omit='d')
    for h in [.382,.952]:
        m.box((0,h,.075),(4.23,.14 if lod!=2 else .188,.068),OAK,.96,omit='lr')
        if lod==0:m.cyl((-1.895,h,.11),(-1.895,h,.135),.026,.026,IRON,5)
    if lod==0 and not style:
        m.box((.264,.493,0),(.13,1.562,.148),DARK,omit='d')
        m.beam((.34,.34,-.012),(2.03,.94,-.012),.093,.053,OAK)
def pole(m,lod):
    m.post(0,0,-.46,7.66,.195,.121,BARK,(10,7,4)[lod])
    m.box((0,7.023,.14),(2.68,.143,.164),DARK)
    if lod==2:return
    m.box((.168,.72,-.035),(.114,2.93,.224),ASH,.82,omit='d')
    for s in (-1.,1.):
        m.beam((s*.081,6.14,.135),(s*1.041,7.03,.135),.064,.056,BLACK)
        for x in [.56,1.17]:
            m.post(s*x,.14,7.082,7.381,.039,.039,IRON,5)
            m.post(s*x,.14,7.181,7.325,.084,.081,IVOR,6)
            if lod==0:
                m.post(s*x,.14,7.329,7.383,.102,.09,IVOR,6)
                m.post(s*x,.14,7.119,7.183,.107,.083,IVOR,6)
    if lod==0:
        for h in [1.67,1.93,2.01,5.91,6.01]:
            m.post(0,0,h,h+.059,.21 if h<3 else .159,.21 if h<3 else .159,IRON,8,closed=False)
        m.box((0,3.06,.167),(.28,.447,.038),IVORY,.79)
        m.panel((0,3.09,.19),(.143,0,0),(0,.173,0),REDDISH,SOUTH)
def hay(m,lod):
    m.post(0,0,-.36,1.36,1.49,1.34,STRAW,12 if lod==0 else 7)
    m.post(0,0,1.33,2.52,1.58,.36,STRAW,12 if lod==0 else 7)
    if lod<2:
        m.post(0,0,1.59,2.89,.093,.074,ASH,5)
        m.post(0,0,1.05,1.18,1.508,1.501,CANVAS,11)
        if lod==0:
            rng=random.Random(813)
            for j in range(36):
                p=arc(j*2*pi/36)
                m.poly([add(mul(p,1.55),(0,rng.uniform(.55,1.31),0)),add(mul(p,1.25),(0,1.61,0)),add(mul(arc(j*2*pi/36+.17),1.52),(0,1.33,0))],STRAW,normal=p,shade=rng.uniform(.81,1.17))
def crate(m,lod):
    m.box((0,.48,0),(1.22,1.07,1.02),BOARD)
    if lod==0:
        for s in (-1,1):
            for side in (-1.,1.):
                m.box((side*.53,.486,s*.539),(.127,1.162,.091),OAK)
                m.box((side*.53,1.032,0),(.128,.088,1.16),OAK)
            m.beam((-.465,.71,s*.539),(.455,.203,s*.539),.125,.092,OAK)
def drum(m,lod):
    m.post(0,0,-.07,1.12,.375,.375,DRUM,12 if lod==0 else 7,cap=IRON)
    if lod==0:
        for h in [.015,.34,.751,1.09]:
            m.post(0,0,h,h+.064,.408,.408,IRON,12,closed=False)
        m.post(.174,0,1.118,1.176,.063,.063,BLACK,8)
def wheel(m,x,z,lod):
    n=12 if lod==0 else 7
    for i in range(n):
        a=i*2*pi/n
        b=(i+1)*2*pi/n
        p=(x+.635*cos(a),.62+.635*sin(a),z)
        q=(x+.635*cos(b),.62+.635*sin(b),z)
        m.beam(p,q,.057,.102,IRON)
        if i%2==0 or lod==0:
            m.beam((x,.62,z),p,.037,.046,ASH,omit='td')
    m.cyl((x,.62,z-.14),(x,.62,z+.14),.128,.128,OAK,8,cap=BLACK)
def cart(m,lod):
    m.box((0,.732,0),(3.13,.174,1.34),BOARD)
    for s in (-1.,1.):
        m.box((0,1.057,s*.643),(3.246,.612,.143),ASH)
        m.box((s*1.549,1.063,0),(.178,.582,1.22),BOARD)
        if lod==0:
            for q in (-1.,1.):
                m.box((q*1.204,1.1,s*.693),(.091,.971,.105),DARK)
                wheel(m,q*.926,s*.823,lod)
            m.beam((1.427,.69,s*.44),(3.242,.04,s*.42),.103,.107,ASH)
        else:
            for q in (-1.,1.):
                m.cyl((q*.924,.62,s*.76),(q*.924,.62,s*.87),.593,.593,DARK,7)
def concrete(m,lod):
    m.box((0,.568,0),(1.,1.46,1.),CAST,omit='d')
    if lod<2:m.box((0,1.228,0),(1.065,.148,1.14),MASONRY)
def wire(m,lod):
    # Normalised span. The transform supplies the chord and height delta.
    n=9 if lod==0 else 5
    for x in [-1.17,-.56,.56,1.17] if lod==0 else [-1.17,1.17]:
        for j in range(n):
            def at(f):return (x,-3.47*f*(1-f),f)
            a,b=at(j/n),at((j+1)/n)
            thick=.016 if lod==0 else .028
            for d in [(thick,0,0),(0,thick,0)]:
                m.poly([a,add(a,d),add(b,d),b],BLACK)
                m.poly([b,add(b,d),add(a,d),a],BLACK)
def rail(m,lod,h):
    pts=np.array([(322,-255),(405,-253),(486,-260),(566,-302),(688,-315)])
    dist=np.r_[0,np.linalg.norm(np.diff(pts,axis=0),axis=1).cumsum()]
    cs=CubicSpline(dist,pts,bc_type='natural')
    p=cs(np.arange(0,dist[-1],.83 if lod==0 else 2.49))
    q=np.gradient(p,axis=0)
    q/=np.linalg.norm(q,axis=1)[:,None]
    prev=[None,None,None]
    for i,((x,z),(dx,dz)) in enumerate(zip(p,q)):
        if x>=633:break
        u,v=(-dz,0,dx),(dx,0,dz)
        y=h[round(z+640),round(x+640)]
        start=(x-477,y-14,z+273)
        m.box(start,(2.21,.17,.212),DARK,.97,(u,UP,v),'d')
        if i<len(p)-1:
            for sign in (-1,1):
                prev_pt=add(start,mul(u,sign*.78))
                if i:
                    m.beam(add(prev[sign],(0,.135,0)),add(prev_pt,(0,.135,0)),.128,.119,IRON,.92,omit='td')
                prev[sign]=prev_pt
        if i==0:
            for s in [-1.,1.]:
                m.beam(add(start,(0,1.13,.78*s)),add(start,(2.26,0,.78*s)),.177,.183,IRON)
            m.box(add(start,(0,1.178,0)),(.291,.293,2.72),REDDISH)
