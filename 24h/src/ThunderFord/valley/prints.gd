extends Node3D

## The same swept shoe contacts drive the ribbons, soil and bent grass.
## Only the render window moves. Contact samples stay on the world grid.
const Workshop = preload("res://valley/workshop.gd")
const Land = preload("res://valley/land.gd")
const S = preload("res://valley/scenery.gd")
const Vehicle = preload("res://forces/vehicle.gd")
const TRAIL := 3680
const WINDOW := 160.0
const SCALE := 4
const INK := int(WINDOW)*SCALE
const BLOCK := 16
const RIPPLES := 48
const SHOE := .16643
const RUNOUT := 6.5

class Pool:
	var mm: MultiMesh
	# GL can cull the first contact for one frame if the visible node
	# spent the previous frame with an empty instance buffer. Re-enable
	# the node only after the first transform and its count are in place.
	var item: MultiMeshInstance3D
	var cursor: int = 0
	var used: int = 0
	var limit: int
	func place(pose: Transform3D, color: Color) -> int:
		var id := cursor
		mm.set_instance_transform(id,pose)
		mm.set_instance_custom_data(id,color)
		cursor=(cursor+1)%limit
		if used<limit:
			used+=1
			mm.visible_instance_count=used
			if used==1:item.show()
		return id
	func clear() -> void:
		used=0
		cursor=0
		mm.visible_instance_count=0
		item.hide()

class Belt:
	var p: Vector2
	var forward: Vector2
	var previous: Vector2
	var phase: float
	var distance := 0.
	var start_fade := .21
	var remaining := 0.
	var last_water: float = -10.
	var last_motion := 0.
	var foam := 0.
	var frame := -1
	var wet := false
	var wide := false
	var wreck: bool = false

class Mark:
	var bounds: Rect2i
	var brush: Image

var center := Vector2.INF
var stamp: ImageTexture
# Conservative bounds in world metres, rebuilt with the moving texture.
# A retired tile may leave empty space inside, never a clipped live mark.
var marked := Rect2i()
var _pressure: Image
var _land: Land
var _belts: Array[Belt]=[]
var _treads: Pool
var _silt: Pool
var _chips: Pool
var _ripples: Pool
var _foam: Array[Dictionary]=[]
var _marks: Array[Mark]=[]
# Blocks index the same finite ring as the visible tread geometry.
var _blocks: Dictionary[Vector2i,Dictionary]={}
var _tiles: Dictionary[Vector2i,Image]={}
var _changed: Dictionary[Vector2i,bool]={}
var _origin := Vector2i.ZERO
var _facade: Dictionary={}
var _random := RandomNumberGenerator.new()
var _dirty := false
var _clock := 0.
var _frame := 0
var _max_step := 0.
var _level := 1

func _patch(n: int, vertical: bool, mat: Material) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for z in range(n+1):
		for x in range(n+1):
			var coord := Vector2(x/float(n),z/float(n))
			var j := vertices.size()
			uv.append(coord)
			vertices.append(Vector3(coord.x-.5,.5-coord.y,0.) if vertical else Vector3(coord.x-.5,0.,coord.y-.5))
			normals.append(Vector3.BACK if vertical else Vector3.UP)
			if x<n and z<n:
				indices.append_array(PackedInt32Array([j,j+1,j+n+1,j+1,j+n+2,j+n+1]))
	var channels := []
	channels.resize(Mesh.ARRAY_MAX)
	channels[Mesh.ARRAY_VERTEX]=vertices
	channels[Mesh.ARRAY_NORMAL]=normals
	channels[Mesh.ARRAY_TEX_UV]=uv
	channels[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,channels)
	mesh.surface_set_material(0,mat)
	return mesh

func _pool(label: String, capacity: int, patch: Mesh) -> Pool:
	var p := Pool.new()
	p.limit=capacity
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=patch
	mm.instance_count=capacity
	mm.visible_instance_count=0
	p.mm=mm
	var item := MultiMeshInstance3D.new()
	item.multimesh=mm
	p.item=item
	item.hide()
	item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.name=label
	add_child(item)
	return p

func setup(data: Land, assets: Workshop, k: int) -> void:
	_land=data
	_level=k
	_pressure=Image.create(INK,INK,false,Image.FORMAT_RGBA8)
	_pressure.fill(Color.BLACK)
	stamp=ImageTexture.create_from_image(_pressure)
	var ink := assets.material(preload("res://valley/imprint.gdshader"),{
		"contours":assets.contour,"residue":assets.residue,"shoe_pitch":SHOE,"runout":RUNOUT
	})
	var crack := assets.material(preload("res://valley/fissure.gdshader"),{"residue":assets.residue})
	_treads=_pool("Cleats",TRAIL,_patch(2,false,ink))
	_silt=_pool("BlastMarks",228,_patch(5,false,ink))
	_chips=_pool("ImpactScars",180,_patch(1,true,crack))
	_ripples=_pool("Wake",RIPPLES,_patch(1,false,ink))
	_marks.resize(TRAIL)
	_foam.resize(RIPPLES)
	_random.seed=473072

func quality(k: int) -> void:
	_level=k

func clear() -> void:
	for pool: Pool in [_treads,_silt,_chips,_ripples]:
		pool.clear()
	_facade.clear()
	_belts.clear()
	_marks.fill(null)
	_blocks.clear()
	_tiles.clear()
	_changed.clear()
	marked=Rect2i()
	_foam.clear()
	_foam.resize(RIPPLES)
	center=Vector2.INF
	_clock=0.
	_frame=0
	_pressure.fill(Color.BLACK)
	stamp.update(_pressure)
	_dirty=false
	_random.seed=473072

func _blend(tile: Image, key: Vector2i, mark: Mark) -> void:
	var region := Rect2i(key*BLOCK,Vector2i(BLOCK,BLOCK))
	var clip := region.intersection(mark.bounds)
	var source := Rect2i(clip.position-mark.bounds.position,clip.size)
	tile.blend_rect(mark.brush,source,clip.position-region.position)

func _index(slot: int, mark: Mark, insert: bool) -> void:
	var first := Vector2i((Vector2(mark.bounds.position)/BLOCK).floor())
	var last := Vector2i((Vector2(mark.bounds.end-Vector2i.ONE)/BLOCK).floor())
	for y in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var key := Vector2i(x,y)
			if insert:
				if not _blocks.has(key):_blocks[key]={}
				_blocks[key][slot]=mark
				if _tiles.has(key):_blend(_tiles[key],key,mark)
			else:
				_blocks[key].erase(slot)
				if _blocks[key].is_empty():_blocks.erase(key)
				_tiles.erase(key)
			_changed[key]=true

func _press(slot: int, a: Vector2, b: Vector2, width: float) -> void:
	if _marks[slot]!=null:
		_index(slot,_marks[slot],false)
		_marks[slot]=null
	var mid := (a+b)*.5
	if absf(mid.x)<=9.05 and absf(mid.y)<=32.:
		return
	var mark := Mark.new()
	var radius := width*.5
	var pad := Vector2.ONE*(radius+.14)
	var lo := Vector2i(((a.min(b)-pad)*SCALE).floor())
	var hi := Vector2i(((a.max(b)+pad)*SCALE).ceil())
	mark.bounds=Rect2i(lo,hi-lo)
	mark.brush=Image.create(hi.x-lo.x,hi.y-lo.y,false,Image.FORMAT_RGBA8)
	var dir := (b-a).normalized()
	for y in range(lo.y,hi.y):
		for x in range(lo.x,hi.x):
			var p := (Vector2(x,y)+Vector2(.5,.5))/SCALE
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))
			var force := 1.-smoothstep(radius-.105,radius+.14,d)
			if force>0. and not _land.wet(p):
				# R is pressure, GB the direction of travel, premultiplied upon blending.
				mark.brush.set_pixel(x-lo.x,y-lo.y,Color(1.,.5+.5*dir.x,.5+.5*dir.y,force))
	_marks[slot]=mark
	_index(slot,mark,true)

func _tile(key: Vector2i) -> Image:
	if _tiles.has(key):return _tiles[key]
	# Cache world-aligned squares so a camera shift copies their pixels
	# without replaying thousands of contacts in one frame.
	var tile := Image.create(BLOCK,BLOCK,false,Image.FORMAT_RGBA8)
	tile.fill(Color.BLACK)
	var block := _blocks[key]
	for id in block:
		_blend(tile,key,block[id])
	_tiles[key]=tile
	return tile

func _flush() -> void:
	# Retiring a slot must not erase another track crossing the same square.
	var all := Rect2i(0,0,BLOCK,BLOCK)
	for key in _changed:
		var at := key*BLOCK-_origin
		if at.x<0 or at.y<0 or at.x>=INK or at.y>=INK:continue
		if _blocks.has(key):
			_pressure.blit_rect(_tile(key),all,at)
			var square := Rect2i(key*(BLOCK/SCALE),Vector2i.ONE*(BLOCK/SCALE))
			marked=marked.merge(square) if marked.has_area() else square
		else:
			_pressure.fill_rect(Rect2i(at,all.size),Color.BLACK)
		_dirty=true
	_changed.clear()
	if _blocks.is_empty():marked=Rect2i()
	if _dirty:
		stamp.update(_pressure)
		_dirty=false

func _recenter(eye: Vector3) -> void:
	var position2 := Vector2(eye.x,eye.z)
	# Even the 66 m stubble range stays inside the 80 m half-window.
	if absf(position2.x-center.x)<12. and absf(position2.y-center.y)<12.:
		return
	center=position2.snapped(Vector2(8.,8.))
	_origin=Vector2i(center*SCALE)-Vector2i(INK/2,INK/2)
	marked=Rect2i()
	if _blocks.is_empty():return
	_pressure.fill(Color.BLACK)
	for key in _blocks:_changed[key]=true
	_dirty=true

func _ground(pool: Pool, at: Vector3, scale: Vector2, angle: float, kind: int, tone: float, opacity: float) -> int:
	var basis0 := Basis(Vector3.UP,angle).scaled_local(Vector3(scale.x,1.,scale.y))
	return pool.place(Transform3D(basis0,at),Color(kind,tone,opacity,1.))

func _ring(p: Vector3, amount: float, active: bool, opacity: float=.73) -> void:
	var id := _ground(_ripples,p,Vector2(.34,.34),0.,6,1.,1.)
	_foam[id]={"time":_clock,"p":p,"power":amount,"life":1.52 if active else 2.21,
		"yaw":_random.randf()*TAU,"wake":active,"opacity":opacity}

func _water() -> void:
	var active := false
	for j in _ripples.used:
		var record := _foam[j]
		if record.is_empty():continue
		var t := (_clock-float(record.time))/float(record.life)
		if t>=1.:
			_foam[j]={}
			_ripples.mm.set_instance_custom_data(j,Color(6,1,0,1))
			continue
		active=true
		var wake: bool=record.wake
		var scale := (.38+2.51*sqrt(t))*float(record.power)
		var p: Vector3=record.p
		p.x+=t*(.38 if wake else .73)
		var dims := Vector3(.57+.38*scale,1.,1.08+.74*scale) if wake else Vector3(scale,1.,scale*.91)
		var b := Basis(Vector3.UP,float(record.yaw)).scaled_local(dims)
		_ripples.mm.set_instance_transform(j,Transform3D(b,p))
		var alpha := float(record.opacity)*(1.-t)
		if wake:alpha*=smoothstep(0.,.05,t)
		_ripples.mm.set_instance_custom_data(j,Color(6,1.,alpha,0. if wake else 1.))
	if not active:_ripples.clear()

func _dry(belt: Belt, a: Vector2, b: Vector2, u: Vector2, v: Vector2) -> void:
	var step := b-a
	var length0 := step.length()
	if length0<.001:return
	var width := .656 if belt.wide else .60
	var side := Vector2(-u.y,u.x)
	var turn := u.angle_to(v)
	# Each end uses the hull's actual cross-section there, shared by the
	# next segment. If pushed almost sideways, avoid a singular transform.
	if absf(side.cross(step))<length0*.15:
		side=Vector2(step.y,-step.x)/length0
		turn=0.
	elif side.cross(step)<0.:
		side=-side
	var mid := (a+b)*.5
	var loc := Vector3(mid.x,_land.height(mid),mid.y)
	var rail := Vector3(side.x,0.,side.y)*(width+.14)
	var pose := Transform3D(Basis(rail,Vector3.UP,Vector3(step.x,0.,step.y)),loc)
	# A layer-zero ribbon has four free channels. Only feather at the
	# very beginning, never between individual pieces of the ribbon.
	var slot := _treads.place(pose,Color(belt.start_fade,belt.remaining/RUNOUT,belt.distance,turn))
	_press(slot,a,b,width)
	belt.start_fade=maxf(0.,belt.start_fade-length0)
	belt.distance=fposmod(belt.distance+length0,SHOE*8.)
	belt.remaining=maxf(0.,belt.remaining-length0)

func _wake(belt: Belt, p: Vector2, edge: bool) -> void:
	belt.start_fade=0.
	belt.remaining=RUNOUT
	if belt.foam<.04:return
	if _clock-belt.last_water>=(.055 if edge else [.21,.14,.12][_level]):
		var slot := _ripples.cursor
		_ring(Vector3(p.x,.012,p.y),.57+.47*belt.foam,true,.51*belt.foam)
		var dir := p-belt.p
		if dir.length_squared()<.0001:dir=belt.forward
		_foam[slot].yaw=atan2(dir.x,dir.y)
		belt.last_water=_clock

func _segment(belt: Belt, p: Vector2, forward: Vector2, wet: bool) -> void:
	var a := belt.p
	var u := belt.forward
	if wet!=belt.wet:
		# Split at the simulation's shoreline, even on a long frame or in reverse.
		var low := 0.
		var high := 1.
		for j in 8:
			var t := (low+high)*.5
			if _land.wet(a.lerp(p,t))==belt.wet:low=t
			else:high=t
		var edge := a.lerp(p,(low+high)*.5)
		var axis := u.slerp(forward,(low+high)*.5)
		if wet:
			_dry(belt,a,edge,u,axis)
			_wake(belt,p,true)
		else:
			_wake(belt,a.lerp(p,low),true)
			_dry(belt,edge,p,axis,forward)
	elif wet:
		_wake(belt,p,false)
	else:
		_dry(belt,a,p,u,forward)
	belt.p=p
	belt.forward=forward
	belt.wet=wet

func _trail(id: int, p: Vector2, phase: float, forward: Vector2, wide: bool, visibility: float) -> void:
	while _belts.size()<=id:
		_belts.append(Belt.new())
	var belt := _belts[id]
	var step := p-belt.previous
	var motion := step.length()
	var travel := absf(phase-belt.phase)
	var gap := belt.frame!=_frame-1 or belt.wide!=wide or belt.wreck
	# Compare consecutive samples, independently of the last emitted mark.
	# Missing vehicles and repositions must not draw chords or carry water.
	if gap or motion>_max_step or motion>travel+.62 or travel>_max_step+.45:
		belt=Belt.new()
		_belts[id]=belt
		belt.wide=wide
		belt.p=p
		belt.forward=forward
		belt.wet=_land.wet(p)
		belt.last_motion=_clock
	elif motion>.0001:
		var speed := motion/maxf(.001,_clock-belt.last_motion)
		belt.last_motion=_clock
		belt.foam=visibility*smoothstep(.2,1.4,speed)*(.39+.61*smoothstep(.8,9.,speed))
	else:
		belt.foam=0.
	belt.previous=p
	belt.phase=phase
	belt.frame=_frame
	var dst := p.distance_to(belt.p)
	if dst<.001:
		# When pivoting around a stopped belt, keep its heading up to date.
		belt.forward=forward
		return
	var turn := belt.forward.angle_to(forward)
	var wet := _land.wet(p)
	# A leading shoe can cross the bank while its axle is still dry. Use a
	# quiet expanding ring here, leaving the tread and wet runout untouched.
	if not wet and not belt.wet and belt.foam>.1 and _clock-belt.last_water>.48:
		var tip := p+forward*(2.79*signf(step.dot(forward)))
		if _land.wet(tip):
			_ring(Vector3(tip.x,.012,tip.y),.65+.53*belt.foam,false,.32*belt.foam)
			belt.last_water=_clock
	# A repeated pose can finish a dry ribbon, but must never stamp new foam.
	if dst<.52 and absf(turn)<.19 and wet==belt.wet and (wet or motion>.0001 or dst<.035):
		return
	var pieces := maxi(ceili(dst/.84),ceili(absf(turn)/.21))
	var start := belt.p
	var u := belt.forward
	var offset := Vehicle.HALF_GAUGE*(-1. if id%2==0 else 1.)
	# Interpolate the axle, then rotate its two contacts. A pivot sweeps
	# arcs of opposite sign instead of cutting across the middle of the tank.
	for i in range(1,pieces):
		var t := float(i)/pieces
		var axis := u.rotated(turn*t)
		var bend := axis-u.lerp(forward,t)
		var q := start.lerp(p,t)+Vector2(-bend.y,bend.x)*offset
		_segment(belt,q,axis,_land.wet(q))
	_segment(belt,p,forward,wet)

func _vehicle(s: Dictionary, eye: Vector3, dt: float) -> void:
	var id: int=s.id
	if id<0 or not s.get("active",true):return
	var pose: Transform3D=s.pose
	var c := Vector2(pose.origin.x,pose.origin.z)
	var lateral := Vector2(pose.basis.x.x,pose.basis.x.z)
	var forward := Vector2(lateral.y,-lateral.x).normalized()
	var wide: bool=s.type==1
	var phases: Vector2=s.belts
	if not s.live:
		while _belts.size()<=id*2+1:
			_belts.append(Belt.new())
		if not _belts[id*2].wreck:
			_belts[id*2].wreck=true
			_belts[id*2+1].wreck=true
			_ground(_silt,pose.origin,Vector2(7.7,9.1),float(s.yaw),2,1.,.94)
		return
	var visibility := 0.
	# Test the centre support too when a track overhangs the bridge deck.
	if dt>0. and dt<=.4 and pose.origin.y<2.4 and _land.height(c)<2.4:
		var depth := maxf(float(s.get("depth",0.0)),-pose.origin.y)
		visibility=(1.-smoothstep(139.,172.,pose.origin.distance_to(eye)))*(1.-smoothstep(1.28,2.58,depth))
	_trail(id*2,c-lateral*Vehicle.HALF_GAUGE,phases.x,forward,wide,visibility)
	_trail(id*2+1,c+lateral*Vehicle.HALF_GAUGE,phases.y,forward,wide,visibility)

func _scar(p: Vector3, normal: Vector3, id: int, kind: int, size: float) -> void:
	var horizontal := (Vector3.UP if absf(normal.y)<.92 else Vector3.RIGHT).cross(normal).normalized()
	var vertical := normal.cross(horizontal)
	var pose := Transform3D(Basis(horizontal*size,vertical*size,normal),p+normal*.061)
	var slot := _chips.place(pose,Color(kind,1.,.97,1.))
	_facade[slot]=id

func _pane(q: S, key: int) -> void:
	var face := key/10000
	var floor_no := (key%10000)/100
	var column := key%100
	var gable := face>=2
	var half := q.size.y if gable else q.size.x
	var width := q.size.x if gable else q.size.y
	var count := maxi(roundi(half*2./3.35),2)
	var along := ((column+.5)*2./count-1.)*half
	var lateral := q.v if gable else q.u
	var normal := q.u if gable else q.v
	if face==1 or face==3:normal=-normal
	var rise := 1. if q.kind==S.MILL else q.h/(9.95 if q.h>8.65 else 7.16)
	var point := q.p+lateral*along+normal*(width+.114)
	var origin := Vector3(point.x,q.y+(1.79+floor_no*3.)*rise,point.y)
	var n := Vector3(normal.x,0.,normal.y)
	var basis0 := Basis(Vector3.UP.cross(n)*(1.32*half*2./count/3.35),Vector3.UP*1.61*rise,n)
	var slot := _chips.place(Transform3D(basis0,origin),Color(5,1.,1.,1.))
	_facade[slot]=q.id

func event(e: Dictionary) -> void:
	var p: Vector3=e.p
	match e.op:
		"water":
			_ring(p,1.+.5*float(e.power),false)
		"pit":
			var blast := float(e.power)>1.4
			var d := _random.randf_range(3.32,4.28) if blast else _random.randf_range(1.11,1.83)
			_ground(_silt,p,Vector2(d,d*.91),_random.randf()*TAU,3 if e.mat=="metal" else 1,1.,1.)
		"scar":
			var size := (.96 if float(e.power)>1.4 else .57)*_random.randf_range(.87,1.31)
			_scar(p,e.n,e.id,4 if e.mat=="wood" else 3,size)
		"pane":
			_pane(_land.props[e.id],e.key)
		"break":
			var q := _land.props[e.id]
			if q.kind<=S.LOGS or q.kind==S.WALL:
				_ground(_silt,p,q.size*2.9,q.yaw,8,.94,.94)
			for slot in _facade.keys():
				if _facade[slot]==q.id:
					_chips.mm.set_instance_custom_data(slot,Color(0.,0.,0.,0.))
					_facade.erase(slot)

func tick(dt: float, eye: Vector3, vehicles: Array) -> void:
	_clock+=dt
	_frame+=1
	# The director caps render delta at 67 ms, while physics can advance
	# eight 60 Hz steps in that frame. Still reject implausible phase jumps.
	_max_step=clampf((maxf(dt,8./60.) if dt>=.066 else dt)*20.+.32,.8,3.75)
	_recenter(eye)
	for v: Dictionary in vehicles:
		_vehicle(v,eye,dt)
	_flush()
	if _ripples.used>0:
		_water()
