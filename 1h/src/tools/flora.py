"""Geometry and coverage maps for wind-displaced leaves and grasses."""
from craft import *
from PIL import Image, ImageDraw
r=random.Random(9158)
rf=r.uniform
def polysize(m,centre,right,up,n,c,shade=.6,tag=.5):
    centre=arr(centre)
    points=[centre-right-up,centre+right-up,centre+right+up,centre-right+up]
    m.face(points,c,n,tag,[n]*4,[(0,1),(1,1),(1,0),(0,0)],cs=[tint(c,shade),tint(c,shade),c,c])

def cluster():
    d=512
    im=Image.new("RGBA",(d,d),(131,128,88,0))
    brush=ImageDraw.Draw(im)
    def leaf(x,y,theta,size,t):
        a=V(cos(theta),sin(theta))*size
        b=V(-sin(theta),cos(theta))*size*rf(.22,.36)
        centre=V(x,y)
        pts=[centre,centre+a*.38+b,centre+a*.65+b*.681,centre+a,centre+a*.692-b*.632,centre+a*.41-b]
        k=int(rf(85,206)*t)
        brush.polygon([tuple(p) for p in pts],(k,min(255,int(k*1.01)),int(k*.94),255))
        if r.random()<.22:brush.line([tuple(centre),tuple(centre+a*.89)],(int(k*1.2),int(k*1.23),k,255),1)
    def branch(x,y,theta,size,depth):
        a=V(cos(theta),sin(theta))*size
        q=V(x,y)+a
        brush.line([(x,y),tuple(q)],(104,81,61,255),max(1,int(size*.056)))
        if depth:
            for s in [-1,0,1]:
                branch(*q,theta+s*rf(.52,.81)+rf(-.2,.2),size*rf(.58,.8),depth-1)
        if depth<=2:
            for i in range(11):
                leaf(*(V(x,y)+a*rf(.06,1.02)),theta+rf(-1.92,1.92),rf(12,29),.9+.051*(2-depth))
    for j in range(9):
        angle=(j/9)*pi*2+rf(-.21,.21)
        branch(d*.5+rf(-11,11),d*.5+rf(-11,11),angle,rf(56,78),3)
    im.save(OUT.parent/'leaves.png')

def weeds():
    im=Image.new('RGBA',(512,256),(138,145,90,0))
    b=ImageDraw.Draw(im)
    for i in range(217):
        x=rf(42,476);lean=rf(-39,43)
        h=rf(49,201)*(1-abs(x-256)*.00155)
        thick=rf(1.3,4.4)
        stem=rf(-.17,.129)
        pts=[(x+stem*j*h+j*j*lean,255-h*j) for j in [0,.27,.57,.82,1]]
        k=int(rf(107,230))
        poly=[(px-thick*(1-j/4),py) for j,(px,py) in enumerate(pts)]
        poly+=[(px+thick*.27,py) for px,py in reversed(pts)]
        b.polygon(poly,(k,k,int(k*.9),255))
        if h>142 and r.random()<.35:
            px,py=pts[-1]
            b.line([(px,py),(px+lean*.12,py-22)],(219,194,142,255),2)
            for j in range(7):
                ox=px+lean*.12*j/7
                oy=py-22*j/7
                b.line([(ox,oy),(ox+(-1)**j*4,oy-6)],(231,206,148,255),2)
    im.save(OUT.parent/'meadow.png')

def tree(k):
    wood=Mesh();leaves=Mesh()
    bark=['504839','65543e','676553','59503d'][k]
    color=['74804b','989454','69794a','848848'][k]
    height=[11.3,8.4,14.2,6.7][k]
    spread=[4.0,3.8,2.39,3.11][k]
    skirt=height*.28
    point=V(0,-.61,0)
    radius=height*.036
    for i in range(6):
        a=i*pi/3
        wood.tube(point+Y*1.522,point+V(cos(a)*radius*2,.457,sin(a)*radius*2),radius*.517,bark,5,.069,mat=.33)
    centre=V(0,height*.71,0)
    ends=[]
    for j in range(7):
        t=j/7
        q=point+V(rf(-.22,.198),height/7,rf(-.15,.145))
        wood.tube(point,q,radius*(1.-t),tint(bark,rf(.83,1.09)),8,max(.047,radius*(.87-t)),mat=.33,caps=False)
        if j>=1:
            for side in range(4):
                a=j*2.288+side*pi/2+rf(-.32,.41)
                direction=V(cos(a),0,sin(a))
                length=spread*rf(.61,1.03)*(1.-max(0,j-4)*.185)
                point_b=point.lerp(q,.56) if hasattr(point,'lerp') else point*.45+q*.55
                arm=point_b+direction*length*.476+Y*height*rf(.04,.135)
                branch_color=tint(bark,.85)
                wood.tube(point_b,arm,.142*(1-.76*t),branch_color,5,.061,mat=.33,caps=False,smooth=False)
                for s in [-1,1]:
                    tip=arm+ry(s*rf(.31,.84))@direction*(length*.58)+Y*height*rf(.036,.159)
                    wood.tube(arm,tip,.057,branch_color,4,.012,mat=.33,caps=False,smooth=False)
                    ends.append(tip)
        point=q
    for endpoint in ends:
        for j in range(3):
            v=endpoint+V(rf(-.619,.685),rf(-.63,.822),rf(-.61,.61))
            n=unit((v-centre)*V(.25,.17,.25)+Y*.62)
            R=ry(rf(-pi,pi))@rx(rf(-1.56,1.28))@rz(rf(-pi,pi))
            size=rf(.984,1.87)*(spread/3.4)**.55
            b=tint(color,rf(.786,1.26)*(.81+max(0,v[1]/height)*.21))
            polysize(leaves,v,R@X*size,R@Y*size,n,b,.812,.66)
    wood.save('trunk'+str(k));leaves.save('crown'+str(k))

def bush():
    m=Mesh()
    for j in range(39):
        off=V(rf(-1.41,1.41),rf(.34,1.05),rf(-.71,.71))
        R=ry(rf(-pi,pi))@rx(rf(-1.31,.968))
        polysize(m,off,R@X*.842,R@Y*.821,unit(off+Y*.14),tint('6d7643',rf(.73,1.235)),.51,.56)
    m.save("bush")

def tuft():
    m=Mesh()
    for t in [0.,1.147,2.237]:
        R=ry(t)@rx(rf(-.35,.21))
        polysize(m,V(0,.337,0),R@X*.77,R@Y*.387,Y,'a7a164',.365,.21)
    m.save("tuft")

def distant():
    m=Mesh()
    for j in range(4):
        v=V(rf(-1.92,1.92),rf(5.76,8.264),rf(-1.737,1.737))
        for t in [0.,1.2,2.18]:
            R=ry(t)@rx(rf(-.482,.4))
            polysize(m,v,R@X*4.431,R@Y*6.38,Y,tint('626d3b',rf(.812,1.051)),.42,.55)
    m.save('distant')

if __name__=='__main__':
    cluster();weeds()
    for k in range(4):tree(k)
    bush();tuft();distant()
