"""Small atlas for local shadowing, contact grime and convex edge wear on close vehicles.

The charts are created from the authored surfaces. No external textures are used.
RGBA paint chemistry stays per-vertex on everything else.
"""
from build import *
from scipy.ndimage import distance_transform_edt,gaussian_filter
import time,math
SIZE=1536
PAD=3
def chart_parts(parts,idx):
    d,f=parts[idx]
    pos=d[:,:3]
    p=pos[f]
    edges=np.roll(p,-1,axis=1)-p
    lens=np.linalg.norm(edges,axis=2)
    cross1=np.cross(edges[:,0],edges[:,1])
    area=np.linalg.norm(cross1,axis=-1)*.5
    nf=normalized(cross1)
    axis=np.argmax(np.abs(nf),axis=-1)
    branch=axis*2+(nf[np.arange(len(axis)),axis]>0)
    mat=np.rint(d[f[:,0],12]).astype(int)
    mask=(area>.00042)&(lens.max(axis=1)>.054)&(~np.isin(mat,[5,9,10,13,14]))
    # Weld only to discover the adjacent planes of a hard edge, never to smooth it.
    points=np.rint(pos*12000).astype('<i4')
    keys=np.ascontiguousarray(points).view('|V12').reshape(-1)
    _,weld=np.unique(keys,return_inverse=True)
    links=defaultdict(list)
    for j,tri in enumerate(weld[f]):
        for k in range(3):
            edge=tuple(sorted((tri[(k+1)%3],tri[(k+2)%3])))
            links[edge].append((j,k))
    parent=np.arange(len(f),dtype=np.int32)
    def root(a):
        while parent[a]!=a:
            parent[a]=parent[parent[a]]
            a=parent[a]
        return a
    crease=np.zeros((len(f),3),np.float32)
    for pairs in links.values():
        if len(pairs)!=2:continue
        (i,e),(j,q)=pairs
        if not mask[i] and not mask[j]:continue
        dot=nf[i].dot(nf[j])
        # Normal-discontinuous outer edges receive a chipped coating. Concave seams stay dark.
        test=nf[i].dot(p[j,q]-p[i,(e+1)%3])
        if dot<.955 and test<-.00008:
            strength=min(1.,(1.-dot)*2.60)
            crease[i,e]=strength
            crease[j,q]=strength
        if mask[i] and mask[j] and dot>.77 and branch[i]==branch[j]:
            parent[root(i)] = root(j)
    clusters=defaultdict(list)
    for i in np.nonzero(mask)[0]:clusters[root(i)].append(i)
    charts=[]
    for cluster in clusters.values():
        cluster=np.array(cluster,dtype=np.int32)
        total=area[cluster].sum()
        if total<.0039:continue
        ax=axis[cluster[0]]
        projected=p[cluster][:,:,[(ax+1)%3,(ax+2)%3]]
        projected=projected-np.min(projected,axis=(0,1))
        ext=np.max(projected,axis=(0,1))
        if min(ext)<.030 or total<float(ext.prod())*.116:continue
        if ext[0]<ext[1]:ext=ext[::-1];projected=projected[:,:,::-1]
        # Signed edge distance on a triangle is weight times the corresponding height.
        heights=2.*area[cluster,None]/np.maximum(lens[cluster][:,[1,2,0]],1.e-7)
        charts.append(dict(idx=idx,tri=cluster,xy=projected,size=ext,crease=crease[cluster],heights=heights,total=total))
    return charts

def packing(charts):
    # First-fit shelves sorted by height.
    charts.sort(key=lambda c:-c['size'][1])
    for density in range(125,47,-3):
        y=0
        shelves=[]
        for c in charts:
            w,h=np.ceil(c['size']*density).astype(int)+PAD*2+1
            chosen=None
            for shelf in shelves:
                if shelf[0]+w<=SIZE and shelf[2]>=h:
                    chosen=shelf
                    break
            if chosen is None:
                if y+h>SIZE or w>SIZE:break
                chosen=[0,y,h]
                shelves.append(chosen)
                y+=h
            c['base']=np.array([chosen[0]+PAD,chosen[1]+PAD])
            chosen[0]+=w
        else:return density
    raise RuntimeError('Atlas packing failed')

def image_coverage(charts,density):
    projected=np.concatenate([c['xy']*density+c['base'] for c in charts]).astype(np.float32)
    tri=np.arange(projected.shape[0]*3,dtype=np.int32).reshape(-1,3)
    ab=projected[:,1]-projected[:,0]
    ac=projected[:,2]-projected[:,0]
    flip=ab[:,0]*ac[:,1]-ab[:,1]*ac[:,0]>0
    tri[flip]=tri[flip,::-1]
    xy=np.ascontiguousarray(np.concatenate([projected.reshape((-1,2)),np.ones((tri.size,1),np.float32)],axis=1),dtype=np.float32)
    depth=np.full((SIZE,SIZE),-1.e8,np.float32)
    ids=np.full(depth.shape,-1,np.int32)
    weights=np.zeros((SIZE,SIZE,3),np.float32)
    SHADER.draw(ptr(xy.ctypes.data),SIZE,SIZE,ptr(depth.ctypes.data),ptr(tri.ctypes.data),len(tri),ptr(ids.ctypes.data),ptr(weights.ctypes.data))
    mask=ids>=0
    indices=ids[mask]
    weights=weights[mask]
    reverse=flip[indices]
    weights[reverse]=weights[reverse,::-1]
    probe=np.arange(0,len(indices),199)
    locations=np.einsum('ki,kij->kj',weights[probe],projected[indices[probe]])
    assert np.max(abs(locations-np.argwhere(mask)[probe,::-1]))<.08,'bad texture projection'
    heights=np.concatenate([c['heights'] for c in charts])
    crease=np.concatenate([c['crease'] for c in charts])
    near=weights*heights[indices]
    border=crease[indices]*np.exp(-np.maximum(.0,near)*78.)
    # A chart contains the original corners plus a small texel gutter on all sides.
    return mask,indices,weights,np.max(border,axis=-1)

def evaluate(h,quick=False):
    t0=time.time()
    parts=retrieve(h)
    combined,faces,order=assemble(parts,h,0)
    offsets={k:pos for k,pos in order[:4]}
    charts=[]
    for key in range(4):charts+=chart_parts(parts,key)
    density=packing(charts)
    area=sum(c['total'] for c in charts)
    print('model',h,'charts',len(charts),'sqm',round(float(area),1),'density',density,'px/m',flush=True)
    mask,indices,weights,edge=image_coverage(charts,density)
    groups=[parts[c['idx']][1][c['tri']]+offsets[c['idx']] for c in charts]
    tris=np.concatenate(groups)
    samples=np.zeros((len(indices),14),np.float32)
    for j in range(3):
        samples[:,:6]+=combined[tris[indices,j],:6]*weights[:,j:j+1]
    samples[:,3:6]=normalized(samples[:,3:6])
    # Full-assembly visibility, including overhanging lips, boltheads and suspended fittings.
    print('samples',len(samples),'preparation',round(time.time()-t0,2),'s',flush=True)
    ao=occlude(np.vstack((combined,samples)),faces,steps=24 if quick else 88,span=10.65,scale=.34,res=1024 if quick else 1624)[len(combined):]
    canvas=np.zeros((SIZE,SIZE,2),np.float32)
    canvas[mask]=np.stack((ao,edge),axis=-1)
    # Dilate the nearest valid sample into the gutter so mipmaps stay clean.
    nearest=distance_transform_edt(~mask,return_indices=True,return_distances=False)
    canvas=canvas[nearest[0],nearest[1]]
    canvas[:,:,0]=gaussian_filter(canvas[:,:,0],.54)
    canvas[:,:,1]=gaussian_filter(canvas[:,:,1],.37)
    fields=np.rint(np.clip(canvas,0,1)*255).astype(np.uint8)
    prepared={}
    # Only split vertices at chart boundaries. UV2's integer field keeps the recipe tag.
    for key,(data,triangles) in parts.items():
        if key>3:
            prepared[key]=(data,triangles)
            continue
        baked=np.zeros(len(triangles),bool)
        entries=[];remapped=[];base=0
        for c in charts:
            if c['idx']!=key:continue
            ix=c['tri']
            baked[ix]=True
            tri=triangles[ix]
            ids,first,rw=np.unique(tri.ravel(),return_index=True,return_inverse=True)
            uv=(c['xy'].reshape(-1,2)[first]*density+c['base']+.5)/SIZE
            a=data[ids].copy()
            a[:,12]=np.rint(a[:,12])+uv[:,0]*.78
            a[:,13]=1.11+uv[:,1]*.76
            entries.append(a)
            remapped.append(rw.reshape(-1,3).astype(np.int32)+base)
            base+=len(a)
        ids,rw=np.unique(triangles[~baked].ravel(),return_inverse=True)
        entries.append(data[ids].copy())
        remapped.append(rw.reshape(-1,3).astype(np.int32)+base)
        prepared[key]=(np.vstack(entries),np.vstack(remapped))
    print('atlas ready',round(time.time()-t0,2),'s',flush=True)
    target=ROOT/'lab'/('coated%d.npz'%h)
    np.savez(target,**{('d%d'%i):p[0] for i,p in prepared.items()},**{('t%d'%i):p[1] for i,p in prepared.items()},atlas=fields)
    return prepared,fields

def read(h):
    with np.load(ROOT/'lab'/('coated%d.npz'%h)) as a:
        return {i:(a['d%d'%i],a['t%d'%i]) for i in range(9)},a['atlas']

def deliver(h,prepared,fields):
    name=['swift','tusk'][int(h)]
    atlas=fields.tobytes()
    path=ROOT/(name+'_seams.dat')
    temp=path.with_suffix('.new')
    temp.write_bytes(struct.pack('<I',len(atlas))+zlib.compress(atlas,6))
    temp.replace(path)
    meshes={10*lod+key:v for lod in [1,2] for key,v in retrieve(h,lod).items()}
    meshes.update(prepared)
    package(meshes,ROOT/(name+'.dat'))

if __name__=='__main__':
    for model in (0,1):
        if '--swift' in sys.argv and model or '--tusk' in sys.argv and not model:continue
        new,atlas=read(model) if '--saved' in sys.argv else evaluate(model,'--quick' in sys.argv)
        if '--deliver' in sys.argv:deliver(model,new,atlas)

