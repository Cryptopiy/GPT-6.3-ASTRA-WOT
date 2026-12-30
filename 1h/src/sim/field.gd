extends RefCounted
## The same field data drives ground contacts, sights, shells, navigation and the map.
const Gun=preload("res://sim/gunnery.gd")
const Valley=preload("res://sim/valley.gd")
const EDGE:=480.0
const MAP_HALF:=500.
const BIN:=26.
var bounds:Dictionary={}
var serial:=0
const GRID:=5.0
const SCOPE:=96
const SURFACE:=0.0
const POINT:=Vector2(0,-9)
const CAP_RADIUS:=20.0
const Props=preload("res://sim/props.gd")
var props:=Props.new()
var pieces:Array[Dictionary]=[]
var nav:=AStarGrid2D.new()
var _normals:Array=[]
var scenario:=0
# Each field owns its displaced samples. The immutable base matches the baked triangles.
static var base_vertices:=PackedVector3Array()
var soil:Dictionary={}
var scorched:Dictionary={}
var cells:Dictionary={}
var revision:=0
var wrecks:=PackedVector2Array()
var debris:Array[Dictionary]=[]
var obstacles_revision:=0
var changed:Array[Dictionary]=[]
var original_pieces:Array[Dictionary]=[]
var last_trample:=0
var cell_version:Dictionary={}
const DZ:=.5
const PATCH:=1.5
const WORLD_RADIUS:=525.
const TILES:=14
const WIDTH:=701
const MID:=350


func _init(which:=0)->void:
	scenario=which
	if base_vertices.is_empty() and FileAccess.file_exists("res://art/terrain.bin"):
		var f:=FileAccess.open("res://art/terrain.bin",FileAccess.READ)
		f.get_32()
		var offset:=f.get_32()
		f.seek(f.get_position()+offset)
		var count:=f.get_32()
		var raw:=f.get_32()
		var data:=f.get_buffer(f.get_length()-f.get_position()).decompress(raw,FileAccess.COMPRESSION_DEFLATE)
		base_vertices=data.slice(0,12*count).to_vector3_array()
	_build()
	original_pieces=pieces.duplicate()
	_register_scenery()
	_bake_nav()

static func road(z:float)->float:
	var curve:=6.4*sin((z+8)*0.039) + 4.2*sin((z+8)*0.016)
	return curve*smoothstep(21.,75.,absf(z-303.))*smoothstep(29.,83.,absf(z+290.))

static func cross(x:float)->float:
	return -9.0+3.2*sin(x*0.035)

static func lane(x:float,z:float)->float:
	var main:=absf(x-road(z))
	var side:=absf(z-cross(x))
	var spur:=absf(x+93 - 11*sin(0.022*z)) + maxf(-z-173,0.0)
	var bypass:=absf(x-102 - 15*cos(0.017*z)) + maxf(z-261,0.0)
	var inner:=minf(minf(main,side),minf(spur,bypass)+1.2)
	if maxf(absf(x),absf(z))<152.:return inner
	return minf(inner,Valley.outer_lane(x,z))

static func height(x:float,z:float)->float:
	var distance:=maxf(absf(x)*1.02,absf(z+16)*0.95)
	var field_weight:=smoothstep(34.0,120.0,distance)
	var rolling:=2.5*sin(x*0.038+z*0.009)*cos(z*0.036)+1.65*cos(z*0.048+x*0.015)+0.8*sin(x*0.059-z*0.043)
	var ridge:=7.1*exp(-pow((x-62)*0.032,2.0)-pow((z-91)*0.028,2.0))
	ridge+=5.0*exp(-pow((x+57)*0.032,2.0)-pow((z-63)*0.029,2.0))
	ridge+=5.7*exp(-pow((x+51)*0.022,2.0)-pow((z+140)*0.041,2.0))
	var edge:=smoothstep(177.0,340.0,distance)
	var out:=edge*(13.0+8.0*cos(x*0.032+z*0.033)+7.0*sin(z*0.047-x*0.004))
	var rough:=sin(0.35*x+z*0.11)*0.09 + cos(z*0.24-x*0.34)*0.055
	var track:=smoothstep(3,10,lane(x,z))
	var original:=field_weight*(rolling*(0.58+0.42*track)+ridge)+out+rough*(track+0.1)-0.08*(1.0-track)
	return Valley.topography(x,z,distance,original,rough,track)

static func wet(p:Vector2)->bool:
	return absf(p.y-303.)<35. and absf(p.y-Valley.river(p.x))<=Valley.span(p.x)+3. and base(p.x,p.y)<Valley.WATER

func foundation(p:Vector2)->float:
	var natural:=height(p.x,p.y)
	if maxf(absf(p.x),absf(p.y))<171. or absf(p.y-Valley.river(p.x))<16. or absf(p.y-Valley.LINE)<4.:return natural
	var influence:=0.
	var level:=natural
	for ob in nearby(p):
		if ob.kind in ["rock","signal","wagon","parapet","well"]:continue
		var q:=local(p,ob)
		var gap:=q.distance_to(q.clamp(-ob.foot,ob.foot))
		var factor:=1.-smoothstep(.28,5.9,gap)
		if factor>influence:
			influence=factor
			level=ob.base.y
	return lerpf(natural,level,influence)


static func ground(p:Vector2)->Vector3:
	return Vector3(p.x,height(p.x,p.y),p.y)

static func flat(p:Vector3)->Vector2:
	return Vector2(p.x,p.z)

static func contact(x:float,z:float,size:=1.25)->Vector3:
	var dx:=height(x-size,z)-height(x+size,z)
	var dz:=height(x,z-size)-height(x,z+size)
	return Vector3(dx,2.0*size,dz).normalized()

func add_piece(kind:String,x:float,z:float,w:float,h:float,d:float,angle:=0.0,theme:=0)->void:
	var yaw:=deg_to_rad(angle)
	var basis:=Basis(Vector3.UP,yaw)
	var base:=Vector3(x,height(x,z),z)
	var half:=Vector3(w,h+0.85,d)*0.5
	var pose:=Transform3D(basis,base+Vector3.UP*(h-0.85)*0.5)
	var axis:=Vector2(cos(yaw),-sin(yaw))
	serial+=1
	pieces.append({"serial":serial,"kind":kind,"base":base,"origin":Vector2(x,z),"size":Vector3(w,h,d),"pose":pose,
		"half":half,"axis":axis,"radius":Vector2(w,d).length()*0.5,"theme":theme,"yaw":yaw,
		"top":base.y+h,"foot":Vector2(w,d)*0.5})
	_index(pieces.back())

func _index(ob:Dictionary)->void:
	var bag:Vector2=Vector2.ONE*(ob.radius+6.)
	var a:=Vector2i(((ob.origin-bag)/BIN).floor())
	var b:=Vector2i(((ob.origin+bag)/BIN).floor())
	for j in range(a.y,b.y+1):
		for k in range(a.x,b.x+1):
			var id:=Vector2i(k,j)
			if not bounds.has(id):bounds[id]=[]
			bounds[id].append(ob)

func _reindex()->void:
	bounds.clear()
	for ob in pieces:_index(ob)

func nearby(p:Vector2)->Array:
	return bounds.get(Vector2i((p/BIN).floor()),[])

func corridor(a:Vector2,b:Vector2)->Array:
	if a.distance_squared_to(b)<=139.:return nearby((a+b)*.5)
	var n:=ceili(a.distance_to(b)/11.88)
	var result:={}
	var prev:=Vector2i(9999,9999)
	for j in n:
		var id:=Vector2i((a.lerp(b,(j+.5)/n)/BIN).floor())
		if prev==id:continue
		for ob in bounds.get(id,[]):result[ob.serial]=ob
		prev=id
	return result.values()

func _build()->void:
	# Sheltered streets leave north/south, west and east approaches to one junction.
	for a in [
		[-23,19,12,5.1,10,-8,0],[-39,18,13,7,11,-5,1],[-57,29,14,4.8,10,-18,3],
		[26,18,12,6.8,11,10,2],[46,20,14,4.5,10,16,3],[62,9,11,5.3,10,-8,0],
		[-27,-35,11,7.4,11,6,1],[-43,-33,15,4.6,10,0,2],[-60,-34,10,5.8,10,0,0],
		[20,-38,12,5.1,11,8,3],[39,-31,12,6.9,12,0,0],[56,-33,14,5.5,10,0,2],
		[-28,-62,10,5.2,12,11,2],[14,-65,10,6.3,13,-4,1],[36,-56,12,4.3,9,18,3],
		[-67,116,16,5.8,12,-25,3],[82,61,17,5.6,12,28,3],[116,-38,15,4.3,11,18,0],
		[-130,27,12,6,9,0,2],[-156,27,19,4.5,12,-12,3],[145,154,13,5,14,6,3],
		[-122,-134,13,4.9,12,21,3],[102,-126,11,6,14,-21,2]]:
		add_piece("house",a[0],a[1],a[2],a[3],a[4],a[5],a[6])
	add_piece("tower",-54,-54,8,16,8,5,0)
	add_piece("nave",-54,-67,12,7.4,18,5,1)
	add_piece("mill",67,98,8,12,8,18,1)
	for a in [[-37,7,19,1.5,-5],[32,7,20,1.7,4],[50,5,9,1.2,4],
		[13,36,13,1.5,91],[-14,34,12,1.65,85],[-32,-22,16,1.7,4],
		[31,-20,19,1.25,0],[64,-49,17,1.45,84],[-60,-48,21,1.8,90],
		[6,-81,13,1.6,-9],[-30,80,15,1.65,18],[28,116,16,1.5,-17],
		[-38,134,21,1.8,9],[61,125,12,1.6,29],[-89,-53,16,1.5,26],
		[-130,-22,24,1.65,4],[85,-86,18,1.75,-11],[-102,82,14,1.55,9]]:
		add_piece("wall",a[0],a[1],a[2],a[3],0.83,a[4])
	for a in [[-19,122,6,2.75],[-28,116,4,1.83],[26,81,7,2.8],
		[20,77,4,2.2],[-16,48,6,2.56],[45,49,8,3.3],[-67,47,10,3.1],
		[82,12,7,2.9],[-109,135,10,2.2],[107,97,10,3.4],[-98,-102,11,3.7],
		[30,-108,8,2.8],[-33,-99,9,3.7],[-24,-106,6,2.1],[-109,7,7,3.1],
		[-153,113,9,4.5],[162,-91,12,3.8],[22,168,10,2.9],[-70,174,15,5.2],
		[122,-94,9,3.7],[-18,-174,12,3.8],[165,45,14,4.9]]:
		add_piece("rock",a[0],a[1],a[2],a[3],a[2]*0.76,fmod(a[0]*13.0,80))
	for a in [[-20,18+14,5,1.8],[43,-12,3.5,1.45],[-15,-28,4,1.6],
		[13,-22,3.5,1.4],[-45,29,5,1.8],[17,64,4,1.6],[-62,129,5,1.65]]:
		add_piece("crate",a[0],a[1],a[2],a[3],2.0,-5.5)

	Valley.structures(self)

static func local(p:Vector2,ob:Dictionary)->Vector2:
	var delta:Vector2=p-ob.origin
	var ax:Vector2=ob.axis
	return Vector2(delta.dot(ax),ax.cross(delta))

func free_at(p:Vector2,r:float)->bool:
	if maxf(absf(p.x),absf(p.y))>EDGE:return false
	for center in wrecks:
		if center.distance_squared_to(p)<pow(2.15+r,2.):return false
	for ob in (nearby(p) if r<=6. else pieces):
		if ob.origin.distance_squared_to(p)>pow(ob.radius+r,2):continue
		var q:=local(p,ob)
		var f:Vector2=ob.foot
		if q.distance_squared_to(q.clamp(-f,f))<r*r:return false
	return true

func resolve(p:Vector2,r:float)->Vector2:
	var edge:=Vector2.ONE*(EDGE-r)
	p=p.clamp(-edge,edge)
	for ob in (nearby(p) if r<=6. else pieces):
		if ob.origin.distance_squared_to(p)>pow(ob.radius+r,2):continue
		var q:=local(p,ob)
		var f:Vector2=ob.foot
		var v:=q-q.clamp(-f,f)
		if v.length_squared()>=r*r:continue
		if v.length_squared()<0.00001:
			v=Vector2.RIGHT if f.x-absf(q.x)<f.y-absf(q.y) else Vector2.DOWN
			v*=signf(q.dot(v)) if not is_zero_approx(q.dot(v)) else 1.0
			v*=(r+(f-q.abs()).dot(v.abs()))
		else:
			v=v.normalized()*(r-v.length())
		var axis:Vector2=ob.axis
		p+=axis*v.x+Vector2(-axis.y,axis.x)*v.y
	return p

func _bake_nav()->void:
	nav.region=Rect2i(-SCOPE,-SCOPE,2*SCOPE+1,2*SCOPE+1)
	nav.cell_size=Vector2.ONE*GRID
	nav.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.default_compute_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	nav.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	nav.update()
	for x in range(-SCOPE,SCOPE+1):
		for z in range(-SCOPE,SCOPE+1):
			var id:=Vector2i(x,z)
			var p:=Vector2(id)*GRID
			if not free_at(p,3.75):
				nav.set_point_solid(id)
			elif wet(p):
				nav.set_point_weight_scale(id,2.62)
			elif lane(p.x,p.y)>5.0:
				nav.set_point_weight_scale(id,1.18)

func nav_node(p:Vector2)->Vector2i:
	var id:=Vector2i((p/GRID).round())
	if nav.is_in_boundsv(id) and not nav.is_point_solid(id):return id
	var best:=Vector2i.ZERO
	var dist:=INF
	for x in range(id.x-5,id.x+6):
		for z in range(id.y-5,id.y+6):
			var test:=Vector2i(x,z)
			if not nav.is_in_boundsv(test) or nav.is_point_solid(test):continue
			var d:=p.distance_squared_to(Vector2(test)*GRID)
			if d<dist:
				dist=d
				best=test
	return best

func route(start:Vector2,goal:Vector2)->PackedVector2Array:
	var path:=nav.get_point_path(nav_node(start),nav_node(goal))
	if path.size()<=1 and free_at(goal,2.5):path.append(goal)
	return path

func trace(a:Vector3,b:Vector3,detail:=false)->Dictionary:
	var hit:Dictionary={}
	var mid:=flat((a+b)*0.5)
	var radius:=flat(a-b).length()*0.5
	for ob in corridor(flat(a),flat(b)):
		if ob.top<minf(a.y,b.y) or ob.origin.distance_squared_to(mid)>pow(radius+ob.radius,2.0):continue
		if radius>6.0:
			var q:=Geometry2D.get_closest_point_to_segment(ob.origin,flat(a),flat(b))
			if q.distance_squared_to(ob.origin)>ob.radius*ob.radius:continue
		var before:float=hit.get("t",Gun.MISS)
		Gun.test_box(a,b,ob.pose,ob.half,Gun.Zone.WALL,hit)
		if hit.get("t",Gun.MISS)<before:hit.obstacle=ob
	if detail:props.trace(a,b,hit)
	var end:float=minf(1.0,hit.get("t",1.0))
	var steps:=maxi(1,ceili(a.distance_to(b)*end/((.48 if not soil.is_empty() else .94) if detail else (2.1 if not soil.is_empty() else 3.8))))
	for i in range(1,steps+1):
		var t:=float(i)*end/steps
		var p:=a.lerp(b,t)
		if p.y>surface(p.x,p.z):continue
		if detail:
			var prev:=float(i-1)*end/steps
			for j in 6:
				var m:=(prev+t)*0.5
				var v:=a.lerp(b,m)
				if v.y>surface(v.x,v.z):prev=m
				else:t=m
			p=a.lerp(b,t)
		return {"t":t,"zone":Gun.Zone.GROUND,"point":p,"normal":surface_normal(p.x,p.z,.26)}
	return hit


func block_wreck(at:Vector2)->void:
	# The solid hull is handled by Tank.travel. Reserve extra turning space for pathfinding.
	if wrecks.has(at):return
	wrecks.append(at)
	_nav_area(at,8.)

func clear_battle()->void:
	props.reset()
	var old_wrecks:=wrecks.duplicate()
	wrecks.clear()
	var former_holes:=changed.duplicate()
	soil.clear()
	scorched.clear()
	cells.clear()
	cell_version.clear()
	debris.clear()
	changed.clear()
	revision+=1
	if obstacles_revision:
		pieces=original_pieces.duplicate()
		_reindex()
		_bake_nav()
		obstacles_revision=0
	else:
		for at in old_wrecks:_nav_area(at,8.)
		for hole in former_holes:_nav_area(hole.origin,hole.extent+GRID)

static func _tri(a:float,b:float,c:float,d:float,x:float,z:float)->float:
	return a+(b-a)*x+(d-b)*z if x>=z else a+(c-a)*z+(d-c)*x

static func base(x:float,z:float)->float:
	if base_vertices.size()!=WIDTH*WIDTH or maxf(absf(x),absf(z))>=WORLD_RADIUS:return height(x,z)
	var x0:=floori(x/PATCH)
	var z0:=floori(z/PATCH)
	var j:=(z0+MID)*WIDTH+x0+MID
	return _tri(base_vertices[j].y,base_vertices[j+1].y,base_vertices[j+WIDTH].y,base_vertices[j+WIDTH+1].y,x/PATCH-x0,z/PATCH-z0)

func delta(x:float,z:float)->float:
	if soil.is_empty():return 0.
	var v:=Vector2i(floori(x/DZ),floori(z/DZ))
	return _tri(soil.get(v,0.),soil.get(v+Vector2i.RIGHT,0.),soil.get(v+Vector2i.DOWN,0.),soil.get(v+Vector2i.ONE,0.),x/DZ-v.x,z/DZ-v.y)

func surface(x:float,z:float)->float:
	return base(x,z)+delta(x,z)

func sit(p:Vector2)->Vector3:
	return Vector3(p.x,surface(p.x,p.y),p.y)

func surface_normal(x:float,z:float,size:=1.1)->Vector3:
	return Vector3(surface(x-size,z)-surface(x+size,z),2.*size,surface(x,z-size)-surface(x,z+size)).normalized()

func disturbed(p:Vector2)->float:
	if scorched.is_empty():return 0.
	return scorched.get(Vector2i((p/DZ).round()),0.)

func crater(p:Vector3,radius:float,depth:float)->void:
	var point:=flat(p)
	if maxf(absf(point.x),absf(point.y))>EDGE+28. or radius<=0. or depth<=0.:return
	var origin:=Vector2i((point/DZ).round())
	var extent:=ceili(radius*1.34/DZ)
	revision+=1
	for i in range(-extent,extent+1):
		for j in range(-extent,extent+1):
			var v:=origin+Vector2i(i,j)
			var at:=Vector2(v)*DZ
			var l:=at.distance_to(point)/radius
			if l>=1.316:continue
			var bowl:float=-depth*pow(maxf(0.,1.-l*l*1.24),1.62)
			var lip:=depth*.172*smoothstep(.64,.96,l)*(1.-smoothstep(.96,1.31,l))
			var grain:=.962+.046*sin(3.14*at.x+4.78*at.y)
			soil[v]=clampf(soil.get(v,0.)+(bowl+lip)*grain,-2.2,.51)
			scorched[v]=maxf(scorched.get(v,0.),(1.-smoothstep(.692,1.32,l))*grain)
	# The perimeter is unchanged. Refining whole triangles keeps patch borders welded.
	var a:=Vector2i(((point-Vector2.ONE*radius*1.34)/PATCH).floor())-Vector2i.ONE
	var b:=Vector2i(((point+Vector2.ONE*radius*1.34)/PATCH).ceil())+Vector2i.ONE
	for z in range(a.y,b.y+1):
		for x in range(a.x,b.x+1):
			var key:=Vector2i(x,z)
			var tile:=Vector2i((Vector2(key)/50.).floor())
			if not cells.has(tile):cells[tile]={}
			cells[tile][key]=true
			cell_version[tile]=revision
	changed.append({"origin":point,"extent":radius*1.4,"revision":revision})
	_nav_area(point,radius+GRID)

func _nav_area(at:Vector2,r:float)->void:
	var k:=Vector2i((at/GRID).round())
	var length:=ceili((r+5.)/GRID)
	for x in range(k.x-length,k.x+length+1):
		for z in range(k.y-length,k.y+length+1):
			var p:=Vector2i(x,z)
			if not nav.is_in_boundsv(p):continue
			var loc:=Vector2(p)*GRID
			nav.set_point_solid(p,not free_at(loc,3.75))
			var weight:=2.62 if wet(loc) else (1.18 if lane(loc.x,loc.y)>5. else 1.)
			nav.set_point_weight_scale(p,weight+maxf(-delta(loc.x,loc.y),0.)*2.4)

func breach(ob:Dictionary,hit:Vector3,wide:bool)->bool:
	if ob.is_empty() or not ob.kind in ["wall","crate"] or not pieces.has(ob):return false
	var loc:Vector2=ob.origin
	var ax:Vector2=ob.axis
	var end:float=ob.foot.x
	var center:=clampf(ax.dot(flat(hit)-loc),-end,end)
	var half:float=3.28 if wide else 1.08
	if ob.kind=="crate":
		half=end
		center=0.
	var left:=maxf(-end,center-half)
	var right:=minf(end,center+half)
	if left+end<1.26:left=-end
	if end-right<1.26:right=end
	pieces.erase(ob)
	_reindex()
	for boundary in [[-end,left],[right,end]]:
		var w:float=boundary[1]-boundary[0]
		if w<.1:continue
		var q:=loc+ax*float(boundary[0]+boundary[1])*.5
		add_piece(ob.kind,q.x,q.y,w,ob.size.y,ob.size.z,rad_to_deg(ob.yaw))
	var p:=sit(loc+ax*((left+right)*.5))
	debris.append({"p":p,"axis":ax,"length":right-left,"yaw":ob.yaw,"crate":ob.kind=="crate"})
	obstacles_revision+=1
	_nav_area(flat(p),ob.radius+3.)
	return true

func ram(at:Vector2,speed:float,heavy:bool)->bool:
	if speed<2.65:return false
	for ob in nearby(at):
		if ob.kind not in ["wall","crate"] or at.distance_squared_to(ob.origin)>pow(ob.radius+1.82,2.):continue
		if ob.kind=="wall" and speed<(6. if heavy else 8.25):continue
		var pt:=local(at,ob)
		if pt.distance_to(pt.clamp(-ob.foot,ob.foot))<=1.8:
			return breach(ob,sit(at),true)
	return false

func _register_scenery()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=919013
	for ob in pieces:
		if ob.kind!="house":continue
		props.windows(ob)
		if ob.theme!=1 and (ob.origin.length()<140. or ob.origin.length()>236.):
			for side in [1.,-1.]:
				var ex:Vector3=ob.base+Basis(Vector3.UP,ob.yaw)*Vector3(side*(ob.size.x*.5+1.65),0,.38)
				if free_at(flat(ex),1.32) and lane(ex.x,ex.z)>4.6:
					ex.y=surface(ex.x,ex.z)
					props.register("shed",ex,Vector3(3.38,2.68,4.25),ob.yaw+(.0 if side==1. else PI))
					break
	for i in 15:
		var z:=231.-i*33.6
		props.register("pole",sit(Vector2(road(z)-7.4,z)),Vector3(.325,8.,.325))
	for t in [[-9,2,.04],[11,-18,.43],[-97,-3,1.48],[99,-17,-1.48],[-4,133,.52]]:
		props.register("sign",sit(Vector2(t[0],t[1])),Vector3(.25,2.32,.221),t[2])
	for line in [[-47.,155.,12,.26],[109.,112.,13,-.36],[-33.,70.,10,-.18],[55.,42.,11,.1],
		[31.,144.,15,PI*.45],[-67.,88.,11,PI*.5],[22.,-112.,17,.31],[-146.,10.,16,-.02],[-44.,-83.,16,.34]]:
		for k in line[2]:
			var p:Vector2=Vector2(line[0],line[1])+Vector2.RIGHT.rotated(-line[3])*(k*3.62)
			if lane(p.x,p.y)<6.78 or rng.randf()<.218:continue
			props.register("fence",sit(p),Vector3(3.62,1.31,.15),line[3])

	for i in 489:
		var a:=rng.randf_range(-PI,PI)
		var p:=Vector2.from_angle(a)*rng.randf_range(106,257)
		if lane(p.x,p.y)<10 or absf(p.x)<42.0:continue
		if rng.randf()+sin(p.x*.059)*.24+cos(p.y*.042)*.23<.335:continue
		_tree(rng,p,rng.randi_range(0,3),rng.randf_range(.56,1.36))
	for row in [[-72,54,-9,9,7],[74,39,8,4,6],[64,-39,3,-10,9],[-42,-56,-11,-1,7],
		[-56,142,3,7,10],[35,173,6,5,9],[55,66,1,14,4],[-121,-28,0,-9,12],[-28,105,-9,3,7]]:
		for j in row[4]:
			var p:=Vector2(row[0]+j*row[2],row[1]+j*row[3])+Vector2(rng.randf_range(-3,3),rng.randf_range(-3,3))
			_tree(rng,p,rng.randi_range(0,3),rng.randf_range(.77,1.19))
	for p in [Vector2(-16,145),Vector2(14,130),Vector2(18,95),Vector2(-14,86),Vector2(-10,39),Vector2(19,43),Vector2(32,2),Vector2(-66,-14),Vector2(77,-16),Vector2(-33,0),Vector2(-26,-5),Vector2(10,-27),Vector2(-19,-14),Vector2(-26,58),Vector2(-40,116)]:
		_tree(rng,p,rng.randi_range(0,2),rng.randf_range(.74,1.21))

	Valley.dressing(self,rng)

func _tree(rng:RandomNumberGenerator,p:Vector2,k:int,scale_factor:float)->void:
	if not free_at(p,1.75) or maxf(absf(p.x),absf(p.y))>EDGE:return
	var h:float=[11.3,8.4,14.2,6.7][k]*scale_factor
	props.register("tree",sit(p),Vector3(h*.062,h*.71,h*.062),rng.randf_range(0,TAU),k,scale_factor)
