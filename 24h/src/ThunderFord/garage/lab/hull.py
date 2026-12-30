"""Welded lower hull, over-track sponsons, deck and field stowage."""
from fittings import *
import bogie

def envelope(h):
    return (1.005,1.505,1.367,-2.465,2.59) if h else (1.055,1.45,1.23,-2.285,2.53)

def hull(m,h):
    low,lip_x,roof_x,front,back=envelope(h)
    lip_y=1.245
    def front_z(y):return -3.12+(front+3.12)*(y-low)/(1.72-low)
    def rear_z(y):return 3+(back-3)*(y-low)/(1.72-low)
    def lip_ring(y,wx,skew=0.):
        return hloop(chamfer_loop(wx,front_z(y)+skew,rear_z(y)-skew,.22,.21,.165,.127),y)
    # Riveted keel, forward and aft knuckles and broad side overhang.
    belly=hloop(chamfer_loop(.96,-2.54,2.56,.068,.12,.076,.108),.41)
    bottom=hloop(chamfer_loop(.985,-3.12,3.,.082,.12,.075,.095),low)
    shelf=hloop(chamfer_loop(.985,front_z(lip_y),rear_z(lip_y),.071,.073),lip_y)
    m.loft([belly,bottom,shelf],[tint(olive,.79),paint])
    first=lip_ring(lip_y,lip_x)
    last=lip_ring(1.72,roof_x)
    if m.high:
        m.loft([first,lip_ring(1.269,lip_x-.005),lip_ring(1.708,roof_x+.009),last],[lip,paint,wear(paint,.85)],caps=False)
        m.face(first,olive)
        m.face(last,paint,True)
    else:m.loft([first,last],paint)
    seam(m,last+Y*.003,.009,lip,True)
    # The central back and front faces meet on the same plane.
    if m.near:
        m.rod((-.916,low,-3.116),(.916,low,-3.116),.034,lip,m.q(9,5,4))
        m.rod((-.899,low,3.002),(.899,low,3.002),.024,olive,m.q(8,4,4))
        seam(m,[(-.91,.44,-2.574),(.91,.44,-2.574)],.012)
        m.box((0,.472,2.553),(1.355,.122,.123),olive,e=.018 if m.high else 0)
        for s in (-1,1):
            shackle(m,(s*.754,low-.104,-3.015),roty(pi)@rotx(.29),h)
            shackle(m,(s*.752,low-.097,2.932),rotx(.19),h)
            for t in (-1,1):
                m.box((s*.754,low-.26,t*2.774),(.139,.335,.156),olive,rotx(t*.615))
            m.box((s*.58,.62,2.734),(.209,.27,.029),olive,rotx(.679))
    # Fixed ring below the rotating part.
    n=m.q(44,22,12)
    m.disc((0,1.716,-.30),Y,1.196 if h else 1.111,.065,olive,n)
    m.disc((0,1.762,-.30),Y,1.157 if h else 1.055,.051,wire,n)
    if m.high:
        for i in range(32):
            a=tau*i/32
            r=1.167 if h else 1.078
            m.bolt((cos(a)*r,1.749,-.30+r*sin(a)),Y,.017)
    # Front armoured fixtures on the glacis.
    slope=atan2(1.72-low,front+3.12)
    with m.at((0,low,-3.12),rotx(-slope)):
        glacis(m,h,sqrt((1.72-low)**2+(front+3.12)**2),slope)
    with m.at((0,low,3.),rotx(atan2(1.72-low,3.-back))):
        aft(m,h,sqrt((1.72-low)**2+(3.-back)**2))
    if h and m.near:
        recovery_bridle(m,low)
    engine_deck(m,h)
    fenders(m,h)
    stow(m,h)
    bogie.fixed(m,h)

def recovery_bridle(m,low):
    # A slung recovery line below the service door. The thimbles sit on the tow
    # pins above the lower edge, clear of the four exhaust outlets.
    route=curved([(-.751,low-.127,3.084),(-.647,low-.177,3.077),(-.462,low-.241,3.016),(-.11,low-.286,2.999),(.177,low-.271,3.013),(.517,low-.185,3.037),(.755,low-.13,3.086)],m.q(5,2,1))
    m.tube(route,.023,wire,m.q(9,5,4))
    for sign in (-1,1):
        with m.at(O,np.diag([sign,1.,1.])):
            m.hoop((.755,low-.116,3.081),Z,.061,.018,iron,m.q(14,8,4),m.q(6,4,3))
            m.rod((.547,low-.204,3.044),(.661,low-.153,3.079),.036,track,m.q(10,6,4))
            if m.high:
                m.box((.412,low-.238,2.921),(.073,.114,.229),olive,rotx(-.207),e=.013)
                m.box((.412,low-.233,3.03),(.086,.112,.033),lip)
                m.bolt((.412,low-.198,3.047),Z,.013,iron)
    if m.high:
        curves=np.array(route)
        f=np.linspace(0,tau*7.5,len(route))
        m.tube(curves+np.column_stack((np.zeros_like(f),.021*np.sin(f),.021*np.cos(f))),.005,iron,4)

def glacis(m,h,L,slope):
    # Driver's hood, dual protected periscopes and offset gunner ball.
    x=-.482 if not h else -.532
    z=L*.689
    if h:
        m.box((x,.021,z),(.620,.075,.442),olive,e=.018 if m.high else 0)
        m.box((x,.070,z),(.58,.058,.345),cast,e=.017 if m.high else 0)
        m.box((x,.115,z+.034),(.475,.093,.122),paint,e=.016 if m.high else 0)
        if m.near:
            m.box((x,.167,z+.026),(.381,.009,.044),soot)
            m.box((x,.172,z+.019),(.286,.008,.024),lens)
            m.box((x,.169,z+.075),(.441,.047,.066),olive,rotx(.30))
            for sign in (-1,1):hinge(m,(x+sign*.19,.082,z-.157),.15)
            grasp(m,(x,.10,z-.11),.17,.035,.011)
    else:
        m.slab((x,.027,z),(.677,.068,.569),.095,olive,steps=m.q(3,1,1),b=.015 if m.high else 0)
        m.slab((x,.064,z),(.622,.077,.51),.114,cast,steps=m.q(3,1,1),b=.021 if m.high else 0)
        if m.near:
            for sign in (-1,1):
                with m.at((x+sign*.133,.106,z+.104),rotx(slope-.14)):
                    periscope(m,O,.151,single=True)
                hinge(m,(x+sign*.155,.079,z-.231),.187)
            grasp(m,(x,.098,z-.09),.183,.042,.013)
            seam(m,[(x-.247,.103,z-.02),(x+.247,.103,z-.02)],.008,lip)
    x=.541 if h else .487
    z=L*.664
    n=m.q(22,12,7)
    m.disc((x,.038,z),Y,.246,.105,olive,n)
    m.disc((x,.089,z),Y,.222,.036,cast,n)
    with m.at((x,.065,z),rotx(slope-pi*.5+.03)):
        m.orb(O,(.18,.17,.176),cast,m.q(18,10,6),m.q(9,5,3))
        m.rod((0,.11,0),(0,.231,0),.089,olive,n,.052)
        if m.near:
            m.rod((0,.184,0),(0,.447 if h else .361,0),.035,wire,m.q(12,7,4),.027)
            m.disc((0,.446 if h else .36,0),Y,.037,.055,lead,m.q(10,6,4))
            m.disc((0,.475 if h else .389,0),Y,.019,.006,pitch,m.q(8,5,4))
            if m.high:
                m.disc((-.094,.155,.027),Y,.039,.031,lead,10)
                m.disc((-.094,.173,.027),Y,.024,.012,lens,10)
                for j in range(4):
                    m.disc((0,.238+j*.023,0),Y,.039,.011,lead,9)
    if m.high:
        for i in range(10):
            a=i*tau/10
            m.bolt((x+.209*cos(a),.105,z+.209*sin(a)),Y,.014,iron)
    if m.near:
        # Low splash deflector and a transverse rack of spare links.
        for s in (-1,1):
            m.beam((s*.033,.027,.339),(s*.94,.024,.319),.02,.057,lip,Z)
            m.box((s*.922,.041,.311),(.071,.091,.086),cast)
        for i in range(6):
            x=(i-2.5)*.185
            m.box((x,.047,.174),(.169,.073,.232),track)
            m.box((x,.092,.174),(.065,.041,.215),iron)
            if m.high:
                m.disc((x+.081,.058,.177),Z,.023,.234,wire,7)
                for s in (-1,1):m.box((x,.097,.174+s*.078),(.142,.031,.048),cleat,roty(s*.02))
        for s in (-1,1):
            m.box((s*.356,.121,.176),(.04,.026,.296),olive)
            m.bolt((s*.356,.134,.058),Y,.014,bolt)
    if m.high:
        for s in (-1,1):seam(m,[(s*1.017,.006,L*.32),(s*.954,.005,L*.95)],.009,lip)

def headlight(m,p,reverse=False):
    with m.at(p):
        m.box((0,.053,.026),(.128,.125,.09),olive)
        if not m.near:
            m.box((0,.162,0),(.212,.191,.21),cast);return
        m.lathe((0,.16,.01),-Z,[(-.14,.052),(-.075,.103),(.072,.108),(.089,.113),(.11,.103),(.114,.09)],[olive,paint,lip,iron,wire],m.q(18,9,6))
        m.disc((0,.16,-.106),Z,.088,.009,mask if reverse else lamp,m.q(15,8,5))
        if m.high:
            if reverse:
                m.disc((0,.16,-.112),Z,.086,.014,olive,16)
                m.box((0,.163,-.125),(.142,.018,.019),lens)
                m.box((0,.196,-.134),(.139,.041,.042),olive)
            else:
                for i in range(-3,4):
                    x=i*.021
                    r=sqrt(.083**2-x*x)
                    m.box((x,.16,-.113),(.004,r*2,.003),tint(lamp,.85))
                m.box((0,.236,-.133),(.14,.015,.074),olive,rotx(.19))
            for zz in (-.125,.048):
                m.tube([[-.134,.002,zz],[-.142,.217,zz],[-.107,.287,zz],[.107,.287,zz],[.142,.217,zz],[.135,.002,zz]],.009,iron,6)
            for xx in (-.126,.126):m.rod((xx,.25,-.125),(xx,.25,.048),.009,iron,6)
            m.tube([(0,.143,.128),(.048,.063,.217),(.158,.019,.253),(.199,-.014,.226)],.011,rubber,6)

def engine_deck(m,h):
    with m.at((0,1.72,0)):
        # Inspection plate ahead of ring, offset air scoop behind the bow.
        if m.near:
            m.box((0,.006,-1.973),(1.295,.021,.313),olive)
            m.box((0,.023,-1.969),(1.261,.022,.281),paint)
            if h:
                for s in (-1,1):periscope(m,(s*.523,.009,-2.29),.21)
            else:
                periscope(m,(-.503,.033,-1.997),.24)
                m.disc((.464,.054,-1.989),Y,.111,.058,cast,m.q(16,9,4))
            for z in [-2.082,-1.858]:rivets(m,(-.58,.033,z),(.58,.033,z),Y,7)
        m.box((0,.009,1.721),(2.173,.029,1.477),tint(olive,.82))
        if h:
            for s in (-1,1):
                louver(m,(s*.727,.019,1.813),(.69,1.28),18)
            m.box((0,.041,1.835),(.696,.041,1.254),paint,e=.012 if m.high else 0)
            if m.near:
                fan(m,(0,.057,1.732),.29)
                m.box((0,.071,2.212),(.596,.028,.237),olive)
                grasp(m,(0,.087,2.211),.234,.036)
                for s in (-1,1):
                    hinge(m,(s*.231,.064,1.246),.212)
                    rivets(m,(s*.321,.064,1.245),(s*.321,.064,2.414),Y,7)
                    m.disc((s*1.127,.046,1.335),Y,.096,.075,olive,13)
        else:
            for s in (-1,1):
                louver(m,(s*.531,.017,1.256),(.986,.416),7)
                fan(m,(s*.592,.019,1.97),.421,s>0)
            m.box((0,.051,1.962),(.246,.060,.892),paint,e=.012 if m.high else 0)
            if m.near:
                for z in [1.701,2.221]:
                    m.disc((0,.089,z),Y,.082,.037,olive,m.q(15,8,4))
                    m.box((0,.119,z),(.104,.018,.023),lip)
                grasp(m,(0,.079,1.986),.132,.032,.011,roty(pi/2))
                for s in (-1,1):
                    hinge(m,(s*.686,.053,2.392),.229)
                    rivets(m,(s*1.041,.025,1.471),(s*1.041,.025,2.362),Y,6)
        if m.high:
            for s in (-1,1):
                x=s*(1.188 if h else 1.143)
                for z in (.919,2.282):
                    m.disc((x,.015,z),Y,.073,.041,olive,13)
                    m.disc((x,.049,z),Y,.058,.037,paint,12)
                    m.box((x,.074,z),(.082,.023,.025),bolt,roty(s*.56))
                m.box((s*1.047,.016,.749),(.102,.041,.27),tint(paint,.92))
                grasp(m,(s*1.047,.033,.747),.208,.049,.012,roty(pi/2),mat=lip)

def aft(m,h,L):
    # Rear slope. Local -Z is the upper edge and +Y points aft.
    m.slab((0,.013,-.576*L),(.994,.05,.711*L),.086,olive,steps=m.q(3,1,1))
    m.slab((0,.051,-.576*L),(.916,.064,.622*L),.075,paint,steps=m.q(3,1,1),b=.017 if m.high else 0)
    if m.near:
        for s in (-1,1):
            hinge(m,(s*.282,.078,-.871*L),.212)
            rivets(m,(s*.407,.085,-.752*L),(s*.407,.085,-.369*L),Y,4,.016)
            m.box((s*.283,.109,-.329*L),(.095,.067,.117),olive)
            m.bolt((s*.283,.142,-.332*L),Y,.022,iron)
        grasp(m,(0,.085,-.377*L),.205,.058,.014)
        m.box((0,.098,-.668*L),(.274,.039,.117),wire)
        m.box((0,.122,-.665*L),(.25,.013,.086),tint(olive,.86))
        if m.high:
            for i in range(7):
                m.box((-.101+i*.033,.132,-.665*L),(.017,.004,.029 if i%3 else .047),tint(white,.69))
    for s in (-1,1):
        x=s*(.812 if h else .756)
        z=-L*.605
        m.box((x,.048,z),(.393,.116,.325),olive,e=.029 if m.high else 0)
        if h:
            m.box((x,.114,z),(.355,.103,.284),cast,e=.023 if m.high else 0)
            for sign in (-1,1):
                with m.at((x+sign*.079,.139,z),rotx(.852)):
                    m.lathe(O,Y,[(0,.078),(.143,.074),(.174,.081),(.191,.076),(.191,.055),(.086,.055)],[smoke,rust,smoke,iron,soot],m.q(15,8,5),False)
                    m.disc((0,.10,0),Y,.062,.01,pitch,m.q(12,6,4))
        else:
            m.disc((x,.119,z),Y,.151,.065,smoke,m.q(19,10,6))
            with m.at((x,.143,z),rotx(.839)):
                m.lathe(O,Y,[(-.053,.119),(.148,.114),(.177,.126),(.198,.126),(.21,.103),(.052,.103)],[smoke,rust,smoke,iron,soot],m.q(17,10,5),False)
                m.disc((0,.078,0),Y,.109,.012,pitch,m.q(14,8,5))
        if m.near:
            # Bent sheet protector over each exhaust.
            m.box((x,.165,z-.172),(.435,.333,.029),paint,rotx(-.183),e=.01 if m.high else 0)
            for sx in (-1,1):
                m.box((x+.205*sx,.083,z-.066),(.026,.185,.232),olive)
                m.bolt((x+.165*sx,.107,z+.111),Y,.018)
            x=s*1.068
            m.box((x,.075,-L*.717),(.128,.119,.167),olive)
            m.disc((x,.144,-L*.717),Y,.049,.026,rear_lamp,m.q(13,7,4))
            m.box((x,.139,-L*.786),(.141,.095,.026),lip)
        if m.high:
            rivets(m,(s*.526,.012,-.920*L),(s*1.041,.012,-.920*L),Y,5,.012)
            seam(m,[(s*.511,.008,-.961*L),(s*1.034,.008,-.961*L)],.009)

def fenders(m,h):
    for s in (-1,1):
        with m.at(O,np.diag([s,1,1])):
            edge=1.638 if h else 1.588
            x=.5*(.952+edge)
            width=edge-.952
            m.box((x,1.243,0),(width,.054,5.691),olive)
            for f in (-1,1):
                # Articulated over-track mudguard ends and rubber flaps.
                m.box((x,1.197,f*3.018),(width,.049,.427),paint,rotx(f*.355))
                m.box((x,1.052,f*3.223),(width,.044,.163),tint(paint,.81),rotx(f*1.158))
                if m.near:
                    m.disc((x,1.284,f*2.835),X,.031,width+.016,lip,m.q(8,5,4))
                    m.box((x,.874 if f==1 else .917,f*3.238),(width*.958,.269 if f==1 else .182,.037),rubber,rotx(-f*.146))
                    for j in (-1,0,1):
                        m.bolt((x+j*width*.354,1.044,f*3.249),f*Z,.018,iron)
                    if m.high:
                        for side in (-1,1):
                            xx=x+side*width*.319
                            m.box((xx,1.227,f*3.028),(.042,.019,.364),lip,rotx(f*.355))
                            m.rod((xx,.755 if f==1 else .846,f*3.271),(xx,.996,f*3.238),.009,rubberlip,5)
            m.box((edge-.022,1.255,0),(.057,.091,5.685),tint(paint,.89))
            if h:
                # Offset side skirts. Small gaps and offset hems expose moving wheels.
                for i in range(5):
                    z=-2.19+i*1.096
                    base=.845+[0.,.04,.0,.012,.058][i]
                    with m.at((edge,1.272,z),rotx((i-2)*.007)@rotz(.045+(i%2)*.019)):
                        height=1.272-base
                        m.box((0,-height*.5,0),(.043,height,1.079),tint(paint,[.88,.96,.91,.84,.92][i]),e=.008 if m.high else 0)
                        if m.near:
                            m.box((.023,-height+.022,0),(.025,.020,1.074),lip)
                            for sign in (-1,1):
                                m.box((.029,-.051,sign*.388),(.033,.139,.077),olive)
                                m.bolt((.047,-.081,sign*.388),X,.019)
                        if m.high:
                            for sign in (-1,1):
                                m.box((.021,-height*.489,sign*.172),(.019,.034,.316),tint(paint,.77),rotx(sign*.24))
                                m.bolt((.025,-height+.071,sign*.454),X,.014,wire)
                                m.bolt((.048,-.019,sign*.388),X,.015,lip)
                                m.box((.031,-height+.041,sign*.389),(.022,.035,.129),tint(olive,.76))
                            m.box((.022,-.082,0),(.025,.018,1.061),tint(olive,.89))
            elif m.near:
                for z in (-2.35,-1.6,-.78,.04,.86,1.68,2.46):
                    m.box((edge-.021,1.23,z),(.058,.121,.083),olive)
                    m.bolt((edge+.011,1.232,z),X,.015)
                    if m.high:
                        m.beam((1.397,1.409,z),(edge-.023,1.269,z),.033,.028,olive,Z)
            if m.high:
                for f in (-1,1):
                    m.rod((edge-.013,1.276,f*2.851),(edge-.013,1.132,f*3.208),.021,lip,6)
            headlight(m,(1.395 if h else 1.331,1.277,-2.737),s<0)

def drum(m,p,r,L,h):
    with m.at(p):
        n=m.q(24,12,6)
        a=L*.5
        m.lathe(O,Z,[(-a,r*.927),(-a+.024,r),(.96*a,r),(a,r*.94)], [lip,tint(paint,.89),lip],n)
        if m.near:
            for sign in (-1,1):
                z=a*sign
                m.disc((0,0,z),Z,r*.874,.024,olive,n)
                m.disc((0,0,z+sign*.011),Z,r*.767,.019,tint(paint,.93),n)
                m.disc((0,.083,z+sign*.026),Z,.033,.024,wire,9)
                m.disc((0,0,z*.58),Z,r*1.021,.043,wire,n)
                m.box((r*.79,-.097,z*.58),(.058,.186,.054),iron,rotz(-.29))
                m.box((r*.94,-.19,z*.58),(.094,.047,.088),olive)
            if m.high:
                for f in (-.88,0,.88):m.disc((0,0,a*f),Z,r*1.022,.018,lip,19)
                m.disc((0,r,-.289),Y,.046,.058,wire,10)
                m.bolt((0,r+.028,-.289),Y,.036,bolt)

def stow(m,h):
    # Field alterations are deliberately asymmetric.
    for s in (-1,1):
        with m.at(O,np.diag([s,1,1])):
            x=1.541 if h else 1.46
            if h:
                tin(m,(1.523,1.441,-1.823),(.254,.329,1.085),mat=paint)
                tin(m,(1.531,1.404,-.753),(.267,.247,.951))
                drum(m,(1.54,1.496,1.927),.204,1.326,h)
                if s==1:tin(m,(1.527,1.426,.331),(.251,.302,1.021),mat=paint)
                else:roll(m,(1.522,1.445,.377),.153,1.018,roty(pi/2),bag)
            else:
                tin(m,(1.429,1.431,-1.854),(.291,.294,.986),mat=tint(paint,.89))
                if s>0:
                    tin(m,(1.444,1.421,-.846),(.275,.267,.923))
                    drum(m,(1.458,1.479,1.983),.182,1.271,h)
                    roll(m,(1.462,1.422,.614),.127,1.138,roty(pi/2),canvas)
                else:
                    tin(m,(1.427,1.44,2.14),(.307,.319,1.09),mat=tint(paint,.97))
                    # A rough birch unditching pole with sawn ends and binding bands.
                    a,b=v(1.483,1.393,-1.15),v(1.472,1.401,1.386)
                    m.rod(a,b,.113,bark,m.q(13,8,5),.106)
                    if m.near:
                        m.disc(a-Z*.007,Z,.093,.014,cut,m.q(11,7,4))
                        m.disc(b+Z*.007,Z,.095,.012,cut,m.q(11,7,4))
                        for t in (.109,.858):
                            m.disc(mix(a,b,t),Z,.119,.044,wire,m.q(14,7,4))
                            m.box(mix(a,b,t)+v(.063,-.075,0),(.098,.124,.044),iron)
                        if m.high:
                            rng=np.random.default_rng(514)
                            for i in range(17):
                                t=rng.uniform(.04,.81)
                                ang=rng.uniform(-1.18,1.43)
                                offset=v(.107*cos(ang),.107*sin(ang),0)
                                m.rod(mix(a,b,t)+offset,mix(a,b,t+rng.uniform(.03,.179))+offset,.007,tint(bark,rng.uniform(.66,1.58)),5,.002)
            if not m.near:continue
            # Cable at shoulder height follows overhanging armour.
            path=curved([(x-.068,1.626,-2.068),(x-.108,1.674,-1.497),(x-.11,1.641,-.81),(x-.136,1.61,.017),(x-.139,1.632,.756),(x-.132,1.633,1.094),(x-.11,1.688,1.686)],m.q(4,1,1))
            m.tube(path,.021,wire,m.q(8,4,3))
            for f in (0,-1):
                p=path[f]
                m.disc(p,Z,.034,.107,iron,7)
                if m.high:m.hoop(p+Z*(-.096 if f==0 else .096),X,.058,.015,wire,12,5)
            if m.high:
                a=np.linspace(0,7*tau,len(path))
                lines=np.array(path)+np.column_stack((.019*np.cos(a),.019*np.sin(a),np.zeros_like(a)))
                m.tube(lines,.004,iron,4)
                for z in (-1.603,-.926,.265,1.036):
                    m.box((x-.139,1.631,z),(.162,.077,.041),lip,rotz(-.31))
                    m.bolt((x-.062,1.661,z),X,.013)
            if s==-1:
                # A small pick and its retaining clamps on the sloped port-side shelf.
                a,b=v(x-.107,1.743,.94),v(x-.094,1.741,2.198)
                m.rod(a,b,.026,wood,m.q(8,5,4))
                m.box(b,(.119,.073,.103),lead,e=.014 if m.high else 0)
                m.rod(b+X*.017,b+X*.211-Y*.055,.046,iron,m.q(7,4,3),.009)
                m.box(b-X*.095-Y*.009,(.145,.039,.146),iron,rotz(.17))
                for t in (.17,.71):
                    p=mix(a,b,t)
                    m.box(p-Y*.052-X*.048,(.202,.157,.047),olive)
                    m.box(p-Y*.026,(.097,.119,.047),olive)
                    if m.high:m.bolt(p+Y*.037,Y,.013)
            else:
                # Narrow shovel, aft-facing blade.
                a,b=v(x-.132,1.712,-2.027),v(x-.118,1.711,-.977)
                m.rod(a,b,.023,wood,m.q(9,5,4))
                m.disc(a,X,.023,.149,wood,7)
                m.box(b+Z*.128,(.202,.038,.296),wire,rotx(-.031),e=.016 if m.high else 0)
                for t in [.136,.812]:
                    p=mix(a,b,t)
                    m.box(p-Y*.048-X*.051,(.182,.157,.045),olive)
                    m.box(p-Y*.018,(.086,.115,.045),olive)
                    if m.high:m.bolt(p+Y*.041,Y,.013)

