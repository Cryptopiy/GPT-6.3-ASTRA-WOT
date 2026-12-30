"""Village architecture, gabled timber sheds and the elevator complex."""
from mason import *
from wear import PLASTER,SAND,LIME,AGED,BRICK,MASONRY,ROCK,TILE,SLATE,TIN,BOARD,DARK,ASH,OAK,IVORY,GREEN,BLUE,REDDISH,IRON,BLACK,TRUSS,SILO,METAL,GLASS,DEPTH,STRAW,BARK,END,CAST,CANVAS,IVOR,STONE,CURTAIN,DECK,DRUM,LAMP

def facade(w,d,i):
    return [((0,0,d),EAST,SOUTH,w),((0,0,-d),mul(EAST,-1),mul(SOUTH,-1),w),
            ((w,0,0),mul(SOUTH,-1),EAST,d),((-w,0,0),SOUTH,mul(EAST,-1),d)][i]

def fenestration(m,lod,site,col,count,level,face,style,door=False,factory=False):
    origin,side,normal,half=site
    x=(col+.5-count*.5)*2*half/count
    y=1.79+level*3
    a=add(origin,mul(side,x))
    def where(u,v,w):
        return add(add(add(a,mul(side,u)),mul(UP,v)),mul(normal,w))
    def plane(u,v,w,width,high,mat,shade=1):
        m.panel(where(u,v,w),mul(side,width),mul(UP,high),mat,normal,shade,(1,1))
    frame=IVORY if factory or style%3!=2 else ASH
    if door:
        # A lintel, two inset door panels and an iron latch.
        plane(0,1.36,.028,1.78,2.98,DEPTH,.71)
        plane(0,1.31,.052,1.45,2.69,GREEN if style%2 else DARK)
        if lod==0:
            for side0 in (-1,1):
                m.box(where(side0*.81,1.34,.112),(.145,2.75,.195),frame,.83,(side,UP,normal),'bd')
            m.box(where(0,2.784,.152),(1.98,.19,.33),frame,.86,(side,UP,normal),'b')
            for low in (.29,1.38,2.48):
                plane(0,low,.078,1.33,.09,ASH,.82)
            plane(.49,1.1,.093,.21,.075,IRON)
            m.box(where(0,.019,.39),(1.92,.28,.8),MASONRY,.9,(side,UP,normal),'bd')
        return
    glass=GLASS if (col+face+style+level)%4 else CURTAIN
    if lod>=2:
        plane(0,y,.09,1.37,1.63,DEPTH,.96)
        return
    plane(0,y,.027,1.53,1.887,DEPTH,.74)
    plane(0,y,.055,1.29,1.57,glass,.92)
    if lod==1:
        plane(0,y-.845,.071,1.62,.127,frame)
        plane(0,y,.078,.086,1.63,frame,.83)
        return
    for s in (-1,1):
        plane(.699*s,y,.074,.112,1.84,frame)
        plane(0,y+.845*s,.087,1.42,.11,frame,.95)
    plane(0,y,.084,.058,1.6,frame,.85)
    plane(0,y+.19,.089,1.36,.054,frame,.85)
    m.box(where(0,y-.93,.14),(1.74,.132,.35),MASONRY if factory else IVORY,.94,(side,UP,normal),'b')
    if factory:
        plane(0,y-.345,.089,1.36,.054,frame,.74)
        return
    if (level==0 or style%2==1) and col+face+style!=4:
        timber=(BLUE,GREEN,REDDISH,DARK)[style%4]
        for s in (-1,1):
            if (face+col+s+level)%11==0:continue
            c=s*1.105
            m.box(where(c,y,.108),(.59,1.67,.113),timber,.9,(side,UP,normal),'bdt',scale=1.45)
            for off in (-.54,.55):
                plane(c,y+off,.183,.591,.083,DARK,.83)
            m.beam(where(c-.206,y-.53,.172),where(c+.206,y+.52,.172),.051,.034,timber,.8,omit='bdt')
    plane(0,y+.951,.087,1.68,.142,frame,.89)

def roof(m,lod,w,d,h,eaves,cover,style=0):
    slope=(h-eaves)/d
    # Splayed eaves, ridge boards and overhangs with fascia and gutters.
    for s in [-1.,1.]:
        ext=d+.41
        e=eaves-.41*slope
        middle=(0,(h+e)*.5,s*ext*.5)
        normal=unit((0,1,s*slope))
        u=(s*(2*w+.85),0,0)
        v=(0,h-e,-s*ext)
        m.panel(middle,u,v,cover,normal,.98,(length(u)/3.25,length(v)/3.25))
        if lod>=2:continue
        m.box((0,e-.071,s*ext),(2*w+.93,.226,.14),DARK,.84,omit='d')
        for x in (-w-.35,w+.35):
            m.beam((x,e-.112,s*ext),(x,h-.112,0),.154,.253,OAK,.74)
        if lod>0:continue
        m.panel((0,e-.17,s*(ext-.205)),(w*2+.78,0,0),(0,0,.47),DARK,(0,-1,0),.73)
        if style%3!=1:
            m.cyl((-w-.38,e-.11,s*(ext+.059)),(w+.38,e-.11,s*(ext+.059)),.076,.076,IRON,6,closed=False)
            k=(w-.28)*s
            m.cyl((k,e-.1,s*(ext+.07)),(k,e-.58,s*(d+.137)),.085,.085,IRON,6,closed=False)
            m.cyl((k,e-.58,s*(d+.137)),(k,.28,s*(d+.137)),.085,.085,IRON,6,closed=False)
        if style in (1,3) and s>0:
            # A timber dormer with a small pitched roof.
            x=w*.52
            z=d*.67
            base=h-z*slope
            m.box((x,base+.42,z-.64),(1.81,1.13,1.39),BOARD,.84,omit='bd')
            m.panel((x,base+.48,z+.07),(.89,0,0),(0,.81,0),GLASS,SOUTH,.81,(1,1))
            m.box((x,base+.54,z+.113),(.082,.84,.07),IVORY,.92,omit='bdt')
            m.poly([(x-.9,base+.97,z+.06),(x+.9,base+.97,z+.06),(x,base+1.58,z+.06)],DARK,SOUTH)
            for sign in [-1,1]:
                m.panel((x+sign*.522,base+1.278,z-.88),(1.11*sign,-.71,0),(0,0,2.28),cover,unit((.64*sign,1,0)),.86)
    if lod<2:
        m.cyl((-w-.51,h,.0),(w+.51,h,.0),.153,.153,cover,6,smooth=False)

def walls(m,w,d,h,eaves,wall,lod,foundation=True):
    low=-1.83
    m.box((0,(low+eaves)*.5,0),(w*2,eaves-low,d*2),wall,omit='td')
    for s in [-1,1]:
        pts=[(s*w,eaves,-d),(s*w,eaves,d),(s*w,h,0)]
        m.poly(pts,wall,(s,0,0),shade=.9)
    if foundation and lod<2:
        m.box((0,-.642,0),(2*w+.24,2.15,2*d+.24),MASONRY,.85,omit='d')
        m.box((0,eaves-.225,0),(2*w+.23,.23,2*d+.23),DARK,.89,omit='td')

def house(m,lod,nx,nz,floors,style):
    w,d=nx*1.675,nz*1.675
    h=7.16 if floors==1 else 9.95
    eaves=h-min(h*.42,d*.72)
    mat=[PLASTER,AGED,LIME,SAND][style%4]
    roofmat=[TILE,SLATE,TILE,TIN][style%4]
    walls(m,w,d,h,eaves,mat,lod)
    roof(m,lod,w,d,h,eaves,roofmat,style)
    for i in range(4):
        site=facade(w,d,i)
        count=nx if i<2 else nz
        for level in range(floors):
            for col in range(count):
                fenestration(m,lod,site,col,count,level,i,style,i==0 and level==0 and col==count//2)
        if i>=2 and lod==0:
            a,u,n,half=site
            center=add(add(a,mul(n,.03)),mul(UP,eaves+.81))
            m.panel(center,mul(u,.89),(0,1.16,0),DARK,n)
            for q in (-1.,1.):
                m.panel(add(add(center,mul(u,q*.41)),mul(n,.06)),mul(u,.077),(0,1.21,0),IVORY,n)
        if lod==0:
            a,u,n,half=site
            for s in [-1.,1.]:
                m.panel(add(add(add(a,mul(u,s*(half-.18))),mul(n,.027)),mul(UP,eaves*.5)),mul(u,.33),(0,eaves,0),mat if style%2 else IVORY,n,.88)
    for sx in [-1.,1.] if floors>1 and style==0 else [-1.]:
        x=sx*(w-1.42)
        m.box((x,h-.07,-.78),(.88,3.43,.94),BRICK,.83,omit='d')
        if lod<2:
            m.box((x,h+1.582,-.78),(1.01,.21,1.08),MASONRY,.9,omit='d')
            m.post(x,-.78,h+1.65,h+2.02,.29,.28,BLACK,7)
    if lod==0 and floors==2:
        m.box((0,3.262,0),(2*w+.26,.158,2*d+.26),MASONRY,.97)
        if style==0:
            m.box((0,4.04,d+.72),(3.91,.14,1.3),DARK)
            m.box((0,5.07,d+1.376),(4.12,.12,.085),BLACK)
            for idx in range(11):
                m.box((-1.92+idx*.384,4.55,d+1.377),(.047,1,.05),IRON,omit='td')
    if style==1 and lod==0:
        # Loose pointing and chipped blocks clustered at the lower corners.
        rng=random.Random(nx*24+nz*48)
        for j in range(24):
            x=rng.choice([-1.,1.])*(w-rng.uniform(.33,1.89))
            y=.41+.233*rng.randrange(1,8)
            m.panel((x,y,d+.043),(.41,0,0),(0,.19,0),BRICK,SOUTH,rng.uniform(.67,1.0))

def barn(m,lod,style=0,small=False):
    w,d,h=(3.25,2.36,4.46) if small else (8.45,4.86,8.04)
    eave=h-min(h*.42,d*.72)
    finish=[BOARD,ASH,DARK][style]
    cover=[SLATE,TILE,TIN][style]
    walls(m,w,d,h,eave,finish,lod,False)
    roof(m,lod,w,d,h,eave,cover,2)
    if lod!=2:
        m.box((0,-.31,0),(2*w+.15,1.09,2*d+.17),MASONRY,.71,omit='d')
    gate=1.97 if small else 4.28
    high=2.47 if small else 3.98
    for i in range(4):
        a,u,n,half=facade(w,d,i)
        def at(x,y,z):return add(a,add(add(mul(u,x),mul(UP,y)),mul(n,z)))
        if i in (0,1) or (i==2 and small):
            m.panel(at(0,high*.49,.027),mul(u,gate+.22),mul(UP,high+.06),DEPTH,n,.82)
            if lod<2:
                for sign in [-1.,1.]:
                    panel=gate*.45
                    center=sign*(gate*.25+.037)
                    if style==1 and sign==1:center+=gate*.23
                    m.panel(at(center,high*.5,.07),mul(u,panel),mul(UP,high),DARK if style!=2 else ASH,n,.92)
                    if lod==0:
                        for y in [.22,high*.48,high-.19]:
                            m.box(at(center,y,.147),(panel,.127,.116),OAK,.83,(u,UP,n),'b')
                        m.beam(at(center-panel*.48,.24,.1),at(center+panel*.48,high-.17,.1),.14,.11,OAK,omit='bdt')
                        m.box(at(sign*(gate*.5+.157),high*.49,.122),(.25,high+.13,.23),OAK,.84,(u,UP,n),'bd')
                m.box(at(0,high+.12,.112),(gate+.78,.26,.18),OAK,.86,(u,UP,n),'b')
        if not small:
            for s in [-1,1]:
                x=s*half*(.69 if i<2 else .4)
                m.panel(at(x,2.37,.033),mul(u,1.63),mul(UP,1.32),DEPTH,n)
                if lod!=0:continue
                for j in range(4):
                    m.panel(at(x-.57+j*.41,2.37,.045),mul(u,.323),mul(UP,1.24),CURTAIN,n,.89)
                m.box(at(x,3.09,.095),(1.88,.133,.21),ASH,.85,(u,UP,n),'b')
                m.box(at(x,1.66,.095),(1.88,.133,.21),ASH,.85,(u,UP,n),'b')
            if i>=2:
                m.panel(at(0,eave+.68,.027),mul(u,1.38),mul(UP,1.28),DEPTH,n)
                if lod==0:
                    for idx in range(6):
                        m.box(at(0,eave+.14+idx*.196,.083),(1.42,.108,.124),OAK,.82,(u,UP,n),'bdt')
        if lod==0:
            m.box(at(0,eave-.24,.095),(2*half,.19,.17),OAK,.87,(u,UP,n),'bt')
            for s in (-1,1):
                m.box(at(s*(half-.17),eave*.5,.085),(.205,eave,.184),DARK,.85,(u,UP,n),'bt')

def belfry(m,lod):
    m.box((0,7.2,0),(12.4,17.8,12.4),AGED,omit='td')
    for y,w,k in [(.1,13.1,MASONRY),(9.72,12.88,BRICK),(15.91,13.15,MASONRY)]:
        m.box((0,y,0),(w,.69,w),k)
    m.box((0,18.13,0),(8.46,4.49,8.46),SAND)
    for i in range(4):
        a,u,n,half=facade(6.2,6.2,i)
        def at(x,y,d):return add(a,add(mul(u,x),add(mul(UP,y),mul(n,d))))
        for s in (-1.,1.):
            m.box(at(5.53*s,7.45,.18),(.88,15.52,.66),MASONRY,.93,(u,UP,n),'bd')
            m.panel(at(1.61*s,12.77,.042),mul(u,1.82),mul(UP,3.93),DEPTH,n)
            m.panel(at(1.46*s,18.18,-1.93),mul(u,1.52),mul(UP,3.29),DARK,n)
            if lod==0:
                for j in range(10):
                    m.box(at(1.46*s,16.94+j*.285,-1.87),(1.46,.13,.12),OAK,.82,(u,UP,n),'bdt')
        m.panel(at(0,2.59,.024),mul(u,3.29),mul(UP,5.45),DARK,n,.82)
        m.cyl(at(0,7.87,.05),at(0,7.87,.22),1.46,1.46,BLACK,16 if lod<2 else 7,cap=IVORY)
        if lod==0:
            for j in range(12):
                angle=j*pi/6
                m.box(at(sin(angle)*1.16,7.87+cos(angle)*1.16,.275),(.105,.179,.061),BLACK,.8,(u,UP,n),'b')
            m.beam(at(0,7.87,.301),at(.52,8.53,.301),.083,.094,BLACK)
            m.beam(at(0,7.87,.329),at(-.97,8.03,.329),.071,.072,BLACK)
    m.box((0,20.25,0),(9.32,.55,9.32),MASONRY)
    m.post(0,0,20.48,25.2,6.66,.26,SLATE,4,smooth=False,offset=pi/4)
    m.post(0,0,24.91,28.42,.102,.07,IRON,6)
    m.post(0,0,25.32,25.78,.31,.19,LAMP,7)
    if lod==0:
        m.poly([(0,28.04,0),(1.64,27.74,0),(0,27.18,0)],IRON,SOUTH)

def silo(m,lod):
    n=(22,12,8)[lod]
    m.post(0,0,-2.55,1.04,4.46,4.38,CAST,n)
    m.post(0,0,.73,18.04,4.23,4.23,SILO,n)
    m.post(0,0,18,19.83,4.52,.59,METAL,n)
    m.post(0,0,19.72,20.41,.69,.66,IRON,n)
    if lod<2:
        for j in range(6):
            y=1.+j*3.37
            m.post(0,0,y,y+.123,4.28,4.28,IRON,n,closed=False)
    if lod==0:
        for a in [-.38,.38]:
            m.post(a,4.33,.66,19.32,.052,.052,IRON,5)
        for j in range(36):
            m.box((0,1.1+j*.496,4.32),(.82,.052,.07),IRON,omit='bd')
def stack(m,lod):
    n=(22,12,8)[lod]
    m.post(0,0,-1.43,3.2,2.65,2.45,MASONRY,n)
    m.post(0,0,2.9,34.8,2.15,1.3,BRICK,n)
    m.post(0,0,33.92,35.04,1.48,1.48,BLACK,n,cap=DEPTH)
    if lod<2:
        for i in range(10):
            z=i*3.11+4.
            r=2.21-.0265*(z-2.9)
            m.post(0,0,z,z+.115,r,r,IRON,n,closed=False)
        for y in [30.6,27.46]:m.post(0,0,y,y+1.17,1.517+(30.6-y)*.027,1.49+(30.6-y)*.027,IVORY,n,closed=False)
def factory(m,lod,nx,nz,h):
    w,d=nx*1.675,nz*1.675
    stories=max(2,math.floor((h-2)/3))
    m.box((0,h*.5-1,0),(2*w,h+2,2*d),AGED if h>20 else BRICK)
    m.box((0,.11,0),(2*w+.38,1.47,2*d+.38),MASONRY,omit='d')
    m.box((0,h-.008,0),(2*w+.88,.54,2*d+.88),METAL)
    for face in range(4):
        a,u,n,half=facade(w,d,face)
        def at(x,y,t):return add(a,add(add(mul(u,x),mul(n,t)),mul(UP,y)))
        count=nx if face<2 else nz
        for j in range(count+1):
            if lod<2:
                m.box(at((2*j/count-1)*half,h*.5,.107),(.39,h,.43),CAST,.96,(u,UP,n),'btd')
        for level in range(stories):
            if lod==2:
                m.panel(at(0,level*3+1.79,.054),mul(u,half*1.73),mul(UP,1.32),CURTAIN,n,.82)
                continue
            for col in range(count):
                if h>20 and level not in (0,stories-1) and col%2:continue
                local=1 if h>20 and level>2 and level<stories-2 else lod
                fenestration(m,local,(a,u,n,half),col,count,level,face,1,face==0 and col==count//2 and level==0,True)
    if h>20:
        m.box((-1.34,h+1.72,-1.11),(11.36,3.68,8.7),SILO)
        m.box((-1.34,h+3.69,-1.11),(12.05,.31,9.12),SLATE)
        m.post(1.52,-1.37,h+3.2,h+9.4,.213,.077,IRON,7)
        if lod<2:
            for j in range(5):
                m.box((w+.425,3.72+j*5,d*.44),(.91,.23,d*.74),TRUSS)
            m.post(w+.52,d*.6,.98,h+1.13,.144,.144,IRON,6)
