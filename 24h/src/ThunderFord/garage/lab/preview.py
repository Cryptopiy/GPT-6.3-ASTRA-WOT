"""Local software-only geometry and material inspection. No desktop capture or live renderer."""
from build import *
from PIL import Image
import argparse
from scipy.ndimage import gaussian_filter
os.environ['OPENBLAS_NUM_THREADS']='1'
def unpack(file,shape):
    return np.frombuffer(zlib.decompress((ROOT/(file+'.dat')).read_bytes()[4:]),dtype=np.uint8).reshape(shape).astype(np.float32)/255
FIELD=unpack('foundry',(1024,1024,4))
LETTERS=unpack('stencil',(128,960))
ATLAS=None
def sample_atlas(uv):
    size=ATLAS.shape[0]
    xy=np.clip(uv*size-.5,0,size-1.01)
    x,y=xy.astype(np.int32).T
    a,b=(xy-np.floor(xy)).T
    row0=blend(ATLAS[y,x],ATLAS[y,x+1],a)
    row1=blend(ATLAS[y+1,x],ATLAS[y+1,x+1],a)
    return blend(row0,row1,b)
def tile(coords):
    points=np.floor(coords*1024).astype(np.int32)%1024
    return FIELD[points[:,1],points[:,0]]
def clamp(t):return np.clip(t,0.,1.)
def smooth(a,b,t):
    r=clamp((t-a)/(b-a))
    return (3-2*r)*r*r
def blend(a,b,t):return a+(np.array(b)-np.array(a))*t[:,None]
def process(sample,local,part,team,h,wear=0):
    base=sample[:,8:11]/255
    loss=sample[:,11]
    mat=np.floor(sample[:,12]+.015).astype(np.int32)
    ao=clamp(sample[:,13])
    edge=np.zeros_like(ao)
    chart=(sample[:,13]>1.07)
    if ATLAS is not None and chart.any():
        uv=np.stack(((sample[chart,12]-mat[chart])/.78,(sample[chart,13]-1.11)/.76),axis=-1)
        baked=sample_atlas(uv)
        ao[chart]=baked[:,0]
        edge[chart]=baked[:,1]
    tex=sample[:,6:8]*.463+[.272,.169]
    n1=tile(tex);n2=tile(tex*2.929+[.22,.174])
    grain=n2[:,3]-.5
    stain=n1[:,1]+.33*grain
    patina=n1[:,0]-.5
    chipped=n2[:,2]*.86+n1[:,2]*.14
    oxide=smooth(.68,.84,stain+patina*.14)
    rough=np.full(len(part),.77,dtype=np.float32)
    metal=np.full_like(rough,.08)
    glow=np.zeros_like(base)
    exposed=np.zeros_like(rough)
    enamel=np.array([.368,.394,.266] if team==0 else [.416,.358,.291])
    if h:enamel*=np.array([.975,.958,.956])
    paint=mat<2
    base[paint]*=enamel
    base[paint]*=(1.+.30*patina+.105*grain-.115*(stain-.5))[paint,None]
    rivet=smooth(.73,.93,loss+n1[:,2]*.28)
    exposed[paint]=smooth(.926-loss*.232,.989-loss*.213,chipped+patina*.115)[paint]
    edge_wear=smooth(.515,.855,edge*.65+chipped*.71+patina*.19)
    worn=clamp(exposed+rivet*.14+edge_wear*.79)*paint
    primary=blend([.365,.245,.165],[.512,.502,.427],smooth(.3,.72,n1[:,0]))
    base=blend(base,primary,worn)
    base=blend(base,[.228,.161,.115],oxide*.31*paint)
    base=blend(base,[.534,.529,.448],edge_wear*.69*paint)
    base=blend(base,[.204,.169,.11],(.97-ao).clip(0,1)*smooth(.36,.76,stain)*paint*.73)
    rough[paint]=(.652+.117*patina+.121*(stain-.5)-worn*.26)[paint]
    metal[paint]=(.155+worn*.52)[paint]
    cell=2-np.sign(local[:,0])*(local[:,2]-.063)/.18
    line=.5-(local[:,1]-.638)/.277
    stamp=(mat==1)&(abs(local[:,0])>1.)&(cell>0)&(cell<4)&(line>0)&(line<1)
    if stamp.sum():
        c=cell[stamp]
        code=np.array([10+team,1,7,2])[c.astype(int)]
        x=((code+c%1)*80).astype(int);y=(line[stamp]*128).astype(int)
        a=LETTERS[y,x]*(1.-.9*exposed[stamp])*(1.-.66*smooth(.71,.93,stain[stamp]))
        base[stamp]=blend(base[stamp],np.array([.851,.818,.672])*(1.+.13*patina[stamp,None]),a*.93)
    mask=np.isin(mat,[2,12,14])
    exposed[mask]=smooth(.18,.79,loss*n1[:,1]+n2[:,3]*.29)[mask]
    metal[mask]=(.52+.27*exposed)[mask]
    rough[mask]=(.61-.27*exposed+grain*.11)[mask]
    base[mask]*=(.968+patina*.18+grain*.182+.152*exposed)[mask,None]
    base=blend(base,[.321,.196,.134],oxide*.63*mask)
    soft=(mat==3)|(mat==4)|(mat==7)
    base[soft]*=(1.+patina*.29+grain*.234)[soft,None]
    metal[soft]=0;rough[soft]=.88
    other=np.isin(mat,[6,8,11,13])
    base[other]*=(.99+.325*patina+.187*grain)[other,None]
    glass=np.isin(mat,[5,9,10])
    rough[glass]=.188;metal[glass]=.19
    glow[glass]=base[glass]*.18
    skirt=1.-smooth(.17,1.76,sample[:,1])
    thrown=smooth(.56,1.115,n1[:,1]*.84+n2[:,0]*.20+patina*.44+skirt*.338)
    mud=np.minimum(skirt*(.24+.84*thrown)+thrown*.38+.16*(part>3),.87)
    mud[mat==12]*=(1.-.71*exposed[mat==12])
    earth=blend([.205,.162,.112],[.448,.365,.244],n2[:,0]*.66+n1[:,3]*.34)
    base=blend(base,earth,mud)
    rough+=(.51+.185*patina-rough)*mud
    metal*=1.-.72*mud
    if wear>0:base=blend(base,np.array([.125,.104,.088])*(.82+.48*patina+.16*grain)[:,None],clamp(wear*(.96+.36*patina+.16*grain)))
    base*=.192+.808*ao[:,None]
    return base,rough,metal,glow,ao

class Shade:
    def __init__(self,data,faces,direction,res=2250):
        self.length=res/13.
        self.light=unit(direction)
        self.R=basis(self.light,Y)
        self.res=res
        xy=(data[:,:3]@self.R).astype(np.float32)
        xy=np.ascontiguousarray(xy)
        xy[:,:2]=xy[:,:2]*self.length+self.res*.5
        self.depth=np.full((res,res),-1e10,np.float32)
        SHADER.hide(ptr(xy.ctypes.data),res,res,ptr(self.depth.ctypes.data),ptr(faces.ctypes.data),len(faces))
    def test(self,points,normal):
        xy=(points+.009*normal)@self.R
        q=np.rint(xy[:,:2]*self.length+self.res*.5).astype(np.int32)
        safe=np.clip(q,0,self.res-1)
        sample=(xy[:,2]+.011>self.depth[safe[:,1],safe[:,0]])
        return sample.astype(np.float32)

def render(h,eye,target,width=1400,height=800,team=0,lod=0,turn=0.,lift=.036,kick=0.,shadow_dir=(-.63,.93,.31),fov=26,tag='preview',wear=0.,sky=.0):
    global ATLAS
    if '--coated' in sys.argv and lod==0:
        import coating
        parts,atlas=coating.read(h)
        ATLAS=atlas.astype(np.float32)/255
    else:parts=retrieve(h,lod)
    data,faces,ids=assemble(parts,h,lod,turn,lift,kick)
    local=np.vstack([parts[key][0][:,:3] for key,off in ids])
    part=np.concatenate([np.full(len(parts[key][0]),key,np.int8) for key,off in ids])
    print('render',tag,len(faces),'tris',flush=True)
    dLight=Shade(data,faces,shadow_dir)
    d=dLight.light
    eye=np.asarray(eye)
    forward=unit(np.array(target)-eye)
    right=unit(cross(forward,Y))
    up=cross(right,forward)
    zoom=height/(2*np.tan(fov*pi/360.))
    xp=(data[:,:3]-eye)@np.stack((right,-up,forward),axis=1)
    xp[:,2]=1./np.maximum(1.e-5,xp[:,2])
    xp[:,:2]=xp[:,:2]*xp[:,2,None]*zoom+[width*.5,height*.5]
    xp=np.ascontiguousarray(xp,np.float32)
    depth=np.full((height,width),-1.e10,np.float32)
    triid=np.full((height,width),-1,np.int32)
    weights=np.zeros((height,width,3),np.float32)
    SHADER.draw(ptr(xp.ctypes.data),width,height,ptr(depth.ctypes.data),ptr(faces.ctypes.data),len(faces),ptr(triid.ctypes.data),ptr(weights.ctypes.data))
    out=np.zeros((height,width,3))
    for row in range(0,height,80):
        rows=slice(row,min(row+80,height))
        col=out[rows]
        ids=triid[rows]
        mask=ids>=0
        y,x=np.nonzero(~mask)
        if len(x):
            rays=forward+right*(x[:,None]-width/2)/zoom-up*(y[:,None]+row-height/2)/zoom
            hit=eye-rays*(eye[1]/np.minimum(rays[:,1],-.00002))[:,None]
            xy=hit[:,::2]
            s=dLight.test(hit,Y)
            g=tile(xy*.17)
            floor=np.array([.364,.337,.277])*(.87+g[:,0,None]*.16+g[:,3,None]*.10)
            dark=1.-smooth(.7,1.35,np.sqrt((hit[:,0]*.58)**2+(hit[:,2]*.311)**2))
            floor*=(1.-.54*dark)[:,None]
            floor*=np.array([.52,.587,.657])+s[:,None]*np.array([.593,.527,.431])
            haze=smooth(8.,58.,np.linalg.norm(xy,axis=-1))
            floor=blend(floor,[.655,.677,.662],haze)
            col[~mask]=floor
        if mask.sum()==0:continue
        tri=faces[ids[mask]]
        coeff=weights[rows][mask]*xp[tri,2]
        coeff/=coeff.sum(axis=1,keepdims=True)
        a=np.einsum('ij,ijk->ik',coeff,data[tri])
        obj=np.einsum('ij,ijk->ik',coeff,local[tri])
        keys=part[tri[:,0]]
        pos=a[:,:3];normal=normalized(a[:,3:6])
        base,rough,metal,glow,ao=process(a,obj,keys,team,h,wear)
        s=dLight.test(pos,normal)
        ndotl=clamp(normal@d)
        view=normalized(eye-pos)
        halfway=normalized(view+d)
        ndoth=clamp(np.sum(normal*halfway,axis=1))
        ndotv=clamp(np.sum(normal*view,axis=1))
        rim=(1.-ndotv)**3.3
        engine=1.-.16*(1.-ao)
        ambient=np.array([.538,.597,.693])*(.86+.174*normal[:,1]+.12*sky)[:,None]
        bounced=np.array([.159,.120,.081])*clamp(-normal[:,1]*.77+.12)[:,None]
        sunlight=np.array([1.067,.878,.651])*(ndotl*s)[:,None]
        radiance=base*(ambient+bounced+sunlight)*engine[:,None]
        spec=ndoth**(2./np.maximum(.02,rough**4))
        reflect=(.018+.063*metal+.046*(1.-rough))
        radiance+=np.array([1.0,.85,.631])*((.64+.36*s)*spec*reflect*(1.38+metal))[:,None]
        radiance+=np.array([.618,.732,.818])*(rim*reflect*ao)[:,None]
        col[mask]=radiance+glow
    path=ROOT/'lab'/(tag+'.png')
    Image.fromarray((clamp(out)*255).astype(np.uint8)).save(path)
    print(path.name,flush=True)

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('-m','--model',type=int,default=0)
    parser.add_argument('-l','--lod',type=int,default=0)
    parser.add_argument('-t','--team',type=int,default=0)
    parser.add_argument('-v','--view',default='nose')
    parser.add_argument('--width',type=int,default=1480)
    parser.add_argument('--tag',default='preview')
    parser.add_argument('--coated',action='store_true')
    options=parser.parse_args()
    head=options.model
    presets={
    'nose':((7.7,4.41,-10.3),(0,1.36,-.63),23.5,(.53,.84,-.489),-.039),
    'mantlet':((3.37,3.16,-4.53),(0,2.37,-.94),27.,(-.353,.64,-.687),.217),
    'side':((4.73,2.67,.22),(0,2.32,.023),25.,(.571,.641,-.391),.074),
    'deck':((1.51,4.47,4.41),(0,1.959,1.38),36.,(-.32,.71,.57),.22),
    'chase':((4.52,5.53,8.61),(0,1.36,.071),26.,(-.53,.81,.66),-.17),
    'left':((-10.61,3.9,-4.73),(0,1.37,-.579),25.,(-.33,.76,-.619),.28),
    'profile':((10.8,1.65,.54),(0,1.51,-.712),26.,(.638,.616,-.592),0.),
    'front':((.61,2.90,-10.14),(0,1.44,-.64),22.5,(-.463,.846,-.671),.045),
    'rear':((-1.977,3.28,8.21),(0,1.361,.772),28.,(.534,.616,.85),-.375),
    'top':((4.63,9.09,5.6),(0,1.43,.304),28.,(-.654,.793,.858),.14),
    'low':((-6.97,1.127,6.185),(0,1.285,.622),28.,(-.386,.652,.799),-1.21),
    'detail':((4.38,1.16,-3.02),(1.237,.83,-1.462),33.,(.562,.604,-.991),.51)}
    for vname in options.view.split(','):
        eye,target,fov,ld,turn=presets[vname]
        render(head,eye,target,options.width,round(options.width*.57),options.team,options.lod,turn,shadow_dir=ld,fov=fov,tag=options.tag+'_'+vname)

