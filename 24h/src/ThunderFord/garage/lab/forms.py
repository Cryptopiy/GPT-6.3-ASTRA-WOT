"""Local, metre-based mesh authoring tools used to build the two vehicles."""
from math import sin,cos,atan2,asin,pi,sqrt,floor,ceil,tau
import numpy as np
import struct, zlib, pathlib, os
from collections import defaultdict
from contextlib import contextmanager
ROOT=pathlib.Path(__file__).resolve().parent.parent
O=np.zeros(3)
X,Y,Z=np.identity(3)
I=np.identity(3)
def v(*x):return np.asarray(x,dtype=float)
def unit(d):
    a=np.array(d,dtype=float)
    return a/max(1e-10,sqrt(a.dot(a)))
def rotx(a):return np.array([[1,0,0],[0,cos(a),-sin(a)],[0,sin(a),cos(a)]])
def roty(a):return np.array([[cos(a),0,sin(a)],[0,1,0],[-sin(a),0,cos(a)]])
def rotz(a):return np.array([[cos(a),-sin(a),0],[sin(a),cos(a),0],[0,0,1]])
def rot_axis(a,t):
    x,y,z=unit(a)
    return cos(t)*I+(1.-cos(t))*np.outer((x,y,z),(x,y,z))+sin(t)*np.array([[0,-z,y],[z,0,-x],[-y,x,0]])
def mix(a,b,t):return (1-t)*np.array(a)+t*np.array(b)
def basis(a,forward=Z):
    z=unit(a)
    ref=forward if abs(np.dot(z,forward))<.98 else Y
    x=unit(cross(ref,z))
    y=cross(z,x)
    return np.stack((x,y,z),axis=1)
def cross(a,b):
    return np.array((a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]))
def local_y(a,tang=X):
    y=unit(a)
    z=unit(cross(tang,y)) if abs(y.dot(tang))<.97 else unit(cross(Z,y))
    return np.stack((cross(y,z),y,z),axis=1)
def local_z(a,tang=X):
    z=unit(a)
    y=unit(cross(z,tang)) if abs(z.dot(tang))<.97 else unit(cross(z,Y))
    return np.stack((cross(y,z),y,z),axis=1)
def palette(k,h,w):
    if isinstance(h,str):rgb=tuple(bytes.fromhex(h))
    elif isinstance(h,(int,float)):rgb=(h,)*3
    else:rgb=h
    return k,tuple(rgb),float(w)

# 0–1 paint, 2 steel, 3 vulcanised rubber, 4 cloth, 5 prism glass,
# 6 oxidised iron, 7 timber, 8 secondary paint, 9 lamp, 10 tail,
# 11 mud / burnt earth, 12 rolled track, 13 soot.
paint=palette(0,243,.19)
cast=palette(0,235,.30)
turret=palette(1,243,.24)
plate=palette(0,250,.25)
lip=palette(0,218,.74)
bolt=palette(0,236,.68)
olive=palette(0,(197,191,177),.33)
chrome=palette(2,'97968a',.23)
iron=palette(2,'6a6862',.40)
wire=palette(2,'535451',.68)
lead=palette(2,'373937',.34)
rubber=palette(3,'333432',.24)
rubberlip=palette(3,'464541',.28)
canvas=palette(4,'776948',.16)
tarpaulin=palette(4,'626045',.32)
bag=palette(4,'70654d',.24)
leather=palette(4,'513e2d',.45)
khaki=palette(4,'928462',.23)
lens=palette(5,'25505a',.0)
mask=palette(5,'414540',.12)
rust=palette(6,'684633',.34)
smoke=palette(6,'463834',.14)
wood=palette(7,'916b47',.16)
bark=palette(7,'5e4530',.33)
cut=palette(7,'be925e',.20)
white=palette(8,'d9cc9c',.42)
yellow=palette(8,'bd883b',.34)
red=palette(8,'8a422d',.20)
lamp=palette(9,'dbcca4',.12)
rear_lamp=palette(10,'a9341c',.14)
mud=palette(11,'57412f',.12)
clay=palette(11,'6c5137',.13)
track=palette(12,'625a4f',.36)
cleat=palette(12,'797567',.69)
pitch=palette(13,'171914',.03)
soot=palette(13,'242721',.05)
def tint(m,f):
    return (m[0],tuple(c*f for c in m[1]),m[2])
def wear(m,f):return (m[0],m[1],f)

def rounded(rect,r=.1,steps=1):
    """CCW footprint in local X,Z. Positive Y is up."""
    x0,z0,x1,z1=rect
    r=min(r,.4999*(x1-x0),.4999*(z1-z0))
    if r<1e-6:return np.array(((x0,z0),(x1,z0),(x1,z1),(x0,z1)))
    pp=[]
    for i,(a,b) in enumerate(((x1-r,z1-r),(x0+r,z1-r),(x0+r,z0+r),(x1-r,z0+r))):
        for j in range(steps+1):
            t=(i+j/steps)*pi/2
            pp.append([a+cos(t)*r,b+sin(t)*r])
    return np.asarray(pp)
def chamfer_loop(width,front,rear,fx,fz,rx=None,rz=None):
    rx=rx if rx!=None else fx
    rz=rz if rz!=None else fz
    return np.array([[-width+fx,front],[width-fx,front],[width,front+fz],[width,rear-rz],[width-rx,rear],[-width+rx,rear],[-width,rear-rz],[-width,front+fz]])
def soften(path,k=.17,n=3):
    """Quadratic corners preserving the middle of long straight panels."""
    pts=[]
    for i,p in enumerate(path):
        a=p+(path[i-1]-p)*k
        b=p+(path[(i+1)%len(path)]-p)*k
        for j in range(n+1):
            t=j/n
            pts.append(a*(1-t)**2+2*t*(1-t)*p+b*t*t)
    return np.array(pts)
def hloop(poly,y):
    return np.column_stack((poly[:,0],np.full(len(poly),y),poly[:,1]))
def circle(n,offset=0):
    a=offset+np.arange(n)*(tau/n)
    return np.stack((np.cos(a),np.sin(a)),axis=1)
def arc(p,R,r,start,end,n):
    return [np.array(p)+R@v(r*cos(t),0,r*sin(t)) for t in np.linspace(start,end,n)]
def curved(path,s=3):
    data=list(map(np.array,path))
    ret=[]
    for j in range(len(data)-1):
        A,B,C,D=data[max(0,j-1)],data[j],data[j+1],data[min(len(data)-1,j+2)]
        for t in np.arange(s)/s:
            ret.append(.5*(2*B+(-A+C)*t+(2*A-5*B+4*C-D)*t*t+(-A+3*B-3*C+D)*t*t*t))
    return ret+[data[-1]]
def normalized(a):
    return a / np.maximum(np.sqrt(np.sum(a*a,axis=-1,keepdims=True)),1e-15)

class Mesh:
    """Triangle soup during modelling, then welded and material-tagged for delivery."""
    def __init__(self,lod=0):
        self.pos,self.norm,self.props=[],[],[]
        self.lod=lod
        self.high=lod==0
        self.near=lod<2
        self.origin=O
        self.M=I
        self.invert=False
    def q(self,a,b,c):return (a,b,c)[self.lod]
    @contextmanager
    def at(self,cp=O,R=I):
        p,rm,flag=self.origin,self.M,self.invert
        self.origin=p+rm@cp
        self.M=rm@R
        self.invert=np.linalg.det(self.M)<0
        yield self
        self.origin,self.M,self.invert=p,rm,flag
    def write(self,pos,norm,m,ao=1.):
        # pos and norm [n,3,3], outward CCW triangles in author space.
        p=np.asarray(pos)@self.M.T+self.origin
        n=np.asarray(norm)@self.M.T
        if self.invert:
            p=p[:,::-1]
            n=n[:,::-1]
        count=len(p)*3
        self.pos.append(p.reshape(-1,3))
        self.norm.append(n.reshape(-1,3))
        self.props.append(np.broadcast_to((*m[1],m[2],m[0],ao),(count,6)))
    def tris(self,p,m,n=None,ao=1.):
        p=np.asarray(p,dtype=float).reshape(-1,3,3)
        if not len(p):return
        if n is None:
            n=normalized(np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0]))
            n=np.broadcast_to(n[:,None,:],p.shape)
        else:n=np.asarray(n).reshape(-1,3,3)
        self.write(p,n,m,ao)
    def face(self,points,m,flip=False,ao=1.):
        p=np.asarray(points)
        if flip:p=p[::-1]
        if len(p)==3:self.tris(p,m,ao=ao)
        elif len(p)==4:self.tris(p[[0,1,2,0,2,3]],m,ao=ao)
        else:
            faces=np.stack([np.repeat(p[:1],len(p)-2,axis=0),p[1:-1],p[2:]],axis=1)
            self.tris(faces,m,ao=ao)
    def strip(self,A,B,m,smooth=False,flip=False,ao=1.,closed=True):
        """Join consecutive rings. Face field A0,A1,B1,B0."""
        A=np.asarray(A)
        B=np.asarray(B)
        C,D=np.roll(A,-1,axis=0),np.roll(B,-1,axis=0)
        if not closed:A,B,C,D=A[:-1],B[:-1],C[:-1],D[:-1]
        ps=np.stack([A,C,D,A,D,B],axis=1)
        n=normalized(np.cross(C-A,B-A)+np.cross(D-C,A-C))
        if smooth:
            if isinstance(smooth,bool):limit=.5
            else:limit=smooth
            n0=np.roll(n,1,axis=0)
            n1=np.roll(n,-1,axis=0)
            ln=np.where((np.sum(n0*n,axis=1)>limit)[:,None],normalized(n+n0),n)
            rn=np.where((np.sum(n1*n,axis=1)>limit)[:,None],normalized(n1+n),n)
            if not closed:ln[0]=n[0];rn[-1]=n[-1]
            ns=np.stack([ln,rn,rn,ln,rn,ln],axis=1)
        else:ns=np.broadcast_to(n[:,None,:],ps.shape)
        if flip:ps,ns=ps[:,::-1],-ns[:,::-1]
        self.tris(ps,m,ns,ao)
    def loft(self,rings,m,smooth=False,caps=True,ao=1.):
        # horizontal positive XZ rings, from lower to upper
        for i in range(len(rings)-1):self.strip(rings[i+1],rings[i],m[i] if type(m)==list else m,smooth,ao=ao)
        if caps:
            self.face(rings[0],m[0] if type(m)==list else m,ao=ao)
            self.face(rings[-1],m[-1] if type(m)==list else m,True,ao=ao)
    def box(self,p,d,m=paint,R=I,e=0,ao=1.,s=1):
        with self.at(p,R):
            x,y,z=np.array(d)*.5
            e=min(e,x*.48,y*.48,z*.48)
            if e<.0005:
                ps=np.array([[-x,-y,-z],[x,-y,-z],[x,-y,z],[-x,-y,z],[-x,y,-z],[x,y,-z],[x,y,z],[-x,y,z]])
                self.tris(ps[[0,1,2,0,2,3,7,6,5,7,5,4,0,4,5,0,5,1,1,5,6,1,6,2,2,6,7,2,7,3,3,7,4,3,4,0]],m,ao=ao)
            else:
                path=rounded((-x,-z,x,z),e,s)
                edge=wear(m,max(.67,m[2]))
                inner=path*np.array([(x-.73*e)/x,(z-.73*e)/z])
                self.loft([hloop(inner,-y),hloop(path,-y+e),hloop(path,y-e),hloop(inner,y)],[edge,m,edge],caps=False,ao=ao)
                self.face(hloop(inner,-y),m,ao=ao)
                self.face(hloop(inner,y),m,True,ao=ao)
    def slab(self,p,d,r,m=paint,R=I,steps=2,b=.0,ao=1.):
        x,y,z=np.array(d)*.5
        b=min(b,.49*y,.4*x,.4*z)
        poly=rounded((-x,-z,x,z),r,steps)
        with self.at(p,R):
            A=hloop(poly,-y)
            B=hloop(poly,y-b)
            self.strip(B,A,m,.7,ao=ao)
            self.face(A,m,ao=ao)
            if b>0:
                C=hloop(poly*np.array([(x-b)/x,(z-b)/z]),y)
                self.strip(C,B,wear(m,max(.65,m[2])),.7,ao=ao)
                B=C
            self.face(B,m,True,ao=ao)
    def lathe(self,p,axis,profile,m=paint,n=12,caps=True,smooth=True,phase=0.,ao=1.,closed=False):
        """Rotation surface from a sequence of axial distance, radius."""
        if n<3:return
        axis=unit(axis)
        mat=basis(axis)
        data=circle(n,phase)@mat[:,:2].T
        rings=[p+axis*d+r*data for d,r in profile]
        for i in range(len(rings)-1+closed):
            a,b=rings[i],rings[(i+1)%len(rings)]
            self.strip(a,b,m[i] if type(m)==list else m,smooth=smooth,ao=ao)
        if caps and not closed:
            self.face(rings[0],m[0] if type(m)==list else m,True,ao)
            self.face(rings[-1],m[-1] if type(m)==list else m,False,ao)
    def rod(self,p,q,r,m=paint,n=10,r2=None,caps=True,smooth=True,ao=1.,phase=0.):
        p=np.array(p)
        axis=np.array(q)-p
        h=sqrt(axis.dot(axis))
        if n<3 or h<1e-6:return
        mat=basis(axis)
        data=circle(n,phase)@mat[:,:2].T
        a,b=p+r*data,q+(r if r2 is None else r2)*data
        self.strip(a,b,m,smooth,ao=ao)
        if caps:
            self.face(a,m,True,ao)
            self.face(b,m,False,ao)
    def disc(self,p,axis,r,h,m=paint,n=10,**kw):
        d=unit(axis)*h*.5
        self.rod(p-d,p+d,r,m,n,**kw)
    def bolt(self,p,axis,r=.018,m=bolt,h=None):
        if r<.012 and not self.high:return
        d=unit(axis)*(h or r*.77)
        self.rod(p-d*.1,p+d,r,m,6,smooth=False)
    def tube(self,path,r,m=paint,n=6,loop=False,smooth=True):
        if n<3:return
        path=np.asarray(path)
        T=normalized(np.roll(path,-1,axis=0)-np.roll(path,1,axis=0))
        if not loop:
            T[0],T[-1]=unit(path[1]-path[0]),unit(path[-1]-path[-2])
        p0=basis(T[0])[:,0]
        frames=[]
        for tangent in T:
            p1=unit(cross(tangent,p0))
            p0=cross(p1,tangent)
            frames.append((p0,p1))
        ring=path[:,None,:]+r*(circle(n)@np.array(frames))
        for i in range(len(path)-1+loop):self.strip(ring[i],ring[(i+1)%len(path)],m,smooth)
        if not loop:
            self.face(ring[0],m,True); self.face(ring[-1],m)
    def hoop(self,p,axis,r,thick,m=paint,n=16,k=5,phase=0):
        pts=np.array(p)+r*(circle(n,phase)@basis(axis)[:,:2].T)
        self.tube(pts,thick,m,k,True)
    def beam(self,a,b,w,h,m=paint,tang=X,e=.0):
        self.box(mix(a,b,.5),(w,h,np.linalg.norm(np.array(a)-b)),m,local_z(np.array(b)-a,tang),e)
    def orb(self,p,d,m=paint,n=12,b=7,R=I):
        # ellipsoid with smoothly interpolated normals
        ang=np.linspace(-pi*.5,pi*.5,b+1)
        radial=circle(n)
        shell=np.empty((b+1,n,3))
        shell[:,:,:2]=np.cos(ang)[:,None,None]*radial[None,:,:]
        shell[:,:,2]=np.sin(ang)[:,None]
        q=shell*d@R.T+p
        hn=normalized(shell/np.array(d))@R.T
        def triangles(t):
            a,c=t[:-1],t[1:]
            u,w=np.roll(a,-1,axis=1),np.roll(c,-1,axis=1)
            return np.stack((a,u,w,a,w,c),axis=-2)
        self.tris(triangles(q),m,triangles(hn))
    def scatter(self,prototype,p=O,R=I):
        if not prototype.pos:return
        a,b,c=np.concatenate(prototype.pos),np.concatenate(prototype.norm),np.concatenate(prototype.props)
        with self.at(p,R):
            if self.invert:
                a,b,c=[x.reshape(-1,3,x.shape[-1])[:,::-1,:].reshape(x.shape) for x in [a,b,c]]
            self.pos.append(a@self.M.T+self.origin)
            self.norm.append(b@self.M.T)
            self.props.append(c)
    def bake(self):
        p,n,c=[np.concatenate(lst) for lst in (self.pos,self.norm,self.props)]
        # Cull degenerates before vertex packing.
        t=p.reshape(-1,3,3)
        valid=(np.sum(np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0])**2,axis=1)>1e-17).repeat(3)
        p,n,c=p[valid],n[valid],c[valid]
        # Compact using quantized keys. Avoid per-pixel planar seam cost.
        uv=np.stack((p[:,0]+.058*p[:,1],p[:,2]+.062*p[:,1]),axis=-1)
        side=np.argmax(abs(n),axis=-1)
        uv[side==0]=p[side==0,2:0:-1]
        uv[side==2]=p[side==2,:2]
        full=np.column_stack((p,n,uv,c))
        keys=(full*np.array([30000]*3+[1500]*3+[30000]*2+[5]*3+[255,1,255])).round().astype('<i4')
        keys=keys.view(np.dtype((np.void,keys.dtype.itemsize*keys.shape[1]))).reshape(-1)
        _,idx,rev=np.unique(keys,return_index=True,return_inverse=True)
        data=full[idx].astype('<f4')
        tri=rev.reshape(-1,3).astype('<i4')
        return data,tri

def package(meshes,path):
    buf=bytearray()
    for key,(a,tri) in meshes.items():
        pos=a[:,0:3].astype('<f4')
        normal=a[:,3:6].astype('<f4')
        uv=a[:,6:8].astype('<f4')
        rgba=np.clip(np.rint(a[:,8:12]*[1,1,1,255]),0,255).astype('uint8')
        uv2=a[:,12:14].astype('<f4')
        uv2[:,1]+=2*(int(key)%10)
        index=tri[:,::-1].astype('<i4')
        buf.extend(struct.pack('<III',int(key),len(pos),len(index)*3))
        # Godot Variant array tags followed by fixed-size numeric data only.
        for tag,channel in ((36,pos),(36,normal),(37,rgba.astype('<f4')/np.float32(255)),(35,uv),(35,uv2),(30,index.reshape(-1))):
            buf.extend(struct.pack('<II',tag,len(channel)))
            buf.extend(channel.tobytes())
    packed=zlib.compress(buf,6)
    path=pathlib.Path(path)
    temp=path.with_suffix('.new')
    temp.write_bytes(struct.pack('<I',len(buf))+packed)
    temp.replace(path)
    print(path.name,len(buf)//1024,'KiB ->',len(packed)//1024,'KiB',flush=True)

