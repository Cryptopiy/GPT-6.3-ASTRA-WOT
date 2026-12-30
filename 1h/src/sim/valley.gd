extends RefCounted
## Survey of the border valley. All distances are in metres. North is -Z.
const WATER:=-1.25
const BRIDGES:=[-300.,0.,300.]
const LINE:=-315.
const NAMES:=["У мельницы","Разъезд № 17","Каменный лог","Яблоневый сад","Три моста"]
const PLACES:=[Vector2(0,-9),Vector2(0,-286),Vector2(300,-7),Vector2(-300,-11),Vector2(0,267)]
const DESC:=[
	"Узкие улицы и ограды. Обход по гребню.",
	"Вагоны, пакгаузы и открытая насыпь.",
	"Террасы карьера и длинные прострелы.",
	"Дворы ферм и ряды плодовых деревьев.",
	"Каменные мосты и медленный брод."
]
const MARKS:=[
	["Лесопилка",-316,-356],["Разъезд № 17",0,-358],["Северный двор",306,-354],
	["Яблоневый сад",-300,-66],["У мельницы",0,-75],["Каменный лог",300,-66],
	["Пасека",-306,364],["Три моста",0,369],["Коса",316,362]
]

static func river(x:float)->float:
	return 303.+(10.2*sin(x*.027)+5.8*sin(x*.061+.64))*smoothstep(11.,80.,absf(x-roundf(x/300.)*300.))

static func span(x:float)->float:
	return 8.7+1.56*sin(x*.054)+.72*sin(x*.136)

static func east(z:float)->float:
	return 300.+(11.*sin(z*.029)+6.*sin(z*.073))*smoothstep(18.,105.,absf(z-300.))*smoothstep(16.,76.,absf(z+7.))

static func west(z:float)->float:
	return -300.+(9.*sin(z*.018)+7.*cos(z*.064))*smoothstep(18.,105.,absf(z-300.))*smoothstep(15.,78.,absf(z+11.))

static func north(x:float)->float:
	return -286.+(7.6*sin(x*.029)+4.55*cos(x*.057))*smoothstep(45.,99.,absf(x))

static func south(x:float)->float:
	return 343.+5.5*sin(x*.029)+4.2*sin(x*.067)

static func outer_lane(x:float,z:float)->float:
	var road:=minf(absf(x-east(z)),absf(x-west(z)))+.15
	road=minf(road,minf(absf(z-north(x)),absf(z-south(x)))+.22)
	# The meadow road skirts the east pit. The two slash tracks join existing roads.
	var rim:=absf(Vector2(x-309.,z+9.).length()-88.)+.91
	road=minf(road,rim)
	var saw:=absf(z+134.+(x+171.)*.63+4.*sin(x*.056))*.85+maxf(absf(x+201.)-107.,0.)
	var farm:=absf(z-197.+(x+207.)*.35-4.03*sin(x*.076))*.94+maxf(absf(x+198.)-105.,0.)
	var approach:=absf(z-262.-4.*sin(x*.035))+maxf(absf(x)-308.,0.)
	return minf(road,minf(saw,minf(farm,approach))+1.31)

static func topography(x:float,z:float,d:float,old:float,rough:float,track:float)->float:
	var factor:=smoothstep(171.,237.,d)
	if factor==0.:return old
	# Broad rolling shelves. Keep traversable slopes under the gravel roads.
	var hills:=3.1*sin(x*.023+z*.012)+2.33*cos(z*.041-x*.008)+1.93*sin(x*.041-z*.012)
	hills+=5.54*sin(x*.019)*cos(z*.022)+1.44*sin(x*.073)*cos(z*.047)
	hills*=.74+.26*track
	hills+=smoothstep(398.,520.,maxf(absf(x),absf(z)))*(19.+6.*cos(x*.041-z*.023)+4.*sin(z*.048))
	var pit:=(Vector2(x-307.,(z+9.)*1.06)).length()+1.7*sin(z*.078)*cos(x*.077)
	if pit<136.:
		var steps:=-3.1+3.6*smoothstep(42.,58.,pit)+4.1*smoothstep(66.,81.,pit)+2.9*smoothstep(96.,109.,pit)
		hills=lerpf(steps,hills,smoothstep(101.,136.,pit))
	# Broad pads for the station, orchard and river hamlets.
	var orchard:=Vector2((x+300.)*.72,z+9.).length()
	hills=lerpf(.81+.0085*(x+300.)+.39*sin(z*.048),hills,smoothstep(68.,140.,orchard))
	var depot:=maxf(absf(z+291.),absf(x)*.39)
	hills=lerpf(.6+.0035*(z+290.),hills,smoothstep(34.,74.,depot))
	var rail:=absf(z-LINE)
	hills=lerpf(.87,hills,smoothstep(2.4,6.,rail)*.24+smoothstep(4.,40.,rail)*.76)
	var course:=absf(z-river(x))
	if course<90.:
		var bank:=span(x)
		var bed:=WATER-.56+.08*sin(x*.061)+.93*smoothstep(bank-2.4,bank+1.28,course)+1.77*smoothstep(bank+.3,bank+12.,course)
		var axis:=absf(x-roundf(x/300.)*300.)
		if axis<14.:
			var deck:=1.22-.46*smoothstep(8.,23.,absf(z-303.))
			bed=lerpf(deck,bed,smoothstep(5.8,14.,axis))
		hills=lerpf(bed,hills,smoothstep(46.,88.,course))
	var texture:=rough*(.17+.71*track)*smoothstep(2.4,5.,rail)
	if course<29.:texture*=smoothstep(6.,16.,absf(x-roundf(x/300.)*300.))
	return lerpf(old,hills+texture,factor)

static func structures(f)->void:
	# North. A loading platform, brick railway offices and a string of wagons.
	f.add_piece("station",-38,-299,28,7.9,10,0)
	f.add_piece("station",65,-330,28,7.9,10,180)
	f.add_piece("standpipe",34,-301,6.7,16.9,6.7,0)
	for x in [-221,-209,-197,-73,-61,-49,-36,24,36,48,60,72,169,181,193,205,346,358]:
		f.add_piece("wagon",x,LINE,11.38,4.02,3.12,0)
	for x in [-302,-121,-13,111,285]:
		f.add_piece("signal",x,LINE+4.65,.47,6.51,.51,0)
	# East. Two bench levels, a hoist and a crushing plant mark the quarry.
	f.add_piece("derrick",332,-27,10.3,19.1,10,16)
	f.add_piece("bunker",278,15,12.2,9.8,7.42,-9)
	f.add_piece("station",369,-62,28,7.9,10,-47)
	f.add_piece("standpipe",255,-62,6.7,16.9,6.7,-72)
	f.add_piece("bunker",331,-348,12.2,9.8,7.42,-9)
	f.add_piece("station",256,-299,28,7.9,10,2)
	f.add_piece("station",-327,-299,28,7.9,10,-4)
	# West. A fruit press, stables and walled farmyards. South. Raised stone crossings.
	for a in [[-272,-32,0],[-352,24,90],[-326,191,-17],[-351,366,9],[275,357,-3],[-332,-344,8],[-130,242,-4],[139,-273,6]]:
		f.add_piece("barn",a[0],a[1],17.4,7.56,10.6,a[2])
	for a in [[-307,15],[-316,-36],[-27,272],[19,357],[254,339],[-271,348],[-306,-272]]:
		f.add_piece("well",a[0],a[1],2.6,3.7,2.6,10)
	for x in BRIDGES:
		for side in [-1,1]:
			for offset in [-9,0,9]:
				f.add_piece("parapet",x+side*5.31,303.+offset,.64,1.08,8.95,0.)
	# Cottages and outbuildings along the four routes. Preserve long shooting lanes.
	for a in [
		[-67,-270,0,6],[-46,-271,2,2],[-26,-266,1,-8],[22,-270,0,0],[43,-271,3,0],[67,-272,2,12],
		[-30,-335,3,4],[-56,-334,2,6],[25,-341,0,-8],[-145,-295,3,12],[126,-300,0,-10],
		[-269,-308,3,3],[-272,-266,0,17],[-322,-269,1,-4],[-344,-267,3,9],[-351,-331,0,5],
		[352,-267,2,-7],[312,-271,1,8],[266,-268,3,-16],[332,-300,3,4],[268,-337,3,4],
		[278,-161,3,7],[333,-136,0,24],[-328,-147,3,15],[-255,-155,2,5],
		[-365,-25,0,8],[-345,-28,1,-12],[-324,-28,0,5],[-283,8,2,14],[-261,12,0,3],
		[-323,10,1,6],[-262,34,3,12],[-335,38,2,14],[-324,145,2,-11],[-281,194,3,-8],[-211,215,3,-24],
		[185,-28,3,18],[273,-26,3,-6],[324,19,3,3],[350,25,2,-21],[390,-24,3,9],
		[279,116,0,27],[311,176,3,-7],[269,189,3,0],[134,239,2,-18],[206,281,3,9],
		[-31,247,0,-13],[-52,245,1,2],[22,248,2,5],[37,250,0,9],[37,278,3,-3],[-66,274,3,4],
		[-19,325,1,-4],[-45,327,0,5],[25,331,0,-11],[-36,361,3,6],[46,364,2,-7],
		[-325,245,0,3],[-285,276,3,0],[-343,329,2,-3],[-316,357,1,9],[-282,362,3,6],
		[320,273,3,-11],[284,244,1,-5],[320,329,0,9],[284,328,2,0],[327,360,3,-27],
		[-202,32,3,7],[-181,-48,0,-8],[17,-219,3,8],[-38,209,3,4]]:
		var theme:int=a[2]
		f.add_piece("house",a[0],a[1],13.5 if theme==3 else 11.8,4.71 if theme==3 else (6.31 if theme==1 else 5.33),10.3,a[3],theme)
	for a in [
		[-26,-278,19,1.32,-4],[28,-279,23,1.6,1],[85,-300,20,1.6,0],[-82,-303,12,1.3,83],
		[-92,-250,18,1.5,47],[24,-249,17,1.25,-11],[-45,-354,18,1.43,0],[46,-343,18,1.6,90],
		[269,-14,13,1.84,-6],[327,8,24,1.57,3],[317,-32,16,1.37,78],[345,-44,13,1.86,38],
		[242,31,21,1.75,40],[367,15,14,1.51,-18],[294,-266,12,1.38,88],[330,-270,15,1.41,6],
		[-328,-19,27,1.54,2],[-268,-19,23,1.62,1],[-331,-1,20,1.3,3],[-315,21,13,1.51,92],
		[-282,-.5,15,1.3,4],[-258,22,15,1.58,8],[-252,-35,24,1.4,91],[-367,6,16,1.4,5],
		[-326,124,20,1.4,8],[-308,209,24,1.71,74],[-314,-245,12,1.4,-22],
		[27,270,15,1.71,0],[-29,281,23,1.32,3],[59,252,12,1.41,-10],[-60,251,12,1.41,-4],
		[56,331,25,1.36,35],[-57,358,15,1.62,83],[-25,319,15,1.38,-9],[21,361,15,1.1,0],
		[-271,252,19,1.25,-6],[276,276,16,1.59,18],[-323,349,23,1.23,8],[340,327,17,1.21,3]]:
		f.add_piece("wall",a[0],a[1],a[2],a[3],.83,a[4])
	for a in [[-17,-298],[21,-305],[69,-303],[-44,-260],[21,-330],[-21,-324],[-63,-255],
		[284,-28],[316,26],[268,27],[343,-19],[290,-60],[-282,-43],[-275,19],[-334,12],
		[-315,-45],[-346,-15],[28,284],[-18,252],[-19,269],[14,322],[-25,355],[320,-290],
		[309,335],[-264,327],[-327,286],[-320,235],[315,263],[-285,-320],[-274,-279]]:
		f.add_piece("crate",a[0],a[1],4.3,1.67,2.,a[0]%16)
	var rng:=RandomNumberGenerator.new()
	rng.seed=7113
	for a in [[219,-20],[241,-44],[264,-52],[309,-63],[345,-39],[368,-25],[356,17],[335,44],[278,42],[255,16],
		[233,66],[320,87],[367,59],[397,-78],[243,-81],[185,54],[224,-128],[-353,-65],[-201,-202],
		[-243,63],[-223,-85],[-378,142],[73,-230],[-58,-214],[87,226],[-90,185],[113,327],[-128,368],
		[-403,-328],[357,-199],[-201,374],[401,334],[-340,384],[141,-349],[-143,-377],[410,59]]:
		for j in (5 if a[0]>200 and absi(a[1])<95 else 3):
			var p:=Vector2(a[0],a[1])+Vector2(rng.randf_range(-7,7),rng.randf_range(-7,7))
			var w:=rng.randf_range(5.,13.)
			if f.lane(p.x,p.y)<5.15+w*.66 or not f.free_at(p,w*.23):continue
			f.add_piece("rock",p.x,p.y,w,rng.randf_range(2.,5.64),w*.8,rng.randf_range(-54,58))

static func dressing(f,rng:RandomNumberGenerator)->void:
	# Independent wire runs must not connect over half the map.
	for chain in 5:
		var prev:=Vector2.INF
		for j in 15:
			var p:=Vector2.ZERO
			var rot:=0.
			match chain:
				0:p=Vector2(-454.+j*31.,-322.);rot=PI*.5
				1:p=Vector2(21.+j*31.,-322.);rot=PI*.5
				2:p=Vector2(west(-243.+j*34.)-7.1,-243.+j*34.)
				3:p=Vector2(east(-249.+j*33.)+7.9,-249.+j*33.)
				4:p=Vector2(f.road(243.+j*16.)-7.7,243.+j*16.)
			if not f.free_at(p,1.42) or absf(p.y-river(p.x))<17.:continue
			if prev.is_finite() and p.distance_to(prev)<15.:continue
			f.props.register("pole",f.sit(p),Vector3(.325,8.,.325),rot,chain+1)
			prev=p
	for c in PLACES.slice(1):
		for side in [-1,1]:
			var p:Vector2=c+Vector2(side*7.5,side*6.)
			if f.free_at(p,1.3):f.props.register("sign",f.sit(p),Vector3(.25,2.32,.221),-.31*side)
	for line in [[-357.,65.,31,.02],[-395.,132.,36,-.031],[-273.,161.,18,1.55],[-359.,55.,18,-1.535],
			[-288.,-57.,21,.12],[-340.,-79.,18,.13],[88.,-308.,23,.0],[-124.,-323.,19,.0],
			[-145.,-247.,21,-.16],[101.,-258.,25,-.13],[264.,-239.,24,1.451],[232.,-148.,20,.29],[308.,109.,18,.12],
			[-78.,227.,16,.22],[37.,220.,21,-.1],[-163.,376.,23,-.16],[115.,333.,25,.037],
			[222.,369.,15,.18],[-381.,344.,17,.033],[282.,222.,16,.32],[387.,155.,27,-.35]]:
		for k in line[2]:
			var p:Vector2=Vector2(line[0],line[1])+Vector2.RIGHT.rotated(-line[3])*(k*3.62)
			if f.lane(p.x,p.y)<5.8 or not f.free_at(p,1.89) or rng.randf()<.134:continue
			f.props.register("fence",f.sit(p),Vector3(3.62,1.31,.15),line[3])
	# Regular orchard rows, poplar avenue along the river, birch and pine ridges on approaches.
	for garden in [Vector2(-381,76),Vector2(-283,76),Vector2(-396,-112),Vector2(-264,-131)]:
		for line in 6:
			for j in 8:
				var p:Vector2=garden+Vector2(9.*j+.57*line,10.*line)+Vector2(rng.randf_range(-.86,.86),rng.randf_range(-.83,.83))
				if f.lane(p.x,p.y)>8. and rng.randf()>.086:f._tree(rng,p,3,rng.randf_range(.69,.94))
	for x in range(-473,474,8):
		for side in [-1,1]:
			var p:=Vector2(x+rng.randf_range(-2.,2.),river(x)+side*rng.randf_range(14.,24.))
			if f.lane(p.x,p.y)>9. and rng.randf()>.28:f._tree(rng,p,2 if side==1 else 0,rng.randf_range(.73,1.07))
	# Irregular forest edges depend on the same ground and rail clearance as vehicles.
	var used:={}
	for j in 4200:
		var p:=Vector2(rng.randf_range(-479,479),rng.randf_range(-479,479))
		if p.length()<239. or absf(p.y-LINE)<7. or absf(p.y-river(p.x))<16. or f.lane(p.x,p.y)<8.5:continue
		if p.distance_to(PLACES[2])<88. or p.distance_to(PLACES[3])<137.:continue
		var density:=sin(p.x*.048+.8*sin(p.y*.091))+cos(p.y*.034-p.x*.013)+.58*cos(p.y*.081+p.x*.027)
		if density+rng.randf()*.68<.54 and maxf(absf(p.x),absf(p.y))<418.:continue
		var cell:=Vector2i((p/6.).floor())
		if used.has(cell):continue
		used[cell]=true
		var k:=rng.randi_range(0,3)
		if p.y < -354. and rng.randf()<.61:k=2
		f._tree(rng,p,k,rng.randf_range(.56,1.34))

	local_props(f)

const DETAILS:={
	"fruit":Vector3(1.95,1.05,1.66),"cart":Vector3(2.03,1.45,3.17),"timber":Vector3(2.86,1.08,1.27),
	"gate":Vector3(4.89,1.47,.53),"skip":Vector3(2.56,1.73,1.61),"bags":Vector3(3.43,.941,.579)
}

static func local_props(f)->void:
	# Modest off-road concentrations leave the through traffic and deployment lanes usable.
	var placements:={
		"fruit":[[-291,-21,17],[-283,-20,-6],[-278,-21,9],[-310,5,7],[-318,32,3],[-348,14,-7],
			[-316,62,-8],[-251,68,13],[-272,134,-12],[-353,-11,6],[-319,354,-15],[-332,362,0],[-261,24,-16]],
		"cart":[[-290,-22,77],[-324,26,65],[-365,2,11],[-245,4,24],[-280,71,-12],[-316,66,107],
			[-306,-24,91],[-292,365,-42],[49,279,13],[-151,231,58],[135,-258,4],[-273,-254,59]],
		"timber":[[-42,-306,0],[-54,-307,3],[-61,-294,-7],[49,-306,0],[78,-306,-4],[84,-332,0],
			[-340,-313,90],[-332,-310,-2],[-319,-310,6],[-328,-322,0],[-321,-266,9],[-342,-350,-4],
			[-268,-248,29],[244,-309,0],[273,-298,-6],[-251,21,94],[64,250,-3],[364,-46,31]],
		"gate":[[-8,-307,4],[8,-324,-2],[-107,-309,0],[125,-322,0],[-279,-307,5],[267,-325,2],
			[319,-307,-4],[291,52,6],[308,74,-9],[-9,286,15],[9,320,0],[-309,319,-3],[309,285,4]],
		"skip":[[264,21,-11],[270,23,-7],[276,24,-9],[329,-18,12],[333,-17,13],[339,-16,16],
			[292,-21,35],[281,-47,11],[326,32,64],[259,4,41],[345,-34,50],[365,-45,-23],[323,-335,0]],
		"bags":[[-12,286,5],[10,283,24],[-9,322,-16],[15,320,-11],[-287,285,7],[-312,287,-13],[289,320,3],
			[313,288,-22],[-13,-292,0],[-17,-292,5],[8,-275,-7],[310,5,17],[311,8,82],[-317,1,7]]
	}
	for kind in placements:
		var dims:Vector3=DETAILS[kind]
		var r:=Vector2(dims.x,dims.z).length()*.5
		for t in placements[kind]:
			var p:=Vector2(t[0],t[1])
			if f.lane(p.x,p.y)<3.46+r or not f.free_at(p,r+.21):continue
			if f.surface_normal(p.x,p.y,1.3).y<.975:continue
			var clean:=true
			for id in f.props.near(p,r):
				var item:Dictionary=f.props.all[id]
				if item.origin.distance_to(p)<r+minf(1.85,maxf(item.half.x,item.half.z)):
					clean=false
					break
			if clean:f.props.register(kind,f.sit(p),dims,deg_to_rad(t[2]))
