"""Authoring entry point. Run from garage/lab with Python 3 + NumPy and a local MinGW build of shade.cpp."""
from forms import *
import bogie,crown,hull,sys,ctypes,time
from ctypes import c_void_p as ptr,c_float
SHADER=ctypes.CDLL(str(ROOT/'lab'/'shade.dll'))
def occlude(data,faces,steps=80,span=12.,scale=.41,res=1280):
    data=np.ascontiguousarray(data,dtype=np.float32)
    faces=np.ascontiguousarray(faces,dtype=np.int32)
    vis=np.zeros(len(data),dtype=np.float32)
    SHADER.occlusion(ptr(data.ctypes.data),len(data),ptr(faces.ctypes.data),len(faces),steps,ptr(vis.ctypes.data),c_float(span),c_float(scale),res)
    return vis

def assemble(parts,h,lod,turn=.0,lift=.0,kick=.0):
    data=[];faces=[];ids=[]
    offset=0
    def add(key,p=O,R=I):
        nonlocal offset
        src,tri=parts[key]
        a=src.copy()
        a[:,:3]=src[:,:3]@R.T+p
        a[:,3:6]=normalized(src[:,3:6]@R.T)
        data.append(a)
        faces.append(tri+offset)
        ids.append((key,offset))
        offset+=len(src)
    origin=v(0,1.72,-.30)
    rt=roty(turn)
    rg=rt@rotx(lift)
    mount=origin+rt@v(0,.57,-1.07)
    add(0)
    add(1,origin,rt)
    add(2,mount,rg)
    add(3,mount+rg@(Z*kick*(.41 if h else .31)),rg)
    if lod<2:
        count,r,y,w=bogie.dims(h)
        route=bogie.contact_path(h)
        route=np.vstack((route,route[:1]))
        # Remove zero-length tangents around straight stretches.
        lengths=np.linalg.norm(np.diff(route,axis=0),axis=1)
        dist=np.r_[0,np.cumsum(lengths)]
        links=round(dist[-1]/.167)
        if lod==0:print('path',h,round(dist[-1],4),'m,',links,'shoes per track')
        for s in (-1,1):
            R=roty(pi if s==-1 else 0.)
            x=bogie.AXLE*s
            for i,z in enumerate(np.linspace(-2.10,2.10,count)):
                add(4,(x,y,z),R@rotx(i*.42))
                root=v(s*1.021,.696,z-.226)
                dest=v(s*1.021,y,z)
                add(8,root,local_z(dest-root)@np.diag([1,1,np.linalg.norm(dest-root)]))
            add(5,(x,bogie.END_Y,-bogie.END_Z),R)
            add(6,(x,bogie.END_Y,bogie.END_Z),R)
            for i in range(links):
                u=dist[-1]*(i+.21)/links
                idx=np.searchsorted(dist,u)-1
                k=(u-dist[idx])/lengths[idx]
                q=mix(route[idx],route[idx+1],k)
                y1,z1=route[idx+1]-route[idx]
                add(7,(x,q[0],q[1]),rotx(-atan2(y1,z1)))
    return np.vstack(data),np.vstack(faces),ids

def construct(h,lod,quick=False,order='full'):
    t0=time.time()
    funcs=[hull.hull,crown.shell,crown.mantlet,crown.tube_gun,bogie.roadwheel,
           lambda m,h:bogie.endwheel(m,h,False),lambda m,h:bogie.endwheel(m,h,True),bogie.shoe,bogie.rocker]
    parts={}
    for key,func in enumerate(funcs[:4] if lod==2 else funcs):
        m=Mesh(lod);func(m,h)
        d,f=m.bake()
        if not np.isfinite(d).all():raise RuntimeError('nonfinite')
        parts[key]=(d,f)
    d,f,ids=assemble(parts,h,lod)
    if not quick:
        vis=occlude(d,f,steps=[68,44,24][lod],res=[1280,880,600][lod])
        for key,offset in ids[:4]:
            a=parts[key][0]
            a[:,13]*=vis[offset:offset+len(a)]
        for key in range(4,len(parts)):
            a,tri=parts[key]
            a[:,13]*=occlude(a,tri,steps=[56,32,20][lod],span=1.3 if key<8 else 2.5,scale=.18,res=360)
    print(h,lod,len(f),'assembly tris,',sum(len(k[1]) for k in parts.values()),'unique tris,',round(time.time()-t0,2),'sec',flush=True)
    if order=='full' or lod==0:
        np.savez(ROOT/'lab'/('detail%d_%d.npz'%(int(h),lod)),**{('d%d'%i):p[0] for i,p in parts.items()},**{('t%d'%i):p[1] for i,p in parts.items()})
    return parts
def retrieve(h,lod=0):
    with np.load(ROOT/'lab'/('detail%d_%d.npz'%(int(h),lod))) as inp:
        return {k:(inp['d%d'%k],inp['t%d'%k]) for k in range(len(inp.files)//2)}
if __name__=='__main__':
    for h,name in enumerate(['swift','tusk']):
        if ('--swift' in sys.argv and h) or ('--tusk' in sys.argv and not h):continue
        meshes={}
        for lod in (0,1,2):
            parts=construct(bool(h),lod,'--quick' in sys.argv)
            for i,part in parts.items():meshes[lod*10+i]=part
        if '--dry' not in sys.argv:package(meshes,ROOT/(name+'.dat'))

