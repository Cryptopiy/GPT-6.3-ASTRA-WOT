"""ThunderFord's original physical game sounds. The .bin holds mono pressure
grains and periodic engine/track textures. The running game determines the
RPM, load, distance, propagation delay, direction and mix. No samples needed.
Run python -I audio/lab/pressures.py with NumPy/SciPy.
"""
from pathlib import Path
import struct
import numpy as np
from scipy.signal import butter, sosfilt

fs=32000
rng=np.random.default_rng(64072201)
bank={}
def axis(seconds): return np.arange(round(seconds*fs))/fs
def norm(a): return a/(np.std(a)+1e-9)
def band(a,lo,hi,n=2):
    return sosfilt(butter(n,(lo,hi),btype='bandpass',fs=fs,output='sos'),a)
def grain(t,lo,hi,n=2):
    return norm(band(rng.normal(size=t.size),lo,hi,n))
def env(t,start,attack,decay):
    d=np.maximum(t-start,0)
    return (1.-np.exp(-d/attack))*np.exp(-d/decay)
def pack(name,a,loop=False,drive=.33):
    a=np.nan_to_num(a)
    a=a-np.mean(a)
    if loop:
        n=min(int(.16*fs),len(a)//6)
        cross=.5-.5*np.cos(np.pi*np.arange(n)/n)
        a[:n]=a[:n]*cross+a[-n:]*(1.-cross)
        a=a[:-n]
    else:
        n=max(1,min(len(a)//8,round(fs*.08)))
        a[-n:]*=np.linspace(1.,0.,n)**2
        a[:11]*=np.linspace(0.,1.,11)
    # Compress only the largest excursions; level at playback depends on distance.
    peak=np.percentile(abs(a),99.98)
    y=np.tanh(a/(max(peak,1e-8)*.89)*(1.+drive))
    y=y/(np.max(np.abs(y))+1e-10)
    rms=20*np.log10(np.std(y)+1e-10)
    if loop:assert abs(y[-1]-y[0])<.26,(name,y[-1]-y[0])
    assert -50.<rms<-4.,(name,rms)
    bank[name]=(loop,(np.clip(y,-1.,1.)*30200).astype('<i2'))
    print('%-13s %5.2f s %6.1f dB  %s'%(name,len(y)/fs,rms,'loop' if loop else ''))
def whack(t,hz=100,dec=.065):
    return np.sin(2*np.pi*hz*(t+.0022*(1-np.exp(-t/.006))))*env(t,0,.0009,dec)
def resonate(t,poles,scale=1.,tail=.1):
    out=np.zeros_like(t)
    for i,hz in enumerate(poles):
        decay=tail*rng.uniform(.64,1.4)
        out+=rng.uniform(.68,1.25)*np.sin(2*np.pi*hz*scale*t+rng.random()*np.pi)*env(t,0,.00045,decay)/(1+.28*i)
    return out
def put(dst,y,start,gain=1.):
    i=round(start*fs)
    if i<0 or i>=dst.size:return
    q=min(dst.size-i,y.size)
    dst[i:i+q]+=y[:q]*gain
def engine(name,rpm,throttle):
    # Irregular firing interval, crank and exhaust pulses, filtered induction
    # and chattering valvetrain. Four-stroke 12 firing events per two turns.
    duration=4.
    t=axis(duration+.16)
    n=round(rpm/60.*6.*duration)
    spacing=duration/n
    p=axis(.19)
    cyl=np.zeros_like(t); valve=np.zeros_like(t); frame=np.zeros_like(t)
    for i in range(n+24):
        start=spacing*(i+.12*rng.normal(0,.29)+.16*np.sin(i*.39))
        amp=(1.26 if i%6 in (0,2) else .91)*rng.uniform(.76,1.2)
        cluster=1.+.22*np.sin(i*2.5+.4)*np.exp(-p/.05)
        y=(whack(p,64+rng.random()*8,.027)*.79+whack(p,128+rng.random()*14,.013)*.56)*cluster
        y+=grain(p,70,390)*env(p,0,.00045,.014)*.49
        y+=grain(p,310,1000)*env(p,.002,.001,.011)*.18
        put(cyl,y,start,amp)
        put(valve,grain(p,510,2670)*env(p,0,.0002,.004),start+.006,rng.uniform(.18,.57))
        if i%3==0:
            put(frame,whack(p,rng.uniform(36,49),.052),start,amp)
    noise=grain(t,118,713)*.195+grain(t,480,1880)*.063+grain(t,83,195)*.16
    mix=norm(cyl)*(.66+.18*throttle)+norm(valve)*(.078+.073*throttle)+norm(frame)*.56+noise
    pack(name,mix,True,.03)
engine('idle',554,.0)
engine('drive',1240,.84)
engine('labour',846,1.)
t=axis(3.36)
clatter=grain(t,64,180)*.12+grain(t,210,870)*.11
tread=axis(.21)
for j in range(81):
    s=j*.041+rng.uniform(0,.0034)
    plate=resonate(tread,[276,473,884,1660,2044,3538],rng.uniform(.8,1.2),.024)*.22
    slap=grain(tread,130,3550)*env(tread,0,.00038,.009)*.55
    put(clatter,plate+slap,s,rng.uniform(.46,1.1))
    put(clatter,grain(tread,1500,4400)*env(tread,0,.00032,.009),s+.009,.115)
pack('links',clatter,True)
t=axis(4.16)
pack('earth',grain(t,52,226)*(1.+.4*np.sin(17.*t))+.46*grain(t,256,1100)+.13*grain(t,1020,3700),True)
t=axis(7.66)
wind=(grain(t,60,227,3)+grain(t,460,1080)*.28+grain(t,1200,3700)*.103)*(.76+.23*np.sin(t*1.24)+.1*np.cos(t*2.46))
pack('air',wind,True,.0)
t=axis(2.36)
fire=grain(t,97,580)*.5+grain(t,51,180)*.47+grain(t,380,1410)*.17
for k in range(105):
    q=axis(.05)
    put(fire,grain(q,800,5600)*env(q,0,.00016,.007),rng.random()*2.31,rng.uniform(.1,1.15))
pack('fire',fire,True)
t=axis(2.16)
pack('ford',(.42*grain(t,430,3500)+grain(t,190,550)+grain(t,1400,6200)*.21)*(.86+.18*np.sin(17.6*t)),True)

def report(label,a,deep,metal):
    t=axis(3.12 if deep else 2.46)
    wave=(np.exp(-t/.0067)*(1.-t/.0067))
    wave=np.r_[0.,np.diff(wave)]*4.+wave
    snap=.49*grain(t,880,11000)*env(t,0,.0002,.021)
    thunk=.92*grain(t,110,1320)*env(t,.001,.00042,.041)
    body=(whack(t,55*a,.101)+.57*whack(t,85*a,.059))*1.56
    wash=.64*grain(t,60,385)*env(t,.029,.009,.169)
    r=wave+snap+thunk+body+wash
    if metal:r+=resonate(t,[117,380,975,1586,2870],a,.12)*.24
    if deep:r+=grain(t,32,190)*env(t,.009,.002,.32)+grain(t,160,1500)*env(t,.01,.025,.2)*.35
    # Small-scale early scatter followed by several distant, diffuse returns.
    early=r.copy()
    for i in range(5):
        put(r,early,rng.uniform(.02,.085),rng.uniform(.073,.18)*(-1 if i%2 else 1))
    late=band(early,54,1360)
    for start,amp in [(.14,.21),(.22,.19),(.41,.115),(.58,.088),(.86,.052),(1.32,.029),(1.7,.017)]:
        put(r,late,start*rng.uniform(.94,1.06),amp)
    r+=.18*grain(t,36,229)*env(t,.12,.15,.64)
    r+=.094*grain(t,121,670)*env(t,.052,.086,.49)
    r+=.031*grain(t,780,1880)*env(t,.1,.037,.31)
    pack(label,band(r,24,12700),False,.73)
report('main',1.,False,True)
report('heavy',.89,False,True)
report('eruption',.81,True,False)
report('earthburst',1.14,False,False)
t=axis(.84)
pack('glance',resonate(t,[847,1400,2571,6049],1.,.073)*.57+grain(t,300,3200)*env(t,0,.0009,.037)+np.sin(np.cumsum(np.pi*2/fs*(785.0+1945.*np.exp(-t/.122)+14.*np.sin(t*61.))))*env(t,0,.004,.126)*.62,False,.33)
pack('clang',resonate(t,[290,439,875,1712,2872],.96,.174)+grain(t,170,3200)*env(t,0,.0003,.042)*1.3+whack(t,69,.096)*1.95,False,.66)
pack('punch',grain(t,56,168)*env(t,0,.00041,.155)*1.19+whack(t,79,.107)+grain(t,260,1300)*env(t,.01,.00131,.057)+resonate(t,[219,558,798,1456],.81,.1)*.51,False,.83)
pack('hiss',grain(t,220,4300)*env(t,.013,.007,.26)*.73+whack(t,114,.092)*.84,False,.22)
pack('splash',grain(t,332,5600)*env(t,.052,.036,.21)*.37+grain(t,122,803)*env(t,0,.003,.14)+whack(t,77,.06),False,.42)
for label,hz,tempo in [('load',580,.16),('seat',290,.049),('switch',1420,.019)]:
    t=axis(tempo*2.4+.19)
    out=np.zeros_like(t)
    for i,g in enumerate([.75,.29,1.]):
        q=axis(.18)
        put(out,g*(resonate(q,[142,hz,1.75*hz,2.47*hz],(1.+.17*i),.052)+grain(q,340,4310)*env(q,.001,.00054,.013)),tempo*i)
    out+=.21*grain(t,336,2606)*env(t,.012,.01,tempo*.51)
    pack(label,out,False,.15)
for tag,poles in [('glass',[1334,1510,2790,3580,5364]),('timber',[163,286,510,729]),('stone',[110,195,256,336])]:
    t=axis(1.24)
    out=whack(t,poles[0],.068)*.77+grain(t,155,3600)*env(t,.0,.00037,.041)
    for i in range(36):
        q=axis(.31)
        s=rng.random()**2*.88
        ring=resonate(q,poles,rng.uniform(.74,1.5),.15 if tag=='glass' else .026)
        put(out,ring*.55+grain(q,610,5500)*env(q,0,.00023,.018)*.46,s,rng.uniform(.06,.61)*(1.-s))
    pack(tag,out,False,.55)
t=axis(1.76)
pack('pass',grain(t,250,800)*np.exp(-((t-.71)/.136)**2)+grain(t,950,3200)*.47*np.exp(-((t-.73)/.036)**2)+grain(t,150,670)*env(t,.733,.001,.123)*.33)
out=Path(__file__).resolve().parents[1]/'field.bin'
with out.open('wb') as f:
    f.write(struct.pack('<4sII',b'TF01',fs,len(bank)))
    for label,(loop,pcm) in bank.items():
        f.write(struct.pack('<16sBI',label.encode(),loop,len(pcm)))
        f.write(pcm.tobytes())
print(out.name,out.stat().st_size)
