"""One cast-pattern turret and one welded wedge, plus their separate moving guns."""
from fittings import *

def shell(m,h):
    ring=1.111 if h else 1.034
    n=m.q(40,18,10)
    m.lathe(O,Y,[(.039,ring*.962),(.088,ring),(.125,ring),(.145,ring*.986)],[wire,olive,lip],n)
    if h:
        # Lower basket, main plates and narrow rolled lips of the welded pattern.
        profile=[
            (.087,1.094,-.944,1.345,.488,.446,.287,.288),
            (.188,1.282,-1.052,1.49,.532,.486,.312,.30),
            (.293,1.354,-1.092,1.544,.557,.505,.34,.32),
            (1.113,1.202,-.942,1.371,.501,.472,.319,.268),
            (1.177,1.151,-.897,1.315,.469,.451,.293,.271),
            (1.191,1.122,-.874,1.291,.454,.446,.304,.248)
        ]
        if not m.near:profile=[profile[0],profile[2],profile[3],profile[-1]]
        rings=[hloop(chamfer_loop(*row[1:]),row[0]) for row in profile]
        mats=[olive,tint(plate,.90),turret,lip,plate] if m.near else [olive,turret,plate]
        m.loft(rings,mats,caps=False)
        m.face(rings[0],olive)
        m.face(rings[-1],plate,True)
        if m.high:
            for i in [1,2,3,-1]:seam(m,rings[i],.013 if i!=2 else .021,tint(lip,.93),True)
            for j in range(8):seam(m,[rings[2][j],rings[3][j]],.018,lip)
            # Short beads and welded lifting lugs along the rear lip.
            for s in (-1,1):
                with m.at((s*.926,1.078,1.152),roty(s*.66)):
                    m.box((0,.031,0),(.134,.123,.123),olive,e=.014)
                    m.hoop((0,.127,0),Z,.061,.019,cast,13,6)
    else:
        profile=[
            (.089,1.017,-.847,1.158,.478,.318,.449,.356),
            (.132,1.103,-.934,1.27,.481,.369,.466,.398),
            (.211,1.19,-1.004,1.374,.516,.396,.457,.438),
            (.299,1.229,-1.036,1.407,.526,.416,.446,.449),
            (.376,1.237,-1.041,1.42,.527,.414,.451,.45),
            (.497,1.215,-1.034,1.408,.518,.39,.46,.453),
            (.858,1.106,-.972,1.278,.488,.357,.438,.419),
            (.966,1.056,-.935,1.205,.473,.338,.413,.388),
            (1.024,.986,-.886,1.135,.433,.318,.392,.365),
            (1.062,.922,-.84,1.076,.41,.303,.358,.327),
            (1.077,.883,-.812,1.045,.388,.283,.333,.31),
        ]
        if m.lod==1:profile=[profile[i] for i in (0,2,4,6,8,-1)]
        if m.lod==2:profile=[profile[i] for i in (0,4,6,-1)]
        rings=[]
        for row in profile:
            poly=chamfer_loop(*row[1:])
            if m.near:poly=soften(poly,.164,m.q(4,1,1))
            rings.append(hloop(poly,row[0]))
        mats=[olive if i==0 else (turret if profile[i][0]>.211 else cast) for i in range(len(rings)-1)]
        # Soft across vertical meridians as well, giving the casting a rounded shoulder.
        if m.high:
            levels=np.array(rings)
            tangents=np.roll(levels,-1,axis=1)-np.roll(levels,1,axis=1)
            tangents=normalized(normalized(np.roll(levels,-1,axis=1)-levels)+normalized(levels-np.roll(levels,1,axis=1)))
            vertical=np.gradient(levels,axis=0)
            ns=normalized(np.cross(vertical,tangents))
            ns[-1]=normalized(ns[-1]+Y*.83)
            for j in range(len(rings)-1):
                def stage(allrings):
                    a,b=allrings[j+1],allrings[j]
                    c,d=np.roll(a,-1,axis=0),np.roll(b,-1,axis=0)
                    return np.stack((a,c,d,a,d,b),axis=1)
                m.tris(stage(rings),mats[j],stage(ns))
            seam(m,rings[4],.013,tint(cast,.85),True)
        else:m.loft(rings,mats,smooth=.59,caps=False)
        m.face(rings[0],olive)
        m.face(rings[-1],paint,True)
    roof=1.191 if h else 1.077
    turret_fittings(m,h,roof)
    rear_rack(m,h)
    cheeks(m,h)

def turret_fittings(m,h,roof):
    with m.at((0,roof,0)):
        # Commander’s cupola. Thick mask with separate view blocks and dogged lid.
        p=(-.462 if h else -.414,-.013,.432 if h else .372)
        r=.364 if h else .337
        n=m.q(30,16,9)
        with m.at(p,roty(-.188 if h else .099)):
            m.lathe(O,Y,[(-.063,r+.011),(.029,r+.011),(.053,r-.015),(.176,r-.026),(.201,r-.051)],[olive,lip,paint,lip],n)
            m.disc((0,.212,0),Y,r-.041,.037,paint,n)
            m.disc((0,.243,0),Y,r-.063,.041,cast,n)
            if m.near:
                for i in range(8 if h else 6):
                    with m.at(O,roty(tau*i/(8 if h else 6))):
                        m.box((0,.127,-r+.029),(.186,.092,.091),olive,e=.009 if m.high else 0)
                        m.box((0,.132,-r-.017),(.146,.052,.012),pitch)
                        m.box((0,.136,-r-.025),(.119,.031,.009),lens)
                        m.box((0,.173,-r+.005),(.199,.028,.108),paint,rotx(-.17))
                grasp(m,(0,.26,-.081),.219,.052,.014)
                hinge(m,(0,.246,r-.072),.208)
                if m.high:
                    m.lathe(O,Y,[(.229,r-.055),(.236,r-.038),(.255,r-.038),(.269,r-.061)], [olive,lip,cast],n,False)
                    for j in range(8):
                        a=j*tau/8
                        m.bolt(((r-.084)*cos(a),.266,(r-.084)*sin(a)),Y,.011)
                    m.disc((-.104,.281,.095),Y,.059,.042,olive,10)
                    m.box((-.103,.309,.096),(.079,.018,.022),lip,roty(.59))
            if h:
                # Reinforced sight block offset from the lid.
                with m.at((-.21,.197,-.194),roty(.48)):
                    periscope(m,O,.154,single=True)
        # Loader's hatch and shielded roof vent.
        with m.at((.42 if not h else .484,-.008,.208 if not h else .312),roty(.185)):
            if h:
                m.slab((0,.035,0),(.683,.112,.704),.152,olive,steps=m.q(4,2,1),b=.026 if m.high else 0)
                m.slab((0,.094,0),(.599,.062,.628),.133,cast,steps=m.q(3,1,1),b=.016 if m.high else 0)
                for sign in (-1,1):hinge(m,(sign*.186,.112,.283),.131)
                grasp(m,(0,.122,-.167),.177,.044,.013)
            else:
                m.lathe(O,Y,[(-.034,.322),(.023,.311),(.048,.286),(.058,.242)],[olive,paint,lip],n)
                m.disc((0,.085,0),Y,.253,.054,cast,n)
                hinge(m,(0,.069,.221),.238)
                grasp(m,(0,.107,-.128),.18,.045,.013)
                if m.high:
                    m.box((0,.116,.031),(.026,.017,.406),lip)
                    for s in (-1,1):m.bolt((s*.188,.112,.045),Y,.012)
        for s in (-1,1):
            with m.at((s*(.487 if h else .401),-.028,-.483 if h else -.44),roty(-s*.139)):
                m.disc((0,.03,0),Y,.165,.051,olive,m.q(19,9,5))
                periscope(m,(0,.053,0),.207 if s<0 else .148,single=s>0)
        x=.16 if h else .12
        z=.909 if h else .803
        m.lathe((x,0,z),Y,[(-.047,.184),(.031,.185),(.068,.149),(.097,.20),(.133,.193),(.182,.14),(.191,.084)],[olive,wire,soot,olive,paint,lip],m.q(19,10,6))
        if m.high:
            for s in (-1,1):
                m.box((s*.676,.007,-.112),(.078,.053,.171),olive)
                m.hoop((s*.676,.072,-.112),X,.055,.015,lip,12,6)
            m.disc((-.026,.013,-.607),Y,.094,.036,olive,14)
            m.bolt((-.026,.032,-.607),Y,.035)
        # Spring-mounted whip and porcelain insulator.
        p=(-.731 if h else -.692,-.055,.93 if h else .751)
        m.lathe(p,Y,[(-.08,.089),(.063,.085),(.11,.045),(.19,.036),(.228,.028)],[olive,cast,wire,iron],m.q(13,7,5))
        if m.near:
            if m.high:
                for i in range(4):m.disc((p[0],p[1]+.123+.021*i,p[2]),Y,.049,.012,tarpaulin,11)
                for i in range(5):m.disc((p[0],p[1]+.233+.015*i,p[2]),Y,.025,.009,lead,8)
            whip=palette(14,'383a35',.36)
            l=1.328 if h else 1.48
            pts=[np.array(p)+v(-.062*t*t,.192+t*l,.042*t+.208*t*t) for t in np.linspace(.02,1.,m.q(12,5,2))]
            m.tube(pts,.0072 if m.high else .009,whip,5)
            m.disc(pts[-1],Y,.012,.044,whip,6)
        if h:
            # Side-mounted optical end posts characteristic of the welded turret.
            for s in (-1,1):
                with m.at((s*.926,-.092,-.345),np.diag([s,1,1])):
                    m.disc((.203,0,0),X,.132,.608,cast,m.q(20,10,6))
                    m.disc((.389,0,0),X,.147,.082,lip,m.q(18,8,5))
                    m.box((.417,.012,-.077),(.154,.227,.212),olive,e=.021 if m.high else 0)
                    if m.near:
                        m.disc((.412,.018,-.184),Z,.064,.023,lead,12)
                        m.disc((.412,.018,-.198),Z,.048,.009,lens,12)
                        m.box((.411,.097,-.194),(.165,.039,.144),paint,rotx(-.13))
                    if m.high:
                        for i in range(6):
                            t=tau*i/6
                            m.bolt((.506,.105*cos(t),.105*sin(t)),X,.0134)

def rear_rack(m,h):
    # Storage and field equipment most visible from the chase camera.
    if h:
        m.box((0,.688,1.505),(1.676,.518,.293),olive,e=.048 if m.high else 0)
        m.box((0,.922,1.529),(1.727,.084,.333),paint,e=.019 if m.high else 0)
        if m.near:
            for s in (-1,1):
                m.box((s*.621,.816,1.672),(.081,.281,.057),tint(olive,.78))
                m.box((s*.618,.781,1.701),(.053,.104,.037),iron)
                m.box((s*.474,.682,1.655),(.479,.163,.031),paint)
                m.box((s*.474,.682,1.672),(.339,.069,.018),olive)
                hinge(m,(s*.405,.968,1.399),.263)
            grasp(m,(0,.974,1.583),.278,.053,.014)
        roll(m,(.046,1.112,1.465),.144,1.542,I,tarpaulin,19)
        if m.high:
            for s in (-1,1):
                m.rod((s*.79,.439,1.614),(s*.913,.274,1.411),.029,lip,7)
                seam(m,[(s*.809,.918,1.671),(s*.805,.463,1.649)],.008)
        # Bracketed spare links seated on the sloped rear cheek, clear of the hatch.
        for sign in (-1,1):
            with m.at((sign*1.123,.702,1.326),roty(sign*.731)@rotx(-.188)):
                m.box((0,0,-.013),(.416,.526,.055),tint(olive,.71))
                for j in range(3):
                    yy=(j-1)*.171
                    m.box((0,yy,.051),(.38,.148,.077),track)
                    if m.near:
                        m.box((0,yy,.098),(.347,.041,.039),cleat)
                        if m.high:
                            for s in (-1,1):
                                m.box((s*.118,yy+.016,.102),(.069,.084,.051),iron)
                                m.box((s*.135,yy+.068,.056),(.097,.057,.055),track)
                            m.disc((0,yy-.068,.061),X,.023,.407,wire,7)
                if m.near:
                    m.box((0,0,.138),(.052,.616,.042),olive)
                    for s in (-1,1):
                        m.box((0,s*.27,.067),(.057,.064,.182),olive)
                        m.bolt((0,s*.273,.16),Z,.017,bolt)
    else:
        # Round aft plug with a retaining bar.
        with m.at((-.266,.619,1.33),rotx(-.316)):
            m.disc((0,0,.068),Z,.27,.093,olive,m.q(26,13,7))
            m.disc((0,0,.119),Z,.23,.039,paint,m.q(23,11,6))
            if m.near:
                m.box((0,0,.149),(.473,.056,.036),lip,rotz(-.132))
                hinge(m,(-.207,.015,.121),.165,rotx(pi*.5)@roty(pi*.5))
                for s in (-1,1):m.bolt((s*.181,-s*.021,.164),Z,.021,iron)
                if m.high:
                    for j in range(10):
                        t=tau*j/10
                        m.bolt((cos(t)*.247,sin(t)*.247,.116),Z,.013)
        # Canvas, clasped packs and the shallow forged rack.
        roll(m,(.008,.957,1.29),.15,1.446,I,canvas,23)
        rucksack(m,(.379,.561,1.443),(.449,.44,.238),rotz(-.086),bag)
        rucksack(m,(.749,.611,1.325),(.298,.413,.238),roty(.31)@rotz(.093),tarpaulin)
        if m.near:
            m.box((.508,.331,1.435),(.796,.053,.281),olive)
            m.tube([(-.787,.847,1.104),(-.754,.837,1.426),(-.671,.851,1.479),(.639,.848,1.485),(.723,.838,1.402),(.798,.841,1.121)],.018,wire,7)
            for s in (-1,1):
                x=s*.54
                m.rod((x,.854,1.465),(x,.963,1.119),.021,lip,7)
            if m.high:
                m.tube([(x,.341,1.548) for x in [.136,.889]]+[(.861,.695,1.433),(.847,.851,1.205)],.014,lip,6)
                m.tube([(.148,.34,1.531),(.148,.611,1.566),(.172,.773,1.356)],.015,lip,6)
                m.tube([(-.605,.454,1.367),(-.745,.339,1.38),(-.931,.291,1.184),(-1.012,.475,1.038)],.016,wire,6)
        with m.at((-.847,.62,1.141),roty(-.702)@rotx(-.252)):
            m.box((0,0,.008),(.328,.357,.126),olive,e=.024 if m.high else 0)
            if m.near:
                m.box((0,.178,.002),(.349,.036,.169),paint)
                m.box((0,0,.086),(.068,.348,.052),leather)
                m.box((0,.113,.114),(.082,.061,.017),iron)
                grasp(m,(0,.199,.007),.153,.031,.012)

def cheeks(m,h):
    for s in (-1,1):
        with m.at(O,np.diag([s,1,1])):
            x=1.27 if h else 1.164
            if h and m.near:
                # Replaceable rolled armour on each sloping cheek. Its eight-sided
                # contour leaves clearance for the sight below the optical end post.
                shield_normal=unit(v(.671,.21,-.712))
                with m.at((1.006,.683,-.786),local_y(shield_normal,unit(v(.531,0,.485)))):
                    contour=np.array([[-.244,-.159],[-.148,-.284],[.208,-.284],[.267,-.219],[.267,.092],[.115,.257],[-.174,.266],[-.244,.213]])
                    rim=hloop(contour,.015)
                    top=hloop(contour*.938,.054)
                    m.loft([hloop(contour*.984,-.012),rim,hloop(contour,.036),top],[tint(olive,.71),olive,lip],caps=False)
                    m.face(top,tint(plate,.959),True)
                    if m.high:
                        seam(m,rim,.008,olive,True)
                        for xx,zz in ((-.176,.181),(-.173,-.133),(.171,-.196),(.184,.057),(.069,.183)):
                            m.disc((xx,.058,zz),Y,.035,.014,tint(olive,.84),10)
                            m.bolt((xx,.063,zz),Y,.024,lip,.023)
                        # Blended vertical stiffening rib with tapered end stops.
                        q=np.array([[-.037,-.217],[.006,-.217],[.026,-.166],[.026,.102],[-.008,.148],[-.038,.148],[-.055,.097],[-.055,-.161]])
                        m.loft([hloop(q,.049),hloop(q*.69,.074)],[tint(plate,.88)],caps=True)
                    else:
                        for xx,zz in ((-.176,.181),(.171,-.196),(.184,.057)):
                            m.bolt((xx,.054,zz),Y,.027,lip)
            if m.near:
                # Handrails rise away from the side markings.
                y=.961 if h else .876
                off=.043 if h else -.027
                path=[(x-.149,y,-.594+off),(x-.015,y+.027,-.529+off),(x+.017,y+.038,-.453+off),(x+.017,y+.038,.607+off),(x-.006,y+.03,.711+off),(x-.132,y,.766+off)]
                m.tube(path,.017 if h else .014,lip,m.q(7,4,4))
                m.rod((x-.081,y,.061),(x+.016,y+.038,.062),.014,lip,6)
                for z in (-.489,.698):
                    m.box((x-.071,y-.006,z+off),(.137,.063,.065),olive)
                # Pistol port behind the stencilled numerals.
                z=.889 if h else .784
                p=(x+.017,.582,z)
                m.disc(p,X,.137,.137,olive,m.q(18,9,4))
                m.disc((x+.088,.582,z),X,.111,.035,cast,m.q(16,8,4))
                m.box((x+.116,.588,z),(.036,.129,.052),lip,rotx(.316))
            if m.high:
                for z in [-.533,.592]:
                    xx=(1.339 if h else 1.228)
                    m.box((xx,.343,z),(.085,.065,.136),olive)
                    m.hoop((xx+.036,.293,z),Z,.044,.013,iron,12,5)
                # Lifting eyes are rooted on the angled front cheek.
                m.box((.83,.844,-.756),(.185,.076,.144),cast,roty(.529),e=.019)
                m.hoop((.809,.91,-.724),unit(v(.7,0,-.48)),.067,.024,lip,13,6)
                if h:
                    rivets(m,(1.348,.328,-.436),(1.348,.328,.933),X,7,.018)
                    seam(m,[(1.281,.75,.978),(1.203,1.091,.905)],.012)
    # Fixed co-axial shroud and gunner's sight on either side of the mantlet.
    for s in (-1,1):
        x=s*(.648 if h else .593)
        y=.671 if s<0 else .527
        z=-.995 if h else -.964
        m.rod((x,y,z+.149),(x,y,z-.15),.104,cast,m.q(17,8,5),.083)
        if m.near:
            m.disc((x,y,z-.157),Z,.062,.025,lead,m.q(14,7,4))
            if s<0:
                m.disc((x,y,z-.173),Z,.042,.012,lens,m.q(13,7,4))
                m.box((x,y+.091,z-.09),(.224,.038,.199),paint,rotx(-.06))
            else:
                m.rod((x,y,z-.154),(x,y,z-.328),.033,wire,m.q(11,6,4),.027)
                m.disc((x,y,z-.325),Z,.037,.051,iron,9)
                m.disc((x,y,z-.354),Z,.021,.009,pitch,8)

def mantlet(m,h):
    width=.586 if h else .493
    height=.391 if h else .344
    # Pivot axis is X, gun projects along local -Z.
    if h:
        m.disc(O,X,height,width*1.903,olive,m.q(24,12,8))
        with m.at((0,0,-.18),rotx(-pi*.5)):
            m.slab(O,(width*2,.358,.749),.109,cast,steps=m.q(3,1,1),b=.057 if m.high else 0)
            m.slab((0,.183,0),(width*1.81,.067,.647),.122,paint,steps=m.q(3,1,1),b=.018 if m.high else 0)
            if m.near:
                for sx in (-1,1):
                    for sz in (-1,1):
                        m.bolt((sx*.422,.212,sz*.217),Y,.029,bolt)
                        if m.high:m.bolt((sx*.34,.211,sz*.267),Y,.022,iron)
        m.lathe(O,-Z,[(.332,.267),(.427,.267),(.492,.19),(.532,.18),(.537,.16)],[olive,cast,paint,lip],m.q(24,13,8))
    else:
        m.lathe(O,X,[(-width,.246),(-width+.033,.298),(-.328,height),(.33,height),(width-.035,.298),(width,.246)],[lip,cast,paint,cast,lip],m.q(28,15,8))
        m.orb((0,.004,-.185),(.456,.316,.231),cast,m.q(24,12,7),m.q(12,7,4))
        m.lathe(O,-Z,[(.331,.244),(.395,.248),(.429,.226),(.452,.191),(.504,.175),(.518,.152)],[olive,lip,paint,cast,lip],m.q(26,13,7))
        if m.near:
            for sign in (-1,1):
                m.disc((sign*.425,0,0),X,.335,.041,olive,m.q(24,12,6))
                for t in (-.76,-.25,.25,.76):
                    m.bolt((sign*.422,sin(t)*.303,-cos(t)*.303),unit(v(0,sin(t),-cos(t))),.023,bolt)
    if m.high:
        for j in range(10):
            t=j*tau/10
            m.bolt((cos(t)*.221,sin(t)*.221,-(.427 if h else .417)),-Z,.017,iron)
        m.disc((0,0,-.529 if h else -.51),Z,.161 if h else .155,.032,wire,24)

def tube_gun(m,h):
    n=m.q(25,12,8)
    # The recoil sleeve overlaps the mantlet even at maximum recoil.
    r=.126 if h else .111
    run=4.07 if h else 3.5
    m.lathe(O,-Z,[(.015,r+.019),(.591,r+.019),(.641,r+.008),(.689,r+.008),(.752,r),(1.284,r*.909),(run-.573,r*.749),(3.548 if h else run-.139,r*.73)],[olive,lip,paint,cast,paint,plate,tint(paint,.89)],n,False)
    if m.near:
        for d,rad in [(.722,r+.009),(1.246,r*.967)]:
            m.lathe(O,-Z,[(d-.036,rad-.007),(d-.025,rad),(d+.027,rad),(d+.034,rad-.009)],[lip,tint(paint,.88),wear(paint,.82)],n,False)
        if m.high:
            for i in range(8):
                a=tau*i/8
                m.bolt((cos(a)*.146,sin(a)*.146,-.442),unit(v(cos(a),sin(a),0)),.015,iron)
    if h:
        # Thick twin-baffle brake with real openings through the sides and a shadowed bore.
        m.lathe(O,-Z,[(3.463,.098),(3.522,.125),(3.597,.137),(3.645,.163),(3.702,.163),(3.702,.063),(3.523,.063)],[lip,cast,olive,iron,wire,pitch],n,False)
        # End of the taper terminates inside the rear baffle.
        for d in (3.849,4.036):
            m.lathe(O,-Z,[(d-.033,.069),(d-.033,.143),(d-.021,.165),(d+.019,.165),(d+.034,.151),(d+.034,.069),(d-.033,.069)],[lead,iron,cast,iron,wire,soot],n,False)
        for sign in (-1,1):
            m.box((0,.123*sign,-3.867),(.202,.068,.375),tint(olive,.84),e=.018 if m.high else 0)
            if m.high:
                m.box((0,.158*sign,-3.812),(.091,.012,.289),olive)
        m.disc((0,0,-3.714),Z,.073,.076,pitch,n)
        # Bore within the two openings, with soot in the flutes.
        if m.near:
            for sign in (-1,1):
                m.box((0,sign*.082,-3.865),(.127,.019,.366),soot)
    else:
        m.lathe(O,-Z,[(3.301,.083),(3.333,.094),(3.379,.094),(3.387,.09),(3.442,.09),(3.473,.096),(3.491,.096),(3.5,.088),(3.5,.053),(3.473,.051),(3.174,.051)],[lip,olive,cast,lead,iron,wire,iron,chrome,lead,pitch],n,False)
        m.disc((0,0,-3.183),Z,.052,.009,pitch,n)
        if m.high:
            m.lathe(O,-Z,[(3.218,.083),(3.261,.083)],tint(white,.83),n,False)
    # Longitudinal maintenance stencil.
    if m.high:
        for s in (-1,1):
            m.box((s*r*.91,.008,-1.004),(.018,.025,.156),tint(white,.71),roty(-s*.018))

