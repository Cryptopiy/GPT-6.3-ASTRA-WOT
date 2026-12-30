"""Paint damp autumn fields, floodplain mud, the cloud dome and microrelief."""
from palette import *
import math
import random

def terrain():
    survey=np.load(HERE/'survey.npz')
    h=survey['h']
    z,x=np.mgrid[-640:641,-640:641].astype('f')
    d=survey['roads']
    bank=survey['bank']
    hi=survey['high']
    mid=survey['mid']
    low=survey['low']
    chip=survey['rough']
    # The texture carries the exact survey elevation in R and G. B and A
    # store smoothed slopes for the common vertex displacement shader.
    tangent_z,tangent_x=np.gradient(ndi.gaussian_filter(h,.64))
    topo=np.rint((h+8.)*900).astype('u2')
    save('contours',np.dstack((topo>>8,topo&255,127.5-90*tangent_x,127.5-90*tangent_z)))
    del topo
    ao=np.ones_like(x)
    ground=np.ones_like(x)
    forest=np.zeros_like(x)
    lee=np.ones_like(x)
    for k,a,b,y,w,depth,t,p,sd,aux in survey['props']:
        if k in (9,10,11,18,19,20,21,22):continue
        i,j=int(a+640),int(b+640)
        n=int(max(w,depth,t)+15)
        sl=np.s_[max(0,j-n):j+n+1,max(0,i-n):i+n+1]
        u,v=x[sl]-a,z[sl]-b
        c,s=math.cos(p),math.sin(p)
        if 12<=k<=16:
            scale=t*(.32 if k in (12,15) else (.6 if k==16 else .23))
            g=np.exp(-(u*u+v*v)/max(.6,scale*scale))
            dark=np.exp(-((u-t*.36)**2+(v-t*.22)**2)/max(1,scale*scale*1.95))
            ao[sl]*=1-.25*g
            ground[sl]*=1-.58*g
            forest[sl]+=g
            lee[sl]*=1-dark*.27
        else:
            dist=np.hypot(np.maximum(0,np.abs(u*c-v*s)-w),np.maximum(0,np.abs(u*s+v*c)-depth))
            ao[sl]*=1-.43*np.exp(-dist/1.05)
            ground[sl]*=smooth((dist-.16)/2.2)
            if t>4:
                for f in [.2,.5,.8]:
                    uu,vv=u-t*.99*f,v-t*.62*f
                    g=np.hypot(np.maximum(0,np.abs(uu*c-vv*s)-w),np.maximum(0,np.abs(uu*s+vv*c)-depth))
                    lee[sl]*=1-.17*np.exp(-(g/2.5)**2)
    # Irregular cadastral parcels largely follow the smaller roads. The same
    # masks select standing crops in the close-range grass renderer.
    parcels=Image.new('L',(1281,1281))
    pen=ImageDraw.Draw(parcels)
    def parcel(points,shade):
        pen.polygon([(a+640,b+640) for a,b in points],fill=shade)
    parcel([(-112,97),(-19,112),(-17,142),(-73,146),(-104,171)],189)
    parcel([(-72,158),(-11,157),(-12,194),(-53,194)],159)
    parcel([(14,101),(86,125),(65,169),(16,161)],227)
    parcel([(16,183),(68,183),(87,258),(48,251),(18,236)],219)
    parcel([(42,279),(125,293),(170,358),(21,337)],141)
    parcel([(-95,256),(-33,264),(-17,355),(-127,345)],233)
    parcel([(-231,114),(-189,96),(-153,173),(-211,166)],152)
    parcel([(-276,163),(-226,165),(-218,251),(-289,240)],201)
    parcel([(-292,305),(-165,287),(-153,382),(-270,365)],181)
    parcel([(-472,103),(-419,136),(-439,224),(-490,245)],147)
    parcel([(101,129),(189,121),(178,171),(142,176)],211)
    parcel([(138,239),(211,240),(250,297),(224,309),(154,282)],226)
    parcel([(279,77),(423,76),(428,132),(276,130)],160)
    parcel([(464,166),(563,183),(538,321),(460,318)],191)
    parcel([(-302,-213),(-274,-220),(-236,-116),(-283,-117)],153)
    parcel([(-209,-186),(-134,-193),(-138,-139),(-201,-112)],220)
    parcel([(-168,-105),(-94,-130),(-103,-68),(-189,-96)],210)
    parcel([(86,-111),(142,-128),(152,-69),(102,-76)],202)
    parcel([(166,-200),(260,-216),(260,-168),(179,-146)],218)
    parcel([(175,-131),(226,-143),(223,-96),(166,-83)],191)
    parcel([(239,-148),(285,-148),(276,-106),(238,-98)],150)
    parcel([(-500,-165),(-457,-161),(-441,-105),(-520,-79)],206)
    parcel([(-289,-349),(-177,-301),(-180,-221),(-267,-250)],179)
    parcel([(20,-391),(109,-408),(75,-332),(16,-335)],221)
    parcel([(345,-345),(417,-379),(456,-316),(330,-310)],148)
    for i,(a,b) in enumerate([(-409,370),(-243,398),(-16,427),(230,377),(460,408),(-545,-323),(-368,-395),(279,-388),(472,-474),(-164,-532),(104,-565),(211,532),(-426,514),(-634,282)]):
        parcel([(a-31,b),(a+83,b+14),(a+63,b+100),(a-38,b+79)],142+(i*31)%103)
    crop=ndi.gaussian_filter(np.asarray(parcels,dtype='f')/255,1.7)
    crop=sat(crop+mid*.058+low*.03)
    # Flood meadows, chalky loam, patches of stubble, willow shade.
    wet=sat((4-bank)*.12+.14+.075*mid+.052*chip)
    canopy=sat(ndi.gaussian_filter(forest,3.35)*1.32)
    var=sat(.53+.16*hi+.19*mid+.08*low+.05*chip)
    light=.83+.24*var+.033*low+.033*chip
    rgb=color([103,114,68],light)
    paint(rgb,[145,133,77],sat(.38*var+.18*hi+.11*mid))
    paint(rgb,[85,94,54],sat(.14-.16*hi-.18*low))
    paint(rgb,[91,82,57],canopy*.86)
    paint(rgb,color([176,139,78],light),smooth((crop-.06)*1.55))
    row=0.5+.5*np.sin(3.08*x+.50*z+.17*low+.23*hi)
    rgb*=(1-.07*row*crop+.023*chip)[...,None]
    paint(rgb,[95,86,64],sat(.56-ground+.11*mid))
    paint(rgb,[86,82,61],wet*.64)
    paint(rgb,[108,93,73],smooth((2.8-bank)/5))
    paint(rgb,[76,74,60],smooth((.43-h)*2.8))
    paint(rgb,[80,78,68],(np.abs(tangent_x)+np.abs(tangent_z)-.34)*1.86)
    # Contact wash and animal trails narrow around occupied lots.
    density=sat((.72+.12*mid+.22*low+.11*chip-.12*canopy)*ground)
    density*=smooth((-d+.25+.25*chip+.2*low)/2.2)
    density*=smooth((h+.18)*4)
    density*=1-.51*smooth((crop-.26)*4)
    density*=1-.42*smooth((x-260)/6)*smooth((440-x)/6)*smooth((z-46)/25)*smooth((355-z)/25)
    density*=1-smooth((.63-bank)*.7)
    density*=1-smooth((h-.45)*-7)
    packed=np.dstack([crop,density,wet,sat(lee*.95+.05)])
    save('harvest',packed*255)
    del packed,density,tangent_x,tangent_z,ground,lee,canopy
    # Upsample only the last pass. Roads retain hard ruts inside soft,
    # damp shoulders; the track field is continuous across spline sections.
    def fine(a):
        return ndi.zoom(a,2561/1281,order=1)
    out=np.empty((2561,2561,4),'f')
    for i in range(3):out[...,i]=fine(rgb[...,i])
    terrain=out[...,:3]
    grains=noise(2561,1.0,1745)
    warp=fine(.15*chip+.16*low+.06*mid)+.059*grains
    edge=fine(d)+warp*1.38
    path=smooth((edge+1.22)/1.59)
    offset=fine(survey['track'])+.55*warp
    lane=smooth((fine(survey['grade'].astype('f'))-1.4)*1.2)
    offset=np.abs(offset+lane*.31)
    rut=np.exp(-((offset-1.16)/.34)**2)
    rut+=np.exp(-((offset-3.66)/.35)**2)*lane*.74
    trail=fine(.066*chip+.063*low+.059*mid)+.047*grains
    water=smooth((.44+trail*2.7+rut*.58-.55)*4)*smooth((edge-.2)*1.24)
    road_rgb=color([130,110,85],.96+trail-rut*.25-.12*water)
    paint(road_rgb,[85,84,77],water*.53)
    paint(road_rgb,[127,128,117],fine((survey['grade']==4).astype('f'))*.65)
    paint(terrain,road_rgb,path)
    terrain*=fine(.24+.76*ao)[...,None]
    # 0–.66 encodes the dirt blend. .66–1 encodes wet rut coverage.
    out[...,3]=255*sat(.66*path+.34*water)
    save('field',out)
    raw(terrain).resize((1152,1152),Image.Resampling.LANCZOS).save(HERE/'ground.png')

def sky():
    w,h=3072,1536
    theta=np.linspace(-np.pi,np.pi,w,dtype='f',endpoint=False)
    alt=(.5-(np.arange(h,dtype='f')+.5)/h)[:,None]*np.pi
    up=np.sin(alt)
    east=np.sin(theta)*np.cos(alt)
    north=np.cos(theta)*np.cos(alt)
    sun=(-.75*east+.48*up+.46*north)/math.sqrt(.75**2+.48**2+.46**2)
    sun=sat(sun)
    uv=np.maximum(.07,up+.09)
    # The optical depth of the two decks is different. Break up the
    # wispy high shelf with a warped fractal field of rain clouds.
    def dome(scale,seed):
        plane=fnoise(1536,seed,[(173,.72),(83,.43),(38,.29),(19,.16),(9,.092),(4,.05),(2,.027)])
        return ndi.map_coordinates(plane,[751+scale*north/uv,734+scale*east/uv],mode='grid-wrap',order=1)
    cirrus=dome(164.,182)
    depth=dome(121.,147)+.18*cirrus
    fill=smooth((depth+.71-.94*sun**13)*1.02)
    fill*=smooth((up+.047)*10)
    haze=sat(.12+sun**4*.58)
    sky=color([88,124,156],np.ones((h,w),'f'))
    paint(sky,[166,186,198],smooth((.74-up)*1.4)*.74)
    paint(sky,[213,215,210],sat(.12+cirrus*.33+sun**6*.26))
    # Cool undersides, edges turning to ivory in front of the setting sun.
    tone=sat(.42-.44*depth+.18*cirrus+.18*sun)
    fill_light=color([112,127,143],.86+.21*tone+.074*cirrus)
    paint(fill_light,[208,212,208],tone*.81)
    paint(fill_light,[244,223,184],sat((sun**6)*(.42+tone*.75)))
    paint(sky,fill_light,fill)
    paint(sky,[206,200,183],smooth((.21-up)/.24)*.80)
    paint(sky,[255,233,193],haze*.22+sun**9*.19+sun**35*.43+sun**245*.59)
    paint(sky,[255,251,222],sun**1530*.85)
    paint(sky,[255,255,244],smooth((sun-.999947)*51000))
    paint(sky,[96,99,85],smooth((-up+.01)/.33))
    paint(sky,[64,60,48],smooth((-up-.28)/.68))
    sky+=np.random.default_rng(712).normal(0,.66,sky.shape[:2]).astype('f')[...,None]
    save('clouds',sky)
    raw(sky[:810]).resize((1536,405)).save(HERE/'sky.png')

def micro():
    n=512
    v,u=np.mgrid[0:n,0:n].astype('f')
    maps=[]
    relief=[]
    for k in range(4):
        rng=random.Random(311+k)
        rnd=rng.uniform
        sand=noise(n,1,2+k)
        clay=fnoise(n,11+k,[(64,.11),(28,.07),(11,.08),(4,.09),(2,.083)])
        dark=noise(n,8,37+k)
        height=clay+.08*sand
        shade=sat(.53+.75*clay+.069*sand)
        rgb=color([135,135,132],.58+.78*shade)
        paint(rgb,[83,77,68],sat(-dark-.88)*.46)
        if k==0:
            # Heavy clay, small angular aggregate and flecks of broken rock.
            for octave in range(3):
                pts=noise(n,1,112+octave)
                dist=ndi.distance_transform_edt(pts<(2.12+.44*octave))
                height+=smooth(1-dist/(1.6+octave))*.18
            stones=Image.new('L',(n,n),0)
            pen=ImageDraw.Draw(stones)
            for j in range(820):
                a,b=rnd(0,n),rnd(0,n)
                rad=rnd(1,4.7)
                points=[(a+rad*rnd(.64,1.35)*math.cos(t),b+rad*rnd(.6,1.12)*math.sin(t)) for t in [0,1,2,3,4,5]]
                pen.polygon(points,int(rnd(68,235)))
            chip=ndi.gaussian_filter(np.asarray(stones,dtype='f')/255,.65,mode='wrap')
            height+=chip*.6
            paint(rgb,color([160,150,130],1+chip*.28+.11*sand),sat(chip*1.85))
        elif k in (1,2):
            straw=Image.new('L',(n,n))
            for i in range(5500 if k==1 else 2600):
                a,b=rnd(0,n),rnd(0,n)
                th=rnd(-3.14,3.14) if k==1 or i%3==0 else rnd(-.6,.55)
                ln=rnd(3,17 if k==1 else 27)
                aa,bb=ln*math.sin(th),ln*math.cos(th)
                strokes(straw,[(a,b),(a+aa*.45+rnd(-2,2),b+bb*.48),(a+aa,b+bb)],int(rnd(57,245)),1 if i%4 else 2)
            patch=ndi.gaussian_filter(np.asarray(straw,dtype='f')/255,.41,mode='wrap')
            height+=patch*.53
            paint(rgb,color([161,170,118] if k==1 else [184,166,124],1+patch*.15+.086*sand),patch)
            if k==2:
                ridges=np.sin(u*.136+dark*.21)
                height+=ridges*.68
                rgb*=(1.+.085*ridges)[...,None]
        else:
            # Two scales of skewed wavelets, sampled at different velocities.
            height=fnoise(n,99,[((4,39),.21),((11,53),.47),((19,78),.72),((3,12),.13),((2,4),.039)])
            rgb=color([126,137,142],1.+height*.22)
        maps.append(rgba(rgb,255))
        relief.append(normmap(height,.77+.15*clay-.12*shade,0.,1.72 if k==3 else 1.42))
    layers('loam',maps,4)
    layers('furrows',relief)

if __name__=='__main__':
    import sys
    for label,fn in [('fields',terrain),('sky',sky),('micro',micro)]:
        if len(sys.argv)==1 or label in sys.argv:
            fn()
            print(label,flush=True)
