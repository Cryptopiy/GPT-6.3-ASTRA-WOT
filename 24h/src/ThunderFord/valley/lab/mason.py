"""Small indexed construction mesh workshop.
Positions and UV scales are in metres. Tangents are calculated before
non-uniform instancing. Clockwise winding follows Godot's convention.
"""
from palette import *
import math
from math import cos,sin,sqrt,pi,atan2
import zlib
import random
import struct
from io import BytesIO

UP=(0,1,0)
EAST=(1,0,0)
SOUTH=(0,0,1)
ZERO=(0,0,0)
def add(a,b):return a[0]+b[0],a[1]+b[1],a[2]+b[2]
def sub(a,b):return a[0]-b[0],a[1]-b[1],a[2]-b[2]
def mul(a,t):return a[0]*t,a[1]*t,a[2]*t
def dot(a,b):return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]
def cross(a,b):return a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]
def length(a):return sqrt(dot(a,a))
def unit(a):
    n=length(a)
    if n<1e-10:return UP
    return mul(a,1/n)
def arc(t):return cos(t),0,sin(t)
def lerp3(a,b,f):return add(a,mul(sub(b,a),f))
def orient(axis):
    u=unit(cross(axis,EAST if abs(axis[0])<.8 else UP))
    return u,cross(axis,u)
def vector(a):return (a,a,a) if np.isscalar(a) else a
def packed(a,kind,dim=1):
    data=np.asarray(a,'<i4' if kind==30 else '<f')
    assert np.isfinite(data).all()
    return struct.pack('<II',kind,data.size//dim)+data.tobytes()

class Mesh:
    def __init__(self):
        self.v=[]
        self.n=[]
        self.t=[]
        self.c=[]
        self.uv=[]
        self.uv2=[]
        self.ids=[]
    def poly(self,points,mat,normal=None,uv=None,shade=1.,scale=3.2,wind=None,normals=None,colors=None):
        if len(points)<3:return
        delta=sub(points[1],points[0])
        second=sub(points[2],points[0])
        face=cross(delta,second)
        if dot(face,face)<1e-16:return
        if normal is None:normal=unit(face)
        if uv is None:
            if abs(normal[1])>.92:
                u,v=EAST,SOUTH
            else:
                u=unit(cross(UP,normal))
                v=cross(u,normal)
            uv=[(dot(p,u)/scale,dot(p,v)/scale) for p in points]
        # Derive the tangent and handedness from the UV chart.
        du=uv[1][0]-uv[0][0]
        dv=uv[1][1]-uv[0][1]
        su=uv[2][0]-uv[0][0]
        sv=uv[2][1]-uv[0][1]
        det=du*sv-dv*su
        if abs(det)<1e-10:tangent=(*unit(delta),1.)
        else:
            t=unit(mul(sub(mul(delta,sv),mul(second,dv)),1/det))
            b=unit(mul(sub(mul(second,du),mul(delta,su)),1/det))
            axis=1 if dot(cross(normal,t),b)>0 else -1
            tangent=(*t,axis)
        start=len(self.v)
        reverse=dot(face,normal)>0
        for j,p in enumerate(points):
            self.v.append(p)
            self.n.append(normals[j] if normals is not None else normal)
            self.uv.append(uv[j])
            self.t.append(tangent)
            self.uv2.append((mat,wind[j] if wind is not None else 0.))
            self.c.append((*vector(colors[j] if colors is not None else shade),1.))
        for j in range(1,len(points)-1):
            self.ids.extend([start,start+j+1,start+j] if reverse else [start,start+j,start+j+1])
    def panel(self,center,u,v,mat,out=None,shade=1.,tile=None,**opts):
        a=mul(u,.5)
        b=mul(v,.5)
        pts=[sub(sub(center,a),b),sub(add(center,a),b),add(add(center,a),b),add(sub(center,a),b)]
        if tile is None:
            tile=length(u)/3.2,length(v)/3.2
        sx,sy=tile
        self.poly(pts,mat,out if out is not None else unit(cross(u,v)),[(0,sy),(sx,sy),(sx,0),(0,0)],shade,**opts)
    def box(self,center,size,mat,shade=1.,basis=(EAST,UP,SOUTH),omit='',cap=None,scale=3.2):
        u,v,w=[mul(a,b) for a,b in zip(basis,size)]
        for i,(d,a,b,tag) in enumerate([(w,u,v,'f'),(mul(w,-1),mul(u,-1),v,'b'),(u,mul(w,-1),v,'r'),(mul(u,-1),w,v,'l'),(v,u,mul(w,-1),'t'),(mul(v,-1),u,w,'d')]):
            if tag in omit:continue
            self.panel(add(center,mul(d,.5)),a,b,cap if cap is not None and i>=4 else mat,unit(d),shade,(length(a)/scale,length(b)/scale))
    def beam(self,a,b,w,d,mat,shade=1.,cap=None,omit='',scale=3.2):
        v=unit(sub(b,a))
        x=unit(cross(v,SOUTH if abs(v[2])<.92 else UP))
        z=cross(x,v)
        self.box(lerp3(a,b,.5),(w,length(sub(b,a)),d),mat,shade,(x,v,z),omit,cap,scale)
    def cyl(self,a,b,ra,rb,mat,n=8,shade=1.,cap=None,closed=True,smooth=True,scale=3.2,offset=0):
        delta=sub(b,a)
        h=length(delta)
        if h<1e-6:return
        v=unit(delta)
        u,w=orient(v)
        ring=[add(mul(u,cos(i*2*pi/n+offset)),mul(w,sin(i*2*pi/n+offset))) for i in range(n)]
        bot=[add(a,mul(q,ra)) for q in ring]
        top=[add(b,mul(q,rb)) for q in ring]
        for i in range(n):
            j=(i+1)%n
            n1=unit(add(mul(ring[i],h),mul(v,ra-rb)))
            n2=unit(add(mul(ring[j],h),mul(v,ra-rb)))
            surf=unit(add(n1,n2))
            f=pi*(ra+rb)/n/scale
            uv=[(i*f,h/scale),((i+1)*f,h/scale),((i+1)*f,0.),(i*f,0.)]
            self.poly([bot[i],bot[j],top[j],top[i]],mat,surf,uv,shade,normals=[n1,n2,n2,n1] if smooth else None)
        if closed:
            for center,rad,normal,points in [(a,ra,mul(v,-1),bot),(b,rb,v,top)]:
                if rad<.001:continue
                extent=.49 if cap is not None else rad/scale
                uv=[(.5+dot(q,u)*extent,.5+dot(q,w)*extent) for q in ring]
                self.poly(points,mat if cap is None else cap,normal,uv,shade)
    def post(self,x,z,low,high,ra,rb,mat,n=8,**opts):
        self.cyl((x,low,z),(x,high,z),ra,rb,mat,n,**opts)
    def card(self,base,u,v,mat,shade=1.,flex=.03,upper=None):
        n=unit(cross(u,v))
        points=[sub(base,mul(u,.5)),add(base,mul(u,.5)),add(add(base,v),mul(u,.5)),sub(add(base,v),mul(u,.5))]
        f=upper if upper is not None else shade
        self.poly(points,mat,n,[(0,1),(1,1),(1,0),(0,0)],shade,wind=[0,0,flex,flex],colors=[shade,shade,f,f])
    def bake(self):
        payload=BytesIO()
        arrays=[(0,self.v,36,3),(1,self.n,36,3),(2,self.t,32,1),(3,self.c,37,4),(4,self.uv,35,2),(5,self.uv2,35,2),(12,self.ids,30,1)]
        payload.write(struct.pack('<I',len(arrays)))
        for channel,a,code,dim in arrays:
            data=packed(a,code,dim)
            payload.write(struct.pack('<II',channel,len(data)))
            payload.write(data)
        return payload.getvalue()

class Library:
    def __init__(self):
        self.models=[]
        self.names={}
        self.instances=[]
    def mesh(self,name,fn,kind=0):
        if name in self.names:return self.names[name]
        m=Mesh()
        fn(m)
        if not m.v:raise ValueError(name+' is empty')
        i=len(self.models)
        self.models.append((name,m,kind))
        self.names[name]=i
        return i
    def place(self,ids,group,center,basis=(EAST,UP,SOUTH),pigment=1.,tag=0):
        self.instances.append((*ids,group,*basis[0],*basis[1],*basis[2],*center,*vector(pigment),tag))
    def save(self,name):
        buffer=BytesIO()
        buffer.write(struct.pack('<I',len(self.models)))
        for model,m,kind in self.models:
            key=model.encode()
            buffer.write(struct.pack('<I',len(key)))
            buffer.write(key)
            buffer.write(struct.pack('<I',kind))
            buffer.write(m.bake())
        data=packed(self.instances,32)
        buffer.write(struct.pack('<I',len(data)))
        buffer.write(data)
        blob=buffer.getvalue()
        target=OUT/(name+'.bin')
        target.write_bytes(struct.pack('<II',0x46524554,len(blob))+zlib.compress(blob,5))
        print(name,'models',len(self.models),'instances',len(self.instances),'triangles',sum(len(m.ids)//3 for _,m,_ in self.models),'bytes',len(blob),'packed',target.stat().st_size)
        with (HERE/(name+'.inventory')).open('w',encoding='utf8') as out:
            for i,(key,m,kind) in enumerate(self.models):
                out.write(f'{i:3d}  {key:32}  {len(m.v):7} vertices {len(m.ids)//3:7} faces\n')
