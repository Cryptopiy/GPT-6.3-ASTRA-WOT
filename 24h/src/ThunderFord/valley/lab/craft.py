"""Build renderable prototypes and their survey-aligned placement register."""
from fittings import *
from shallows import margin
from scipy.ndimage import map_coordinates

HOUSE,BARN,SHED,CHURCH,GRAIN,MILL,LOGS,WALL,BOULDER,BEAM,FENCE,POLE,OAK_TREE,FIR,POPLAR,APPLE,HAZEL,HAY,BOX,BLOCK,CHIMNEY,CART,DRUM_PROP=range(23)
FARM,SOLID,SMALL,GROVE,CABLE,BRIDGE,RIDGE,TRACK,SCRUB=range(9)
TREE_SIZE={OAK_TREE:(8.62,12),FIR:(5.83,16),POPLAR:(5.38,17),APPLE:(5.24,5.9),HAZEL:(3.42,2.34)}

def tree(m,lod,k,style):
    rng=random.Random(2365+k+style*219)
    r=rng.uniform
    width,h=TREE_SIZE[k]
    impostor={OAK_TREE:8,FIR:9,POPLAR:10,APPLE:11,HAZEL:12}[k]
    if lod==2:
        for j in [0,1]:
            m.card((0,-.16,0),mul(arc(pi*j*.5),width*1.14),(0,h*1.09,0),impostor,.79,.015,1.03)
        return
    if k==HAZEL:
        count=10 if lod==0 else 5
        for j in range(count):
            th=(j+.15)*pi*2/count
            center=mul(arc(th),r(.12,.57))
            v=add(mul(arc(th),r(.37,1.11)),(0,h*r(.81,1.26),0))
            m.card(add(center,(0,-.22,0)),mul(arc(th+pi/2),r(1.69,2.64)),v,7 if j%2 else 3,.65,.084,1.06)
        return
    if k==FIR:
        m.post(0,0,-.49,h*.95,.293,.048,0,7 if lod==0 else 4,closed=False,scale=1.72)
        for j in range(71 if lod==0 else 29):
            f=j/(71 if lod==0 else 29)
            a=2.399*j
            height=h*(.152+f*.795)
            reach=(.41+width*.417*(1-f))*r(.77,1.09)
            center=(0,height,0)
            branch=add(mul(arc(a),reach),mul(UP,r(-.57,.32)))
            if lod==0 and j%3==0:
                m.cyl(center,add(center,mul(branch,.73)),.054,.016,0,4,closed=False)
            side=mul(arc(a+pi*.5),reach*1.43)
            side=add(side,(0,r(-.76,.98),0))
            m.card(center,side,branch,4,r(.51,.9),.071,r(.86,1.13))
            if j%2==0:
                m.card(center,(0,reach*.76,0),branch,4,.7,.055,1.07)
        for j in range(3):
            m.card((0,h*.891,0),mul(arc(j*pi/3),width*.25),mul(UP,h*.14),4,.73,.053,1.01)
        return
    rad={OAK_TREE:.315,POPLAR:.237,APPLE:.172}[k]
    bend=(r(-.33,.34),0,r(-.27,.37))
    last=(0,-.67,0)
    crown=h*(.85 if k==POPLAR else .72)
    for j in range(4 if lod==0 else 2):
        u=j/(4 if lod==0 else 2)
        v=(j+1)/(4 if lod==0 else 2)
        tip=add(mul(UP,crown*v),mul(bend,v+sin(v*5.86)*.27))
        m.cyl(last,tip,rad*(1.16-.893*u),rad*(1.16-.893*v),0,8 if lod==0 else 5,closed=False,scale=1.93)
        last=tip
    if lod==0:
        for j in range(5):
            d=arc(2.399*j)
            m.cyl(mul(UP,.82),add(mul(d,rad*2.47),(0,-.23,0)),rad*.54,rad*.32,0,5,closed=False)
    count=13 if lod==0 else 8
    base=h*(.22 if k==POPLAR else .288)
    kind=({OAK_TREE:1,POPLAR:5,APPLE:6})[k]
    if k==OAK_TREE and style==1:kind=2
    for j in range(count):
        f=j/(count-1)
        a=2.399*j+r(-.35,.35)
        axis=arc(a)
        side=arc(a+pi/2)
        distance=r(.23,.39)*width*(1.-f*f*.81)
        site=add(mul(bend,f),mul(UP,base+f*h*.38))
        split=add(add(site,mul(axis,distance*.59)),mul(UP,h*r(.038,.11)))
        tip=add(add(split,mul(axis,distance*.41)),mul(UP,h*r(.041,.125)))
        if lod==0:
            m.cyl(site,split,rad*.53,rad*.335,0,5,closed=False,scale=1.5)
            m.cyl(split,tip,rad*.334,rad*.113,0,4,closed=False,scale=1.2)
            fork=add(tip,mul(side,width*r(.073,.15)))
            m.cyl(split,fork,rad*.151,rad*.077,0,4,closed=False)
        else:
            m.cyl(site,tip,rad*.42,rad*.103,0,4,closed=False)
        top=(h-tip[1])*.84
        extent=width*r(.301,.492)
        for j2 in range(5 if lod==0 else 3):
            phi=a+j2*2.399
            offset=mul(arc(phi),extent*.14)
            origin=add(lerp3(split,tip,.71 if j2!=0 else .49),offset)
            v=add(mul(arc(phi),extent*r(.183,.477)),mul(UP,min(top*1.61,h*r(.155,.329))))
            if k==POPLAR:v=add(mul(UP,h*r(.131,.264)),mul(arc(phi),extent*.196))
            span=mul(arc(phi+pi*.5),extent)
            shade=.72+r(-.13,.12)+f*.18
            tile=3 if j2==0 and j%3==1 else kind
            m.card(origin,span,v,tile,shade,.067,shade+.245)

def horizon(m,ground,side,ridge_data,woods):
    # Shared vertices with normals derived from the smooth relief, and a
    # broad forest belt between the field boundary and the last blue ridge.
    n=384
    rings=np.array([640,645,657,675,697,723,751,783,816,852,891,932,975,1023,1074,
                    1125,1175,1225,1280,1340,1400,1470,1540,1620,1710,1810,1920,2040,2180,2330,2490],'f')
    rad=rings[:,None]
    frac=np.linspace(-1.,1.,n+1,dtype='f')[None,:]
    u,v=frac*rad,rad*np.ones_like(frac)
    x,z=[(u,-v),(v,u),(-u,v),(-v,-u)][side]
    h0=map_coordinates(ground,[z*640/v+640,x*640/v+640],order=1,mode='nearest')
    def sample(key,dx=0,dz=0):
        return map_coordinates(ridge_data[key],[(z+dz)/4+688,(x+dx)/4+688],order=1,mode='nearest')
    hill=sample(0)
    erosion=sample(1)
    scree=sample(2)
    broad=sample(0,erosion*91+33,erosion*47+149)
    tree=sample(2,115,-222)
    plateau=smooth((v-646)/305)
    folded=smooth((v-872)/583)
    base=58.+.071*(rad-700)+hill*18+erosion*8+scree*2
    ridge=148+.117*(rad-1150)+42*broad+27*hill-30*np.abs(erosion)+11*scree
    ridge+=29*np.sin(x*.0031+z*.0023)+14*np.sin(x*.0083-z*.0038)
    bank=mix(h0,mix(base,ridge,folded),.03+.97*plateau)
    valley=smooth((np.abs(z)-17)/(37+190*plateau))
    bank=mix(-2.,bank,valley)
    bank[0]=h0[0]-.18
    xyz=np.stack((x,bank,z),axis=2)
    normal=np.cross(np.gradient(xyz,axis=1),np.gradient(xyz,axis=0))
    normal*=np.sign(normal[...,1:2])
    normal/=np.linalg.norm(normal,axis=2,keepdims=True)
    normal=ndi.gaussian_filter1d(normal,1.36,axis=1)
    normal/=np.linalg.norm(normal,axis=2,keepdims=True)
    chalk=sat(1.7*(1.-normal[:,:,1])+.55*folded+.15*erosion-.32)
    light=sat((tree+.34*scree)*.39+.43)
    pigment=color([96,98,61],.91+light*.21)
    paint(pigment,[61,76,57],sat(tree*.78+.52))
    paint(pigment,[63,77,69],sat(plateau*.81+.17*erosion))
    paint(pigment,[106,112,107],chalk)
    pigment*=(.91+.082*hill+.06*tree+.08*scree)[...,None]
    pigment=rgba(pigment/255,1.)
    stride=n+1
    m.v.extend(xyz.reshape(-1,3).tolist())
    m.n.extend(normal.reshape(-1,3).tolist())
    m.t.extend([(1.,0.,0.,1.)]*len(m.v))
    m.uv.extend(np.stack((x/47,z/47),axis=2).reshape(-1,2).tolist())
    m.uv2.extend([(0.,0.)]*len(m.v))
    m.c.extend(pigment.reshape(-1,4).tolist())
    for i in range(len(rings)-1):
        for j in range(n):
            b=i*stride+j
            m.ids.extend([b,b+stride,b+1,b+1,b+stride,b+stride+1])
    for j in range(n):
        a,b=m.v[j],m.v[j+1]
        m.poly([a,b,add(b,(0,-8,0)),add(a,(0,-8,0))],0,shade=(.31,.33,.21))
    rng=random.Random(715+side*228)
    for i in range(1263):
        q=rng.uniform(.45,10.4)
        j=rng.uniform(0,n-.01)
        v0=int(q)
        u0=int(j)
        if tree[v0,u0]<-.21 and rng.random()<.86:continue
        row=[]
        for k in (v0,v0+1):
            row.append(lerp3(xyz[k,u0],xyz[k,u0+1],j-u0))
        p=lerp3(row[0],row[1],q-v0)
        if p[1]<.25 or abs(p[2])<33:continue
        ht=rng.uniform(11,23)
        kind=rng.choice([8,9,9,9,10])
        width=ht*(.77 if kind==8 else .52)
        a=side*pi*.5+rng.uniform(-.37,.37)
        woods.card(add(p,(0,-1.9,0)),mul(arc(a),width),(0,ht,0),kind,.57,.0,.86)

def frame(m,shape):
    if shape==0:m.box((0,0,0),(.27,.18,.89),OAK)
    elif shape==1:m.box((0,0,0),(.48,.32,.59),MASONRY)
    elif shape==2:m.box((0,0,0),(.42,.18,.5),IRON)
    elif shape==3:m.post(0,0,-.31,.42,.29,.23,BARK,8,cap=END)
    elif shape==4:
        m.post(0,0,-.56,.81,.17,.124,OAK,6,cap=END)
        m.beam((0,.54,0),(.13,.94,.09),.056,.054,ASH)
    elif shape==5:
        m.box((0,.05,0),(1.68,.41,1.4),MASONRY)
        for j in range(5):
            m.box((.46*cos(j*2.39),.16+.077*j,.51*sin(j*2.39)),(.61,.29,.62),BRICK)
def build():
    survey=np.load(HERE/'survey.npz')
    props=survey['props']
    h=survey['h']
    lib=Library()
    wirelist=[]
    for i,row in enumerate(props):
        k,x,z,y,w,d,t,yaw,seed,aux=row.tolist()
        k,seed,aux=int(k),int(seed),int(aux)
        rand=random.Random(seed)
        u=rand.uniform
        stain=u(.84,1.085)
        pigment=(stain*u(.928,1.045),stain*u(.951,1.037),stain*u(.92,1.073))
        group=SOLID
        mode=0
        fun=()
        count=3
        tag=seed%191
        if k==HOUSE:
            nx,nz=max(2,round(w*2/3.35)),max(2,round(d*2/3.35))
            levels=1+(t>8.65)
            style=(seed//3)%4
            code='house'+str(nx)+str(nz)+str(levels)+str(style)
            fn=house
            fun=(nx,nz,levels,style)
            size=(nx*3.35,7.16 if levels==1 else 9.95,nz*3.35)
            group=FARM
        elif k==BARN or k==SHED:
            small=k==SHED
            style=seed%3
            code=('shed' if small else 'barn')+str(style)
            fn=barn
            fun=(style,small)
            size=(6.5,4.46,4.72) if small else (16.9,8.04,9.72)
            group=FARM if not small else SOLID
        elif k==CHURCH:
            code='belfry'
            fn=belfry
            group=FARM
            size=(12.4,25.2,12.4)
        elif k==GRAIN:
            code='silo'
            fn=silo
            size=(8.6,20.,8.6)
            group=FARM
        elif k==MILL:
            nx,nz=round(w*2/3.35),round(d*2/3.35)
            code='mill'+str(nx)+'x'+str(nz)
            fn=factory
            fun=(nx,nz,t)
            size=(nx*3.35,t,nz*3.35)
            group=FARM
        elif k==CHIMNEY:
            code,fn,size='stack',stack,(4.2,35.,4.2)
            group=FARM
        elif k==LOGS:code,fn,size='logs',logs,(8.4,2.9,4.21)
        elif k==WALL:code,fn,size='wall',wall,(6.8,1.45,.55)
        elif k==BOULDER:
            code,fn,size='rock'+str(seed%4),rock,(4.1,2.53,4.1)
            fun=(seed%4,)
        elif k==BEAM:
            lib.place((-1,-1,-1),BRIDGE,(x,y,z))
            continue
        elif k==FENCE:
            code,fn,size='fence'+str(aux),fence,(4.2,1.58 if aux else 1.23,.16)
            fun=(aux,)
            group=SMALL
        elif k==POLE:
            code,fn,size='pole',pole,(.36,7.65,.36)
            if aux>=0:wirelist.append((i,aux))
        elif OAK_TREE<=k<=HAZEL:
            style=seed%3
            if k==HAZEL:style=0
            code='tree'+str(k)+'_'+str(style)
            fn=tree
            fun=(k,style)
            width,height=TREE_SIZE[k]
            size=(height,height,height)
            w=d=t*.5
            mode=1
            group=GROVE if k!=HAZEL else SCRUB
            tone=u(.84,1.082)
            if k==OAK_TREE and style==1:pigment=(tone*1.093,tone*.951,tone*.86)
            elif k==FIR:pigment=(tone*.989,tone*.99,tone*.95)
            else:pigment=(tone*u(.918,1.16),tone*u(.93,1.03),tone*u(.77,.998))
        elif k==HAY:code,fn,size='hay',hay,(3.,2.52,3.)
        elif k==BOX:
            code,fn,size='box',crate,(1.22,1.1,1.02)
            group=SMALL
        elif k==BLOCK:code,fn,size='block',concrete,(1.,1.28,1.)
        elif k==CART:
            code,fn,size='cart',cart,(3.3,1.76,1.8)
            group=SMALL
        elif k==DRUM_PROP:
            code,fn,size='drum',drum,(.76,1.14,.76)
            group=SMALL
        else:raise ValueError(k)
        ids=[]
        for lod in range(3):
            key=f'{code}_{lod}'
            args=fun
            if lod==2 and group==GROVE:key=f'tree{k}_distant'
            if lod==2 and k==HOUSE:
                # Far windows have one dark reveal instead of separate panes.
                key=f'roof_{levels}_{style%2}'
                args=(4,3,levels,style%2)
            if lod==2 and k==BOULDER:key='outcrop'
            if lod==2 and k in (BARN,SHED):key=f'utility_{k}'
            if lod==2 and k in (DRUM_PROP,CART,BOX,BLOCK):key=f'{code}_1'
            ids.append(lib.mesh(key,lambda m:fn(m,lod,*args),mode))
        u=mul((cos(yaw),0,-sin(yaw)),2*w/size[0])
        v=mul(UP,t/size[1])
        normal=mul((sin(yaw),0,cos(yaw)),2*d/size[2])
        if k in (FENCE,WALL,LOGS):
            def endpoint(sign):
                return h[round(z+640-sign*sin(yaw)*w),round(x+640+sign*cos(yaw)*w)]
            u=add(u,(0,(endpoint(1)-endpoint(-1))/size[0],0))
            y=.5*(endpoint(1)+endpoint(-1))
        lib.place(ids,group,(x,y,z),(u,v,normal),pigment,tag)
    # Additional render-only connections have endpoint IDs in their tint.
    for src,end in wirelist:
        _,x,z,y,w,d,t,yaw,seed,aux=props[src].tolist()
        _,x1,z1,y1,w1,d1,t1,yaw1,seed1,aux1=props[end].tolist()
        axis=(x1-x,y1-y,z1-z)
        up=mul(UP,min(1.53,max(.53,length(axis)/39.)))
        lateral=unit(cross(UP,axis))
        ids=[lib.mesh('wire'+str(k),lambda m:wire(m,k)) for k in [0,1]]
        lib.place((*ids,-1),CABLE,(x,y+7.341,z),(lateral,up,axis),(src,end,1))
    lib.place([lib.mesh('crossing'+str(k),lambda m:bridge(m,k)) for k in range(3)],BRIDGE,(0,3.25,0))
    lib.place([lib.mesh('rail'+str(k),lambda m:rail(m,k,h)) for k in [0,1,1]],TRACK,(477,14,-273))
    ridge_data=[noise(1376,94,766),fnoise(1376,517,[(39,.71),(18,.23),(9,.089)]),fnoise(1376,745,[(11,.71),(5,.34),(2,.19)])]
    for side in range(4):
        woods=Mesh()
        hills=lib.mesh('ridgeline'+str(side),lambda m:horizon(m,h,side,ridge_data,woods),2)
        lib.place((hills,hills,hills),RIDGE,(0,0,0))
        border=len(lib.models)
        lib.models.append(('forestline'+str(side),woods,1))
        lib.place((border,border,border),RIDGE,(0,0,0))
    for k in range(6):lib.mesh('debris'+str(k),lambda m:frame(m,k))
    margin(lib,h,survey['roads'])
    lib.save('craft')

if __name__=='__main__':build()
