"""Generate fully original seamless scalar fields for the game shaders."""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
rng=np.random.default_rng(171736)
size=1024
out=Path(__file__).resolve().parent.parent/'art'
out.mkdir(exist_ok=True)
def field(radius):
    a=gaussian_filter(rng.standard_normal((size,size)).astype('f'),radius,mode='wrap')
    return (a-a.mean())/a.std()
def fbm(sizes):
    weights=np.arange(1,len(sizes)+1,dtype='f')**(-.52)
    a=sum(w*field(rad) for w,rad in zip(weights,sizes))
    return a/a.std()
def output(name,channels):
    Image.fromarray(np.uint8(np.clip(np.dstack(channels)*255,0,255))).save(out/name)
rough=field(.69); grunge=fbm([25,13,7,3.2,1.7,.83,.29]); clouds=fbm([69,28,15,8,4,2,1])
grooves=field((5.5,.55))
scratches=np.zeros((size,size),'f')
for k in range(520):
    x,y=rng.uniform(0,size,2)
    theta=rng.uniform(0,np.pi)
    path=np.arange(rng.integers(3,38))
    q=(x+np.sin(theta)*path).astype('i')%size
    w=(y+np.cos(theta)*path).astype('i')%size
    scratches[q,w]=rng.uniform(.15,.87)
scratches=gaussian_filter(scratches,.49,mode='wrap')
wear=scratches+np.maximum(0,rough*.23+grunge*.16-.47)+np.maximum(0,grooves*.12-.2)
output("grain.png",[.5+.181*grunge,.5+.15*clouds,wear,.51+.21*rough])
fine=field(.5)
ruts=field((9,1.1))
det=fbm([6,3,1,.37])
grass=field((2.8,.58))*.08+det*.095+fine*.06+grunge*.065
stones=np.maximum(0,det+fine*.29-1.24)
soil=grunge*.078+fine*.094+det*.062+stones*.18
output("soil.png",[.46+grass,.43+soil,.47+clouds*.14+det*.07,.44+ruts*.116+stones*.19+fine*.12])
# A field of broken, wavy mineral tones and stratified stone grain.
y,x=np.indices((size,size))
level=np.sin(y*2*np.pi/128+clouds*.86+.12*det)*.15
stone=.5+(grunge*.089+det*.087+fine*.047+level*.304)
moss=.46+.175*clouds+det*.11
output('stone.png',[stone, moss, .5+det*.159, .5+fine*.18])
