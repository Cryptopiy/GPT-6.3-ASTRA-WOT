"""Distinct spring bogies, split road wheels and linked crawler shoes."""
from forms import *
AXLE=1.265
END_Z=2.819
END_Y=.875
END_R=.292
BED=.048
RIM=.023

def dims(heavy):
    r=.389 if heavy else .453
    return (6 if heavy else 5),r,r+BED+RIM,(.655 if heavy else .600)

def radial(x,r,t):return v(x,cos(t)*r,sin(t)*r)
def hoop_section(m,x0,x1,r0,r1,mat,segments,shape=None):
    m.lathe(O,X,[(x0,r1),(x1,r1),(x1,r0),(x0,r0)],mat,segments,False,closed=True)

def perforated(m,x,thick,inner,outer,centre,hr,holes,mat=paint):
    """A pressed spoke web with genuinely open apertures and rolled slot edges."""
    for j in range(holes):
        t=j*tau/holes
        # Loop around a radial wedge. The aperture stays concentric with its hub.
        rim=[]
        hole=[]
        for i in range(12):
            a=i*tau/12
            u,w=cos(a),sin(a)
            f=max(abs(u),abs(w))
            rr=mix(inner,outer,.5+.5*u/f)
            side=pi/holes*w/f
            rim.append(radial(x,rr,t+side))
            hole.append(radial(x,centre+hr*u,t)+radial(0,hr*.91*w,t+pi/2))
        rim=np.array(rim)
        hole=np.array(hole)
        m.strip(rim,hole,mat)
        m.strip(hole,hole-X*thick,tint(mat,.60),True)
        m.strip(hole-X*thick,rim-X*thick,tint(mat,.64))

def roadwheel(m,h):
    count,r,y,w=dims(h)
    n=m.q(36,16,9)
    if not m.near:
        m.disc(O,X,r,.406,rubber,n)
        m.disc(X*.208,X,r*.84,.033,olive,n)
        m.disc(X*.239,X,r*.30,.042,cast,7)
        return
    edge=.222 if h else .208
    wheelmat=tint(paint,.87 if h else .91)
    if m.high:
        # The outer tyre and its companion are split around the track guide horns.
        m.lathe(O,X,[(-edge,r-.014),(-edge+.017,r),(-.071,r),(-.054,r-.018),(-.054,r-.09),(-.054,.113)], [rubberlip,rubber,rubberlip,rubber,olive],22,False)
        m.disc(-X*(edge-.022),X,r-.025,.04,olive,18)
        m.lathe(O,X,[(.052,r-.061),(.052,r-.018),(.073,r),(edge-.014,r),(edge,r-.016),(edge,r-.043),(edge-.009,r-.051),(edge-.009,r-.064),(.052,r-.064)], [rubber,rubberlip,rubber,rubberlip,rubber,rubberlip,rubber,rubber],n,False)
        # Rolled edges catch the low sun at the outside of the dish.
        m.lathe(O,X,[(.054,r-.078),(.062,r-.058),(edge-.013,r-.058),(edge+.008,r-.07),(edge+.008,r-.084),(edge-.013,r-.096),(.162,r-.101),(.092,r-.101),(.054,r-.078)],[olive,paint,lip,paint,cast,olive,tint(olive,.82),olive],n,False)
        m.disc(O,X,.092,.42,wire,14)
        if h:
            m.lathe(O,X,[(.083,r-.087),(.162,r-.093),(.14,.261),(.139,.235),(.178,.189),(.191,.168),(.18,.143),(.149,.114),(.167,.083)],[olive,cast,paint,wheelmat,lip,paint,olive,paint],n,True)
            for j in range(10):
                t=j*tau/10
                m.bolt(radial(.144,.248,t),X,.013,bolt)
                m.disc(radial(.143,.221,t+.31),X,.019,.008,tint(olive,.58),7)
        else:
            perforated(m,.168,.035,.157,r-.092,.287,.058,10,wheelmat)
            m.lathe(O,X,[(.098,.104),(.13,.18),(.173,.174),(.187,.161),(.187,.147),(.174,.132),(.176,.086)],[olive,cast,lip,paint,olive,paint],24,True)
        m.lathe(O,X,[(.172,.14),(.193,.138),(.205,.119),(.207,.10),(.232,.087),(.249,.076),(.254,.052)],[olive,cast,paint,olive,paint,lip],20,True)
        for j in range(8):
            t=j*pi*.25
            m.bolt(radial(.202,.116,t),X,.0134,iron)
        m.bolt(X*.253,X,.026,bolt)
    else:
        m.disc(O,X,r,.395,rubber,n)
        m.lathe(O,X,[(.198,r-.064),(.216,r-.073),(.216,r-.105),(.203,r-.125),(.202,.147),(.243,.105)],[plate,paint,olive,wheelmat,cast],n,True)
        if not h:
            for j in range(10):
                t=tau*j/10
                m.face([radial(.204,.283,t)+radial(0,.053,a) for a in np.arange(5)*tau/5],soot)

def endwheel(m,h,sprocket):
    radial_scale=(END_R-RIM)/.367
    drum=Mesh(m.lod)
    _endwheel(drum,h,sprocket)
    scale=np.array([1.,radial_scale,radial_scale])
    drum.pos=[points*scale for points in drum.pos]
    drum.norm=[normalized(normal/scale) for normal in drum.norm]
    m.scatter(drum)

def _endwheel(m,h,sprocket):
    r=.367
    n=m.q(32,16,9)
    if not m.near:
        m.disc(O,X,r,.41,lead,n)
        m.disc(X*.208,X,r*.87,.028,olive,n)
        return
    off=.208 if h else .192
    # Inner hub and two rims.
    m.disc(O,X,.133,.43,olive,n)
    if sprocket and m.high:
        teeth=11
        for sign in (-1,1):
            x=off*sign
            rim=[]
            for i in range(teeth):
                for da,dl in ((-.43,-.009),(-.20,-.009),(-.12,.018),(.14,.018),(.23,-.009)):
                    rim.append(radial(x-.022,r+dl,(i+da)*tau/teeth))
            rim=np.array(rim)
            m.strip(rim,rim+.044*X,cleat)
            face=np.array([radial(x-.022,r-.045,atan2(u[2],u[1])) for u in rim])
            m.strip(face,rim,track)
            m.strip(rim+.044*X,face+.044*X,iron)
            hoop_section(m,x-.023,x+.025,r-.118,r-.039,olive,n)
            if sign==1:
                perforated(m,x+.010,.034,.116,r-.108,.187,.046,8,cast)
                for i in range(teeth):
                    m.bolt(radial(x+.025,r-.078,i*tau/teeth),X,.017,iron)
            else:m.disc(X*x,X,r-.11,.03,tint(olive,.71),16)
    elif m.high:
        for sign in (-1,1):
            x=off*sign
            hoop_section(m,x-.036,x+.029,r-.082,r,[iron,cast,olive,cast],n)
        m.disc(-X*off,X,r-.071,.026,tint(olive,.68),n)
        # Paired triangular ribbing around the front guide.
        for i in range(8):
            t=i*tau/8
            a=radial(off-.015,.10,t)
            b=radial(off-.015,r-.075,t+.22)
            c=radial(off-.015,r-.075,t-.22)
            m.beam(a,b,.035,.032,paint)
            m.beam(a,c,.035,.032,paint)
        hoop_section(m,off-.032,off+.012,.100,.166,olive,22)
    else:
        m.disc(O,X,r,.391,wire,n)
        m.lathe(O,X,[(.198,r-.027),(.219,r-.036),(.219,r-.081),(.203,r-.123),(.204,.135),(.240,.11)],[iron,paint,olive,tint(olive,.71),cast],n,True)
    m.lathe(O,X,[(.175,.132),(.215,.128),(.224,.115),(.226,.083),(.244,.070),(.249,.062)],[cast,lip,paint,cast,lip],m.q(18,9,7))
    if m.high:
        for i in range(8):m.bolt(radial(.224,.099,i*pi*.25),X,.013,bolt)
        m.bolt(X*.249,X,.025,iron)

def shoe(m,h):
    # Centre of the pin path. X across, +Y toward the suspension, +Z direction of travel.
    w=dims(h)[3]
    if not m.high:
        m.box(O,(w,.046,.161),track)
        m.box((0,-.030,0),(w*.95,.022,.045),cleat)
        return
    a=w*.5
    # Cast sole with dog-ear ends and a recessed ridge on either side.
    loop=chamfer_loop(a-.011,-.068,.071,.026,.017)
    m.loft([hloop(loop,-.018),hloop(loop,.023)],track,caps=True)
    if h:
        m.box((0,-.027,.002),(w*.98,.021,.028),track)
    for side in (-1,1):
        s=side
        if h:
            m.box((s*(a-.059),-.033,.004),(.091,.033,.081),cleat,roty(-s*.15))
            m.box((s*.092,-.034,-.010),(.12,.029,.033),cleat,roty(s*.23))
        else:
            m.box((s*(a*.60),-.033,.008),(w*.399,.032,.041),cleat,roty(-s*.25))
            m.box((s*(a-.036),-.029,-.010),(.056,.027,.079),track)
        m.box((s*(a-.061),.003,.072),(.096,.042,.040),track)
        m.rod((s*(a-.030),.004,.074),(s*(a+.007),.004,.074),.022,iron,6)
        m.box((s*.094,.002,-.071),(.083,.039,.041),track)
    m.box((0,.001,.072),(.10,.038,.044),wire)
    a=np.array([[-.035,-.044],[.035,-.044],[.035,.045],[-.035,.045]])
    b=a*v(.37,.48)
    m.loft([hloop(a,.021),hloop(b,.123 if h else .106)],iron,caps=True)
    m.box((0,-.035,-.018),(.104,.031,.038),cleat)

def rocker(m,h):
    # Unit-long trailing arm. Runtime basis scales the centreline and preserves bearing diameters.
    m.box((0,0,.5),(.074,.107,.99),olive,e=.014 if m.high else 0)
    if m.high:
        m.disc((0,0,.08),X,.112,.097,tint(olive,.8),10)
        m.disc((0,0,.92),X,.122,.09,olive,10)

def fixed(m,h):
    cnt,r,y,_=dims(h)
    for s in (-1,1):
        with m.at(O,np.diag([s,1,1])):
            if m.near:
                for z in np.linspace(-2.1,2.1,cnt):
                    m.rod((.92,.696,z-.226),(1.075,.696,z-.226),.096,tint(olive,.63),m.q(10,6,4))
                    if m.high:
                        m.disc((1.073,.696,z-.226),X,.056,.029,lead,9)
                for z in ([-1.68,-.84,0,.84,1.68] if h else [-1.575,-.525,.525,1.575]):
                    m.rod((.94,1.029,z),(1.23,1.029,z),.069,olive,m.q(10,6,4))
                    m.disc((AXLE,1.029,z),X,.124,.365,wire,m.q(14,8,5))
                    m.disc((AXLE+.19,1.029,z),X,.092,.036,cast,m.q(12,6,5))
                    if m.high:m.bolt((AXLE+.211,1.029,z),X,.035,olive)
                for f in (-1,1):
                    m.rod((.923,END_Y,f*END_Z),(1.28,END_Y,f*END_Z),.104,olive,m.q(14,8,5))
                    if m.high:
                        m.beam((1.008,.694,f*2.463),(1.056,END_Y,f*END_Z),.127,.161,tint(olive,.81),X,.02)
                        m.disc((1.097,END_Y,f*END_Z),X,.143,.065,olive,14)
            else:
                wheel=Mesh(2)
                roadwheel(wheel,h)
                for z in np.linspace(-2.1,2.1,cnt):m.scatter(wheel,(AXLE,y,z))
                roller=Mesh(2)
                endwheel(roller,h,False)
                for f in (-1,1):m.scatter(roller,(AXLE,END_Y,f*END_Z))
                path=contact_path(h)
                path=np.vstack((path[:-1:3],path[-1]))
                normals=normalized(np.roll(path,-1,axis=0)-np.roll(path,1,axis=0))
                normals=normals[:,[1,0]]*[1,-1]
                side=np.column_stack([np.zeros(len(path)),path])
                inner=np.column_stack([np.zeros(len(path)),path+normals*.036])
                outer=np.column_stack([np.zeros(len(path)),path-normals*.038])
                for f in (-1,1):
                    off=(AXLE+dims(h)[3]*.5*f)*X
                    m.strip(inner+off,outer+off,track,flip=f<0)
                for a,f in ((outer,True),(inner,False)):
                    m.strip(a+(AXLE-.3)*X,a+(AXLE+.3)*X,track,flip=f)

def contact_path(h):
    cnt,r,y,w=dims(h)
    R=r+RIM
    pairs=[(END_Y,-END_Z,END_R)]+[(y,z,R) for z in np.linspace(-2.1,2.1,cnt)]+[(END_Y,END_Z,END_R)]
    tangents=[]
    for (ay,az,ar),(by,bz,br) in zip(pairs,pairs[1:]):
        dy,dz=by-ay,bz-az
        tangents.append(atan2(dy,dz)-asin((br-ar)/sqrt(dy*dy+dz*dz)))
    path=[]
    for i,(cy,cz,rr) in enumerate(pairs):
        a=tangents[i-1] if i>0 else -pi
        b=tangents[i] if i<len(tangents) else pi
        for t in np.linspace(a,b,max(2,ceil((b-a)/.13))):
            path.append((cy-rr*cos(t),cz+rr*sin(t)))
    return np.array(path)

