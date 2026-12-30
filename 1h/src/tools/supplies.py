"""Breakable local scenery for the four new sectors. Geometry in metres, authentic to the fictional valley."""
from craft import *
wood='835c40'; pale='ab865d'; deep='553e31'; iron='424440'; band='656760'; faded='77694d'
W=.33;M=.67;F=.27
def b(p,s,c,r=I,mat=W):m.box(p,s,c,r,mat)
def rod(a,e,w,c,mat=W):m.plank(a,e,w,w,c,mat)
def board(x,y,z,w,h,d,r=I):b((x,y,z),(w,h,d),wood,r)
def axle(z,s):
    m.tube((-1.083,.433,z),(1.083,.433,z),.066,iron,7,mat=M)
    mid=V(s*.986,.441,z)
    m.hoop(mid,X,.413,.041,iron,16,4,M)
    m.hoop(mid,X,.373,.044,wood,16,4,W)
    for j in range(5):
        v=V(0,cos(pi*j/5),sin(pi*j/5))*.368
        rod(mid-v,mid+v,.041,pale)
    m.tube(mid-X*.12,mid+X*.115,.094,iron,8,mat=M)
def basket(p,fruit=False,angle=0):
    r=ry(angle)
    def plank(q,d,c):b(p+r@arr(q),d,c,r)
    plank((0,.024,0),(.88,.048,.63),wood)
    for s in [-1,1]:
        for k in [-1,1]:plank((s*.398,.256,k*.263),(.063,.515,.063),deep)
        for j in range(4):
            plank((0,.068+j*.122,.315*s),(.889,.102,.036),pale if j!=2 else wood)
            plank((.428*s,.068+j*.122,0),(.042,.102,.59),wood if j%2 else pale)
    if fruit:
        plank((0,.397,0),(.811,.166,.552),'705333')
        for i in range(5):
            for j in range(3):
                c=['aa4731','b99c44','a64a30','928541','813e28'][(i*2+j*3)%5]
                point=p+r@V((i-2)*.151,.506+.018*sin(i+j),.155*(j-1))
                m.sphere(point,(.09,.088,.09),c,6,3)
m=Mesh()
basket(V(-.48,0,-.31),True,.11)
basket(V(.46,0,-.29),False,-.05)
basket(V(.07,0,.402),True,-.124)
basket(V(.33,.507,-.282),True,.06)
m.save("fruit")
m=Mesh()
for s in [-1,1]:
    axle(-.721,s);axle(.721,s)
    board(.627*s,.574,0,.167,.148,2.717)
    for z in [-1.21,-.54,.49,1.218]:b((s*.784,.972,z),(.082,.861,.094),deep)
    for n in range(4):
        b((s*.797,.78+n*.174,0),(.069,.139,2.743),wood if n%2 else pale)
        b((0,.78+n*.174,s*1.335),(1.58,.14,.067),wood if n!=1 else deep)
    b((s*.427,.68,-1.647),(.104,.096,1.24),deep,rx(.124))
board(0,.663,0,1.6,.099,2.612)
basket(V(.151,.798,.627),True,-.126)
m.save("cart")
m=Mesh()
for s in (-1,1):
    for x in [-.85,.85]:b((x,.457,s*.41),(.136,.965,.127),deep)
    b((0,.822,.471*s),(2.22,.132,.125),iron,mat=M)
for j in range(3):
    for k in range(4-j):
        y=.208+j*.308
        z=(k-1.5+j*.5)*.334
        x=.12*sin(k*1.93+j)
        m.tube((-1.36+x,y,z),(1.37+x,y,z),.176,deep,10,tip=.17,smooth=False,mat=W)
        for s in [-1,1]:m.tube((1.369*s+x,y,z),(1.382*s+x,y,z),.151,pale,10,mat=W)
m.save('timber')
m=Mesh()
for x in [-1.52,1.52]:
    b((x,.717,0),(.173,1.485,.19),deep)
    for s in (-1.,1.):rod((x,.536,0),(x,.053,.398*s),.077,wood)
b((0,1.163,0),(4.898,.287,.12),'c9bda0')
for i in range(-4,5):
    for s in [-1,1]:
        b((i*.535,1.16,.067*s),(.257,.29,.025),'9c3928',rz(-.41))
for s in (-1,1):b((s*2.372,1.157,0),(.144,.31,.128),iron,mat=M)
m.save('gate')
m=Mesh()
b((0,.451,0),(2.476,.179,1.278),iron,mat=M)
for x in (-.752,.752):
    m.tube((x,.223,-.79),(x,.223,.79),.093,iron,8)
    for s in (-1,1):
        m.tube((x,.231,s*.533),(x,.231,s*.732),.232,iron,12)
        m.tube((x,.231,s*.713),(x,.231,s*.781),.084,band,8)
m.loft([contour(.48,.89,-.39,.39,.068,.048),contour(1.52,1.262,-.764,.764,.051,.051)],'834f37',mat=.55)
b((0,1.513,0),(2.516,.053,1.458),iron,mat=M)
for i in range(18):
    x=(i%6-2.5)*.351
    z=(i//6-1)*.367
    m.sphere((x,1.53+.08*cos(i*1.72),z),(.325,.194,.276),tint('918778',.926+.21*sin(i)),5,3)
for s in (-1,1):
    b((0,1.473,.736*s),(2.57,.143,.086),iron,mat=M)
    for j in [-1,0,1]:
        rod((j*.91,.49,.403*s),(j*1.126,1.518,.776*s),.074,band,M)
    b((s*1.245,1.478,0),(.057,.121,1.492),iron,mat=M)
m.save('skip')
m=Mesh()
for j in range(3):
    for i in range(4-j%2):
        q=V((i-1.5+j%2*.5)*.856,.166+j*.277,.024*cos(3.*i+j))
        m.bevel(q,(.865,.32,.546),tint('8b7857',.92+.099*sin(i+2*j)),.093,ry(.063*sin(i+j)),F)
        b(q+Y*.029,(.871,.029,.552),'715f48',ry(.063*sin(i+j)),F)
m.save('bags')
