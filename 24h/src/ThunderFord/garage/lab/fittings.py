"""Hand-built period fittings shared by the two machines, in local coordinates."""
from forms import *

def grasp(m,p,width=.20,height=.064,rad=.012,R=I,mat=iron):
    if not m.near:return
    with m.at(p,R):
        a=width*.5
        b=min(height*.48,a*.4)
        if m.high:
            m.tube([[-a,-rad,0],[-a,height-b,0],[-a+b*.35,height-b*.24,0],[-a+b,height,0],[a-b,height,0],[a-b*.35,height-b*.24,0],[a,height-b,0],[a,-rad,0]],rad,mat,6)
            for sign in (-1,1):m.disc((a*sign,.004,0),Y,rad*1.6,.011,lip,7)
        else:
            m.tube([[-a,0,0],[-a,height,0],[a,height,0],[a,0,0]],rad*1.2,mat,4,False,False)

def seam(m,path,r=.008,mat=lip,loop=False):
    if m.high:m.tube(path,r,mat,5,loop)

def rivets(m,a,b,normal,n,r=.014,mat=bolt):
    if m.high:
        for t in np.linspace(0.,1.,n):m.bolt(mix(a,b,t),normal,r,mat)

def hinge(m,p,w=.24,R=I,mat=paint):
    if not m.near:return
    with m.at(p,R):
        m.box((0,.009,0),(w*.85,.023,.105),tint(mat,.87))
        if m.high:
            for i in range(3):
                x=w*(i-1)/3
                m.disc((x,.029,0),X,.024,w*.311,mat if i!=1 else lip,8)
            m.rod((-w*.54,.029,0),(w*.54,.029,0),.011,wire,6)
            for x in [-w*.31,w*.31]:m.bolt((x,.018,.036),Y,.009,bolt)
        else:m.box((0,.021,0),(w,.033,.038),mat)

def tin(m,p,size,R=I,mat=olive):
    """Lapped locker with overhanging lid, two latches and a folded carry grip."""
    x,y,z=np.array(size)*.5
    with m.at(p,R):
        m.box(O,size,mat,e=.014 if m.high else 0)
        if m.near:
            m.box((0,y-.021,0),(x*2+.012,.026,z*2+.01),tint(mat,.67))
            m.box((0,y+.004,0),(x*2+.015,.038,z*2+.014),tint(mat,1.14),e=.008 if m.high else 0)
            for sign in (-1,1):
                zz=z*.67*sign
                m.box((x+.009,y*.61,zz),(.022,y*.79,.050),tint(paint,.91))
                if m.high:
                    m.box((x+.024,y*.68,zz),(.018,.053,.035),wire)
                    m.disc((x+.032,y*.62,zz),Z,.010,.048,iron,6)
                    m.disc((-x-.008,y*.92,zz),Z,.013,.104,wire,7)
            if m.high:
                grasp(m,(0,y+.021,0),min(.21,x*.92),.027,.008,roty(pi/2))
                m.box((x+.004,y*.05,0),(.011,y*.75,z*.57),tint(mat,.91))
                m.box((x+.011,y*.05,0),(.008,y*.45,z*.43),tint(mat,1.21))

def roll(m,p,r,length,R=I,mat=canvas,seed=11):
    """Lumpy tied canvas roll, tied-down profile and recessed tail folds."""
    with m.at(p,R):
        l=length*.5
        if not m.high:
            m.rod((-l,0,0),(l,0,0),r,mat,m.q(12,8,5))
            if m.near:
                for x in [-l*.68,l*.68]:m.disc((x,0,0),X,r*1.03,.052,leather,8)
            return
        rng=np.random.default_rng(seed)
        a=np.linspace(0,tau,16,endpoint=False)
        radial=np.column_stack([np.zeros(len(a)),np.cos(a),np.sin(a)])
        variation=np.sin(a*3+1.23)*.037+np.sin(a*7+.14)*.028
        profile=[(-1,.81),(-.962,.99),(-.90,1.016),(-.78,1.),(-.68,.876),(-.58,.98),(-.42,1.01),(-.19,.986),(.083,1.025),(.31,1.0),(.52,.973),(.65,.879),(.77,1.013),(.938,.995),(.994,.88)]
        rings=[]
        for f,k in profile:
            rad=r*(k+variation+rng.uniform(-.028,.028,size=len(a)))
            q=radial*rad[:,None]+np.column_stack([np.full_like(a,f*l)+rng.uniform(-.008,.008,size=len(a)),np.full_like(a,.011*sin(f*6)),np.full_like(a,.007*cos(f*8))])
            rings.append(q)
        for i in range(len(rings)-1):m.strip(rings[i],rings[i+1],tint(mat,.925+profile[i][1]*.075),True)
        for i in (0,-1):
            sign=(-1 if i==0 else 1)
            end=rings[i]
            centre=end.mean(axis=0)
            I=centre+(end-centre)*.67-X*.017*sign
            m.strip(end,I,tint(mat,.89),True,flip=i==0)
            m.face(I,tint(mat,.69),i==0)
            t=np.linspace(1,2.75*tau,36)
            q=.023+r*(t/t.max())*.44
            seam(m,centre+np.column_stack([np.full_like(t,-.012*sign),q*np.cos(t),q*np.sin(t)]),.006,tint(mat,1.14))
        for f in (-.68,.65):
            x=f*l
            m.lathe(O,X,[(x-.027,r*.933),(x-.020,r*.957),(x+.020,r*.954),(x+.027,r*.932)],leather,14,False)
            m.box((x,r*.94,0),(.059,.017,.069),wire)
            m.box((x,r*.952,0),(.039,.018,.049),leather)
        seam(m,[row[2]+Y*.002 for row in rings],.005,tint(mat,1.15))

def rucksack(m,p,size,R=I,mat=tarpaulin,seed=209):
    """Rounded soft pack with lid, tie tapes and pockets."""
    with m.at(p,R):
        x,y,z=np.array(size)*.5
        if not m.high:
            m.box(O,size,mat,e=.034 if m.near else 0)
            return
        rng=np.random.default_rng(seed)
        poly=rounded((-x,-z,x,z),min(.073,x*.58,z*.59),2)
        rings=[]
        for f,k in [(-1,.77),(-.71,1),(-.33,.97),(.05,1.035),(.64,.985),(.91,.93),(1,.67)]:
            ring=hloop(poly*k,f*y)
            ring+=rng.uniform(-.009,.009,ring.shape)
            rings.append(ring)
        m.loft(rings,mat,True)
        m.slab((0,y*.69,z*.88),(x*1.85,y*.58,.077),.03,tint(mat,1.06),b=.014)
        for s in (-1,1):
            xx=x*.56*s
            m.box((xx,-y*.15,z+.003),(.035,y*1.29,.027),leather)
            m.box((xx,y*.37,z+.019),(.048,.038,.02),iron)
            m.box((xx,y-.007,0),(.035,.022,z*1.89),leather)
        grasp(m,(0,y-.003,0),x*.63,.042,.011,mat=khaki)

def shackle(m,p,R=I,large=False):
    """Forged tow clevis, local Z pointing out from plate."""
    f=1.25 if large else 1.
    with m.at(p,R):
        m.box((0,0,.015),(.17*f,.137*f,.073),olive,e=.014 if m.high else 0)
        if not m.near:return
        for s in (-1,1):
            x=.054*f*s
            m.box((x,0,.079),(.038*f,.095*f,.112),cast,e=.009 if m.high else 0)
            if m.high:m.disc((x,0,.131),X,.051*f,.04*f,cast,11)
        m.disc((0,0,.122),X,.026*f,.199*f,iron,m.q(9,6,5))
        m.bolt((.096*f,0,.122),X,.029*f,bolt)
        if m.high:
            arcpath=[v(0,.040,.128),v(0,.057,.181),v(0,.031,.227),v(0,-.033,.243),v(0,-.106,.214),v(0,-.11,.165),v(0,-.042,.131),v(0,.040,.128)]
            m.tube(arcpath,.016*f,iron,7)

def periscope(m,p,w=.185,R=I,single=False):
    """Hooded glass, viewing toward local -Z."""
    with m.at(p,R):
        m.box((0,.037,0),(w+.061,.091,.136),olive,e=.011 if m.high else 0)
        if not m.near:return
        m.box((0,.054,-.067),(w+.021,.053,.024),pitch)
        m.box((0,.058,-.08),(w,.038,.012),lens)
        m.box((0,.093,-.012),(w+.058,.026,.172),paint,e=.009 if m.high else 0)
        if m.high:
            if not single:m.box((0,.055,-.087),(.013,.052,.023),wire)
            for s in (-1,1):m.bolt((s*(w*.5+.014),.103,.02),Y,.012,bolt)

def louver(m,p,size,num,R=I):
    """Armoured ventilation grille in the horizontal plane."""
    with m.at(p,R):
        x,z=np.array(size)*.5
        m.box((0,.013,0),(x*2,.037,z*2),olive)
        m.box((0,.034,0),(2*x-.055,.016,2*z-.054),soot)
        if not m.near:return
        gaps=(num if m.high else max(4,num//2))
        dx=(z*2-.063)/gaps
        for i in range(gaps):
            zz=(i-(gaps-1)*.5)*dx
            m.box((0,.054,zz),(x*2-.063,.014,dx*.83),tint(paint,.78 if m.high else .67),rotx(.52))
        if m.high:
            for s in (-1,1):
                m.box((s*x*.52,.073,0),(.014,.014,2*z-.04),lip)
                rivets(m,(-x+.025,.036,s*(z-.017)),(x-.025,.036,s*(z-.017)),Y,4,.010)

def fan(m,p,r,alternate=False):
    """Inset engine cooling fan with mesh screen and bolted frame."""
    with m.at(p):
        n=m.q(36,16,9)
        m.disc((0,.017,0),Y,r,.045,tint(olive,.79),n)
        m.disc((0,.041,0),Y,r*.906,.009,pitch,n)
        if not m.near:return
        m.lathe(O,Y,[(.031,r),(.064,r*.98),(.067,r*.89),(.047,r*.867)],[cast,paint,lip],n,False)
        if m.high:
            for i in range(10):
                with m.at(O,roty(i*tau/10)):
                    m.box((.39*r,.048,-.15*r),(.77*r,.014,.104),lead,roty(.35))
                a=i*tau/10
                m.bolt((cos(a)*r*.94,.067,sin(a)*r*.94),Y,.013)
            m.disc((0,.052,0),Y,r*.27,.015,olive,17)
            for i in range(-10,11):
                x=r*i*.081
                w=sqrt((r*.88)**2-x*x)
                m.box((x,.066,0),(.009,.009,w*2),wire)
                if i%2==0:m.box((0,.069,x),(w*2,.007,.007),lead)
        else:
            for i in range(-3,4):
                x=r*i*.24
                w=sqrt((r*.85)**2-x*x)
                m.box((x,.063,0),(.023,.016,w*2),wire)
        m.box((0,.08,0),(r*1.92,.023,.033),lip,roty(.57 if alternate else -.57))

