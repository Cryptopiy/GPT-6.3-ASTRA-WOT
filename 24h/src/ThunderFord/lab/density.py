"""Generate small translucent textures from a three-dimensional density field."""
from pathlib import Path
import numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter

rng=np.random.default_rng(835960)
def noise(dim,t):
    data=rng.standard_normal((dim,)*3,dtype=np.float32)
    return map_coordinates(data,t*dim,order=1,mode='grid-wrap')
def billow():
    n=144
    t=np.indices((47,n,n),dtype=np.float32)/np.array([47,n,n],np.float32).reshape((3,1,1,1))
    z,y,x=t*2.-1.
    base=np.sqrt(x*x+y*y+z*z)
    turbulence=0
    for i,amp in enumerate((.13,.078,.046,.035,.021)):
        turbulence+=noise(4*2**i,t)*amp
    density=np.clip((.727-base+turbulence)*4.8,0,1.)*np.clip((1.-base)*6.,0,1.)
    # Trace a directional light through the same volume to preserve rolling shadows.
    depth=np.zeros_like(x)
    for k in range(1,19):
        depth+=np.roll(density,(k,k*2,-k),(0,1,2))*.118
    shadow=np.exp(-depth)
    illum=.55+.4*shadow+.092*(1.-np.abs(x))
    local=density*.094
    weight=np.exp(-np.cumsum(local,axis=0))*local
    dark=np.sum(illum*weight,axis=0)/np.maximum(np.sum(weight,axis=0),.0001)
    alpha=1.-np.exp(-np.sum(local,axis=0))
    grey=np.clip(gaussian_filter(dark,.41)*1.07,0,1.)
    return np.stack((grey,grey,grey,alpha),axis=-1)
y,x=np.indices((96,96),dtype=np.float32)/47.5-1.
r=np.sqrt(x*x+y*y)
def rgba(alpha):
    col=np.ones((*alpha.shape,4),dtype=np.float32)
    col[:,:,3]=alpha
    return col
soft=rgba(np.clip(1.-r,.0,1.)**1.65)
streak=rgba(np.clip(1.-np.abs(x),0.,1.)**1.7*np.clip(1.-np.abs(y),0.,1.)**.42)
with (Path(__file__).resolve().parents[1]/'vfx/clouds.dat').open('wb') as f:
    for tex in [billow(),billow(),soft,streak]:
        print(tex.shape,round(float(tex[:,:,3].max()),3))
        f.write(np.array([tex.shape[0]],'<u4').tobytes())
        f.write(np.clip(tex*255.,0,255).astype(np.uint8).tobytes())
