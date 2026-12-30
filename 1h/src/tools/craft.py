"""Small offline hard-surface modeller. All coordinates are right-handed Y-up metres.
Each material stores a base tint and a surface family used by the game shader.
Shapes are baked in indexed meshes. No model files from other games are required.
"""
import math, random, struct, zlib
from functools import lru_cache
from pathlib import Path
import numpy as np
from math import sin, cos, pi, atan2, sqrt
V=lambda *a:np.array(a,dtype=float)
I=np.eye(3)
X,Y,Z=I
O=V(0,0,0)
OUT=Path(__file__).resolve().parent.parent/'art'/'geo'
OUT.mkdir(parents=True,exist_ok=True)

@lru_cache(None)
def col(s):
    s=s.lstrip('#')
    return tuple(int(s[i:i+2],16)/255 for i in (0,2,4))
def tint(c,k):
    if isinstance(c,str):c=col(c)
    return tuple(min(1.,v*k) for v in c[:3])
def unit(v):
    return v/(np.linalg.norm(v)+1e-14)
def rx(t):
    c,s=cos(t),sin(t)
    return V((1,0,0),(0,c,-s),(0,s,c))
def ry(t):
    c,s=cos(t),sin(t)
    return V((c,0,s),(0,1,0),(-s,0,c))
def rz(t):
    c,s=cos(t),sin(t)
    return V((c,-s,0),(s,c,0),(0,0,1))
def ring_axes(axis):
    v=unit(axis)
    u=unit(np.cross(v,Y if abs(v[1])<0.8 else Z))
    return u,np.cross(v,u)
def arr(p):
    return np.array(p,dtype=float)

class Mesh:
    def __init__(self):
        self.pos=[];self.norm=[];self.uv=[];self.colors=[];self.i=[]
        self.cache={}
        self.center=O
        self.scale=1
    def vert(self,p,n,c,mat,uv):
        rgb=col(c) if isinstance(c,str) else c
        t=tuple(p)+tuple(n)+tuple(uv)+tuple(rgb)+(mat,)
        if t in self.cache:return self.cache[t]
        j=len(self.pos);self.cache[t]=j
        self.pos.append(p);self.norm.append(n);self.uv.append(uv);self.colors.append((*rgb,mat))
        return j
    def face(self,points,c,expect=None,mat=.52,normals=None,uv=None,cs=None):
        if len(points)<3:return
        points=np.asarray(points)
        n=unit(np.cross(points[1]-points[0],points[2]-points[0]))
        if abs(n[0])+abs(n[1])+abs(n[2])<0.1:return
        flip=expect is not None and np.dot(n,expect)<0
        if flip:n=-n
        if uv is None:
            k=np.argmax(np.abs(n));u,v=((2,1),(0,2),(0,1))[k]
            uv=[(p[u],p[v]) for p in points]
        ix=[self.vert(p,n if normals is None else normals[j],c if cs is None else cs[j],mat,uv[j]) for j,p in enumerate(points)]
        for k in range(1,len(ix)-1):
            self.i.extend((ix[0],ix[k],ix[k+1]) if flip else (ix[0],ix[k+1],ix[k]))
    def box(self,p,size,c,R=I,mat=.52):
        p=arr(p);axes=R*(arr(size)*.5)
        for j in range(3):
            a=axes[:,j];b=axes[:,(j+1)%3];d=axes[:,(j+2)%3]
            for k in (-1,1):
                q=p+k*a
                self.face((q-b-d,q+b-d,q+b+d,q-b+d),c,a*k,mat)
    def bevel(self,p,size,c,b=.02,R=I,mat=.52):
        p=arr(p)
        h=arr(size)*.5;b=min(b,min(h)*.89)
        if b<.001:self.box(p,size,c,R,mat);return
        inner=h-b
        for j in range(3):
            a,b1,d=R[:,j],R[:,(j+1)%3],R[:,(j+2)%3]
            u,v,w=h[j],h[(j+1)%3],h[(j+2)%3]
            for k in (-1,1):
                q=p+a*u*k
                self.face([q+b1*r*(v-b)+d*s*(w-b) for r,s in [(-1,-1),(1,-1),(1,1),(-1,1)]],c,a*k,mat)
                for r in (-1,1):
                    m=q+b1*r*(v-b);l=m-b*k*a+b*r*b1
                    self.face([m+d*(w-b),m-d*(w-b),l-d*(w-b),l+d*(w-b)],tint(c,1.06),a*k+b1*r,mat)
        for x in [-1,1]:
            for y in [-1,1]:
                for z in [-1,1]:
                    signs=V(x,y,z);o=p+R@(inner*signs)
                    self.face([o+R[:,j]*signs[j]*b for j in range(3)],tint(c,1.08),R@signs,mat)
    def tube(self,a,b,r,c,n=12,tip=None,mat=.52,caps=True,smooth=True,offset=0.0):
        a,b=arr(a),arr(b);axis=unit(b-a)
        if tip is None:tip=r
        u,v=ring_axes(axis)
        rim=[u*cos(i*2*pi/n+offset)+v*sin(i*2*pi/n+offset) for i in range(n)]
        lower=[a+r*p for p in rim];upper=[b+tip*p for p in rim]
        slope=(r-tip)/max(.000001,np.linalg.norm(b-a))
        ns=[unit(p+axis*slope) for p in rim]
        for i in range(n):
            j=(i+1)%n
            normals=[ns[i],ns[j],ns[j],ns[i]] if smooth else None
            self.face([lower[i],lower[j],upper[j],upper[i]],c,rim[i]+rim[j],mat,normals)
        if caps:
            self.face(lower,c,-axis,mat)
            self.face(upper,c,axis,mat)
    def line(self,points,r,c,n=6,mat=.52):
        for a,b in zip(points,points[1:]):self.tube(a,b,r,c,n,mat=mat,caps=False)
    def hoop(self,p,axis,r,t,c,n=20,sub=5,mat=.52):
        u,v=ring_axes(axis)
        rings=[]
        for j in range(n):
            t1=j*2*pi/n
            out=u*cos(t1)+v*sin(t1)
            vtx=[]
            for i in range(sub):
                k=i*2*pi/sub
                radial=out*cos(k)+axis*sin(k)
                vtx.append((p+out*r+t*radial,radial))
            rings.append(vtx)
        for j in range(n):
            a=rings[j];b=rings[(j+1)%n]
            for i in range(sub):
                k=(i+1)%sub
                pts,ns=zip(a[i],b[i],b[k],a[k])
                self.face(pts,c,ns[0],mat,ns)
    def loft(self,levels,c,mat=.52,edge=True):
        # Each tier is a list of perimeter vertices in matching winding order.
        r=[np.asarray(m) for m in levels]
        self.face(r[0],tint(c,.68),-Y,mat)
        self.face(r[-1],c,Y,mat)
        for row,(a,b) in enumerate(zip(r,r[1:])):
            centre=(np.mean(a,axis=0)+np.mean(b,axis=0))*.5
            for i in range(len(a)):
                j=(i+1)%len(a)
                points=[a[i],a[j],b[j],b[i]]
                outside=np.mean(points,axis=0)-centre
                self.face(points,tint(c,1.11) if edge and row==len(r)-2 else c,outside,mat)
    def sphere(self,p,size,c,n=12,stacks=6,R=I,mat=.52):
        p=arr(p);size=arr(size)
        def point(i,j):
            ang=pi*2*i/n;lat=-pi*.5+pi*j/stacks
            d=V(cos(ang)*cos(lat),sin(lat),sin(ang)*cos(lat))
            return p+R@(d*size),R@unit(d/size)
        for i in range(n):
            for j in range(stacks):
                q=[point(i,j),point(i+1,j),point(i+1,j+1),point(i,j+1)]
                if j==0:q.pop(1)
                if j==stacks-1:q.pop(3)
                ps,ns=zip(*q)
                self.face(ps,c,ns[0],mat,ns)
    def plank(self,a,b,w,h,c,mat=.52):
        a,b=arr(a),arr(b)
        u,v=ring_axes(b-a)
        self.box((a+b)*.5,(w,h,np.linalg.norm(b-a)),c,np.column_stack((u,v,unit(b-a))),mat)
    def save(self,name):
        def floats(a):return np.asarray(a,dtype='<f4').tobytes()
        raw=floats(self.pos)+floats(self.norm)+floats(self.uv)+floats(self.colors)+np.asarray(self.i,dtype='<i4').tobytes()
        encoded=zlib.compress(raw,6)
        dest=OUT/(name+'.bin')
        dest.write_bytes(struct.pack('<III',len(self.pos),len(self.i),len(raw))+encoded)
        print('%-18s %7d tris %5d kiB'%(name,len(self.i)//3,len(encoded)//1024))
def contour(y,w,front,back,cut_x,cut_z,cx=0):
    return [V(x+cx,y,z) for x,z in ((-w+cut_x,front),(w-cut_x,front),(w,front+cut_z),(w,back-cut_z),(w-cut_x,back),(-w+cut_x,back),(-w,back-cut_z),(-w,front+cut_z))]
