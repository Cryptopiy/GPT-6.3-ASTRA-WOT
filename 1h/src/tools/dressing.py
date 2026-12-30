"""Distinct instanced village hardware, panes, splinters and a breakaway annex."""
from craft import *
from valley import box, metal, OAK, BEAM, TRIM, ELM, ASH, IRON, SLATE, RUST, STONE, OLIVE
random.seed(188)
def save_box(name,col,mat):
    m=Mesh()
    box(m,(0,0,0),(1,1,1),col,mat=mat)
    m.save(name)

def sash():
    m=Mesh()
    box(m,(0,0,0),(1.,1.,.68),'496476',mat=.89)
    box(m,(0,0,.59),(.038,1.04,.76),'ab9d7d')
    for j in [-1.,1.]:
        box(m,(0,j*.17,.72),(1.02,.033,.71),'8d886d')
    m.save('pane')

def shed():
    m=Mesh()
    # The high side meets the masonry wall. Retain daylight between split boards.
    for x in [-1.52,1.5]:
        for z in [-1.91,0,1.91]:
            box(m,(x,1.225,z),(.151,2.99-.38*x,.149),BEAM)
            box(m,(x,.08,z),(.298,.317,.282),STONE,mat=.24)
    for z in [-1.979,1.979]:
        for j in range(17):
            x=-1.467+.183*j
            y=2.636-.197*x
            if z>0 and (j==2 or j==13): continue
            box(m,(x,y*.5,z),(.172,y,.068),tint(ELM,random.uniform(.66,.989)))
        for h in [.423,1.99]:
            box(m,(0,h,z*1.03),(3.24,.124,.064),BEAM)
        m.plank((-1.41,.455,z*1.033),(1.41,1.95,z*1.033),.103,.073,OAK,.33)
    for i in range(21):
        z=-1.848+i*.1848
        if 7<=i<=13:
            box(m,(1.548,1.078,z),(.077,2.14,.178),tint(ASH,random.uniform(.88,1.2)))
        else:
            box(m,(1.552,1.134,z),(.074,2.335,.17),tint(OLIVE,random.uniform(.61,1.)))
    for h in [.341,1.967]:
        box(m,(1.607,h,0),(.051,.108,3.93),OAK)
    for j in range(13):
        z=-2.045+j*.341
        box(m,(0,2.683,z),(3.78,.098,.348),tint(SLATE,random.uniform(.7,1.14)),rz(-.19),.623)
        box(m,(0,2.74,z+.141),(3.8,.038,.032),IRON,rz(-.19),.629)
    box(m,(1.817,2.218,0),(.111,.211,4.398),OAK)
    m.save('shed')

def splinter(name,color,material,r):
    m=Mesh()
    m.loft([contour(-.44,.41,-.465,.49,.085,.114),contour(.21,.4,-.376,.371,.121,.072),
            contour(.467,.229,-.193,.247,.092,.163,cx=r*.31)],color,mat=material)
    m.save(name)

def stump():
    m=Mesh()
    m.tube((0,-.39,0),(0,.426,0),.422,BEAM,11,.314,mat=.31)
    m.tube((0,.424,0),(0,.447,0),.302,'c79f66',11,mat=.341)
    for j in range(7):
        ang=j*2*pi/7
        p=V(cos(ang)*.231,.39,sin(ang)*.231)
        m.tube(p,p+Y*random.uniform(.13,.42)+V(.041,0,.036),.066,'bf995e',5,.008,mat=.331)
    m.save('stump')

if __name__=='__main__':
    sash()
    save_box('plank','886143',.334)
    save_box('tile','6c625c',.621)
    splinter('chunk','918174',.24,.24)
    splinter('chip','a3815a',.31,.19)
    splinter('glass','87a8b2',.87,.33)
    stump()
    shed()
