"""Author purpose-specific LODs, keeping large surfaces and silhouettes.
All vertices remain in shared base buffers, each LOD has a compact index buffer.
"""
from craft import OUT
import numpy as np, struct, zlib
for path in OUT.glob('*.bin'):
    data=path.read_bytes()
    v,ic,rl=struct.unpack('<III',data[:12])
    size=v*48+ic*4
    raw=zlib.decompress(data[12:])[:size]
    pts=np.frombuffer(raw,np.float32,count=v*3).reshape(-1,3)
    ix=np.frombuffer(raw,np.int32,offset=v*48).reshape(-1,3)
    ids=path.stem
    if ids.startswith(('reed','crown','distant','bush','tuft','rock','sign','shoe','fence','hay','vanes')):continue
    elif ids.startswith(('trunk',)):levels=[(.078,.016),(.185,.06),(.31,.189)]
    elif ids.startswith(('house','nave','wall','crate','mill','pole','station','standpipe','wagon','barn','bunker','derrick','well','rails','parapet','signal')) or ids=='tower':levels=[(.071,.014),(.148,.05),(.37,.248)]
    elif ids.startswith(('wheel','idler')):levels=[(.019,.0024),(.049,.0078)]
    else:levels=[(.018,.00096),(.052,.005),(.136,.016)]
    a,b,c=pts[ix[:,0]],pts[ix[:,1]],pts[ix[:,2]]
    areas=np.linalg.norm(np.cross(b-a,c-a),axis=1)*.5
    saved=[]
    for error,min_area in levels:
        take=ix[areas>min_area]
        if len(take)<8 or len(take)>=len(ix):continue
        raw+=struct.pack('<fI',error,take.size)+take.tobytes()
        saved.append(len(take))
    path.write_bytes(struct.pack('<III',v,ic,len(raw))+zlib.compress(raw,6))
    print(ids,len(ix),saved)
