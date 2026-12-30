"""Waterline, reflected tree profile and original loopable capillary waves."""
from mason import *
from wear import BARK,ASH,ROCK

def banks(h):
    wet=np.where(h[582:699]<=-.005,True,False)
    north=np.argmax(wet,axis=0)-58
    south=58-np.argmax(wet[::-1],axis=0)
    return north,south

def brush(m,lod,style):
    rng=random.Random(8743+style*343+lod)
    rnd=rng.uniform
    # Individual tapered blades never become solid rectangular billboards.
    count=[29,15,7][lod]
    for i in range(count):
        a=i*2.399
        t=arc(a)
        f=rnd(.031,.74)
        base=add(mul(t,f),(0,-.142,0))
        w=rnd(.025,.057)*(1.+lod*.61)
        height=rnd(.55,1.49)*(1.-.51*f)
        middle=add(base,add(mul(t,f*.38),(0,height*.62,0)))
        tip=add(base,add(mul(t,f*.84),(0,height,.03)))
        c=rng.choice([(.346,.396,.118),(.416,.407,.19),(.539,.469,.212),(.311,.36,.161)])
        c=mul(c,rnd(.8,1.12))
        if style==1:c=mul(c,1.18)
        lateral=mul(arc(a+1.57),w)
        start,end=sub(base,lateral),add(base,lateral)
        if lod>0:
            m.poly([start,end,tip],22,UP,colors=[mul(c,.66),mul(c,.66),mul(c,1.14)],wind=[0,0,.087])
        else:
            a1,b1=sub(middle,mul(lateral,.63)),add(middle,mul(lateral,.63))
            m.poly([start,end,b1,a1],22,UP,colors=[mul(c,.57),mul(c,.57),c,c],wind=[0,0,.043,.043])
            m.poly([a1,b1,tip],22,UP,colors=[c,c,mul(c,1.14)],wind=[.043,.043,.102])
    if style==0 and lod<2:
        for j in range(5 if lod==0 else 2):
            a=arc(rnd(0,2*pi))
            p=mul(a,rnd(.045,.43))
            v=add(mul(a,.184),(0,rnd(1.23,1.68),0))
            v1=add(p,v)
            side=mul(arc(rnd(-pi,pi)),.018)
            m.poly([sub(p,side),add(p,side),add(v1,side),sub(v1,side)],22,UP,shade=(.372,.324,.133),wind=[0,0,.081,.081])
            for j2 in [0,1]:
                s=mul(arc(j2*pi*.5),.03)
                bot=lerp3(p,v1,.78)
                top=lerp3(p,v1,.95)
                m.poly([sub(bot,s),add(bot,s),add(top,s),sub(top,s)],22,UP,shade=(.252,.137,.059),wind=[.068,.068,.079,.079])

def flotsam(m,lod,style):
    rng=random.Random(8743+style*343)
    if style==0:
        for i in range(8 if lod==0 else 4):
            x,z=rng.uniform(-.85,.85),rng.uniform(-.36,.36)
            r=rng.uniform(.107,.463)
            m.post(x,z,-r*.93,r*.47,r,r*.691,ROCK,6 if lod==0 else 4,shade=rng.uniform(.73,1.06),smooth=False)
    else:
        m.cyl((-1.73,.075,0),(1.53,-.091,.04),.162,.116,BARK,7,cap=ASH)
        m.cyl((-.57,.06,.08),(-1.11,.38,.84),.073,.044,BARK,5)
        m.cyl((.21,.02,-.01),(.58,.16,-.62),.05,.037,BARK,4)

def margin(lib,ground,road):
    low,high=banks(ground)
    rng=random.Random(453819)
    rnd=rng.uniform
    clusters=[]
    debris=[]
    for style in [0,1]:
        clusters.append([lib.mesh(f'sedge{style}_{k}',lambda m:brush(m,k,style),1) for k in range(3)])
        debris.append([lib.mesh(f'foreshore{style}_{k}',lambda m:flotsam(m,k,style)) for k in [0,1,1]])
    for bank,d in [(low,-1),(high,1)]:
        for i in range(175):
            center=rnd(-621,621)
            if min(abs(center-350),abs(center+345))<18 or abs(center)<13.:continue
            for j in range(rng.randrange(3,7)):
                x=center+rnd(-3.5,3.5)
                z=float(bank[round(x+640)])+d*rnd(-.34,2.31)
                h=float(ground[round(z+640),round(x+640)])
                if h<-.37 or h>1.41 or road[round(z+640),round(x+640)]>-.17:continue
                k=rng.randrange(2)
                turn=rnd(-pi,pi)
                shade=rnd(.81,1.08)
                size=rnd(.63,1.34)
                if i%7==0 and j<2:
                    lib.place(debris[int(j==0 and i%3==0)],8,(x,h,z),(mul(arc(turn),size),mul(UP,size),mul(arc(turn+pi*.5),size)),shade)
                else:
                    lib.place(clusters[k],8,(x,h,z),(mul(arc(turn),size),mul(UP,rnd(.71,1.16)),mul(arc(turn+pi*.5),size)),shade)

def bankmap(ground,props):
    # Four quantities per bank column: position, soil height, silhouette,
    # and leaf coverage. The shader does a two-step projection for reflections.
    borders=banks(ground)
    lines=[]
    for shore,d in zip(borders,[-1,1]):
        height=ground[640+shore+d*13,np.arange(len(shore))]
        near=np.maximum(.1,height)
        crown=near.copy()
        coverage=np.zeros_like(near)
        for k,x,z,y,w,dep,t,yaw,seed,aux in props:
            i=round(x+640)
            distance=(z-shore[i])*d
            if distance<-.5 or distance>55:continue
            rad=w
            if 12<=k<=16:rad=t*(.28 if k in [12,15] else (.61 if k==16 else .16))
            end=(t+y)*float(np.clip(31/(20+distance),.44,1.12))
            for j in range(max(0,round(i-rad)),min(1281,round(i+rad)+1)):
                span=max(.01,1.-((j-i)/max(.1,rad))**2)
                top=end*(span**.17)
                if top>crown[j]:
                    crown[j]=top
                    coverage[j]=1. if 12<=k<=16 else .35
        rgb=np.stack(((shore+64.)/128.,near/32.,crown/32.,coverage),axis=1)
        lines.append(sat(rgb)*255)
    save('banks',np.stack(lines,axis=0))

def waves():
    # A directional spectrum with finite fetch; conjugate symmetry follows
    # from the FFT of the driving real field. Unrelated short and long bands.
    n=512
    def swell(seed,angle,peak,pinch):
        rng=np.random.default_rng(seed)
        z,x=np.mgrid[0:n,0:n].astype('f')
        kz,kx=np.meshgrid(np.fft.fftfreq(n),np.fft.fftfreq(n),indexing='ij')
        sx=(kx*cos(angle)+kz*sin(angle))*pinch
        sz=kz*cos(angle)-kx*sin(angle)
        q=np.sqrt(sx*sx+sz*sz)+1.e-6
        band=np.exp(-.5*(np.log(q*peak)/.69)**2)/q**1.71
        sea=np.fft.ifft2(np.fft.fft2(rng.normal(size=(n,n)))*band).real
        dy=(np.roll(sea,1,axis=0)-np.roll(sea,-1,axis=0))*.5
        dx=(np.roll(sea,1,axis=1)-np.roll(sea,-1,axis=1))*.5
        return np.stack((dx,dy),axis=2)/np.std(dy)
    bank=swell(722,.29,23.,2.8)+.74*swell(93,-.71,14.,2.2)
    chop=swell(127,.12,8.,1.78)+.64*swell(436,1.77,5.,1.03)
    out=np.concatenate((bank,chop),axis=2)
    save('wavelets',127.5+out*44.)

if __name__=='__main__':
    survey=np.load(HERE/'survey.npz')
    bankmap(survey['h'],survey['props'])
    waves()
