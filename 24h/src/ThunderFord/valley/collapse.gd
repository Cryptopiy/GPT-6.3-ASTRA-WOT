extends Node3D

## Rendering reacts to accepted simulation events only. The short-lived
## rigid motions and debris do not feed back into the deterministic battle.
const S = preload("res://valley/scenery.gd")
const Assembly = preload("res://valley/assembly.gd")
const Workshop = preload("res://valley/workshop.gd")
const Land = preload("res://valley/land.gd")
const Ruins = preload("res://valley/ruins.gd")
var ruins:Ruins
const MOVING := 22
const SPLINTERS := 238
const PERMANENT := 164

class Fragment:
	var p: Vector3
	var v: Vector3
	var axis: Vector3
	var size: Vector3
	var angle: float
	var spin: float
	var age: float
	var life: float
	var kind: int
	var bounced: bool
	var slot: int

class Fall:
	var id: int
	var kind: int
	var age := 0.
	var duration: float
	var axis: Vector3
	var angle: float
	var translation: Vector3
	var dims: Vector3
	var pose: Transform3D
	var color: Color
	var visual: MultiMeshInstance3D

var _land: Land
var _objects: Assembly
var _k := 1
var _rng := RandomNumberGenerator.new()
var _free: Array[MultiMeshInstance3D]=[]
var _in_flight: Array[Fall]=[]
var _jobs: Array[Fragment]=[]
var _chips: Array[MultiMesh]=[]
var _crumbs: Array[MultiMesh]=[]
var _age := PackedInt32Array([0,0,0])
var _last := PackedInt32Array([0,0,0])
var _limits := PackedInt32Array([62,128,216])

func _new(label: String, count: int, model: Mesh, shade: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=model
	mm.instance_count=count
	mm.visible_instance_count=0
	var view := MultiMeshInstance3D.new()
	view.name=label
	view.multimesh=mm
	if not shade:
		view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return view

func setup(world: Land, assembly: Assembly, textures: Workshop, level: int) -> void:
	_land=world
	ruins=Ruins.new()
	add_child(ruins)
	ruins.setup(world,textures.painted)
	_objects=assembly
	_k=level
	for i in MOVING:
		var unit := _new("Fall_%02d"%i,1,null,true)
		unit.visible=false
		_free.append(unit)
	for i in 3:
		var mesh := textures.models[textures.names.find("debris%d"%i)]
		_chips.append(_new("Splinters_%d"%i,SPLINTERS,mesh,false).multimesh)
		mesh=textures.models[textures.names.find("debris%d"%(i+3))]
		_crumbs.append(_new("Remains_%d"%i,PERMANENT,mesh,true).multimesh)
	_rng.seed=291376

func quality(level: int) -> void:
	_k=level

func clear() -> void:
	ruins.clear()
	for f in _in_flight:
		if f.visual!=null:
			f.visual.visible=false
			_free.append(f.visual)
	_in_flight.clear()
	_jobs.clear()
	for i in 3:
		_chips[i].visible_instance_count=0
		_crumbs[i].visible_instance_count=0
		_age[i]=0
		_last[i]=0
	_rng.seed=291376

func _dim(c: Color, factor: float) -> Color:
	return Color(c.r*factor,c.g*factor,c.b*factor,c.a)

func _drop(kind: int, pos: Vector3, scale0: Vector3, yaw: float) -> void:
	var mm := _crumbs[kind]
	var i := _age[kind]%PERMANENT
	mm.set_instance_transform(i,Transform3D(Basis(Vector3.UP,yaw).scaled_local(scale0),pos))
	mm.set_instance_custom_data(i,Color(.84,.81,.77,1.))
	_age[kind]+=1
	mm.visible_instance_count=mini(_age[kind],PERMANENT)

func _scatter(where: Vector3, dir: Vector3, kind: int, intensity: float) -> void:
	var count := roundi((4+_k*3)*intensity)
	for j in count:
		if _jobs.size()>=_limits[_k]:return
		var chip := Fragment.new()
		var random_dir := Vector3(_rng.randf_range(-1.,1.),_rng.randf_range(.17,1.5),_rng.randf_range(-1.,1.))
		chip.kind=kind
		chip.p=where+random_dir*.26
		chip.v=random_dir*_rng.randf_range(1.71,4.72)+dir*_rng.randf_range(.46,4.86)
		chip.axis=Vector3(random_dir.z,_rng.randf_range(-1.,1.),random_dir.x).normalized()
		chip.spin=_rng.randf_range(-7.,7.)
		chip.angle=_rng.randf()*TAU
		chip.age=0.
		chip.life=_rng.randf_range(2.93,5.82)
		var r := _rng.randf_range(.23,.81)*minf(intensity,1.36)
		chip.size=Vector3(r,r*_rng.randf_range(.67,1.08),r*_rng.randf_range(.71,1.94))
		chip.slot=_last[kind]
		chip.bounced=false
		_last[kind]=(_last[kind]+1)%SPLINTERS
		var mm := _chips[kind]
		mm.visible_instance_count=maxi(chip.slot+1,mm.visible_instance_count)
		mm.set_instance_custom_data(chip.slot,Color(.91,.86,.81,1.))
		_jobs.append(chip)

func _chips_step(dt: float) -> void:
	for i in range(_jobs.size()-1,-1,-1):
		var c := _jobs[i]
		c.age+=dt
		if c.age>=c.life:
			_chips[c.kind].set_instance_transform(c.slot,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.001),Vector3(0,-50,0)))
			_jobs.remove_at(i)
			continue
		if c.v.length_squared()>.001:
			c.v.y-=dt*11.37
			c.p+=c.v*dt
			c.angle+=c.spin*dt
			var floor_y := _land.height(Vector2(c.p.x,c.p.z))+.053
			if c.p.y<floor_y:
				c.p.y=floor_y
				if not c.bounced and c.v.y<-.83:
					c.v.y*=-.26
					c.v*=.72
					c.spin*=.7
					c.bounced=true
				else:
					c.v=Vector3.ZERO
		var scale0 := maxf(.005,1.-smoothstep(c.life-.53,c.life,c.age))
		var pose := Transform3D(Basis(c.axis,c.angle).scaled_local(c.size*scale0),c.p)
		_chips[c.kind].set_instance_transform(c.slot,pose)
	if _jobs.is_empty():
		for j in 3:
			_last[j]=0
			_chips[j].visible_instance_count=0

func _tip(f: Fall, t: float) -> Transform3D:
	var k := clampf(t/.84,0.,1.)
	var weight := k*k*(1.58-.58*k)
	if t>.84:weight-=sin((t-.84)*PI/.16)*.033
	var b := Basis(f.axis,f.angle*weight)*f.pose.basis
	b=b.scaled_local(Vector3.ONE.lerp(f.dims,k))
	var center := f.pose.origin+f.translation*weight
	if f.kind==S.DRUM or f.kind==S.BOX or f.kind==S.CART:
		center.y+=sin(k*PI)*.43
	return Transform3D(b,center)

func _finish(f: Fall) -> void:
	if f.visual!=null:
		f.visual.visible=false
		_free.append(f.visual)
	if f.kind!=S.WALL and f.kind!=S.BLOCK:
		_objects.settle(f.id,_tip(f,1.),_dim(f.color,.84))

func event(record: Dictionary, eye: Vector3) -> void:
	var q := _land.props[record.id]
	var p: Vector3=record.p
	var dir2: Vector2=record.dir
	if dir2.length_squared()<.01:
		dir2=q.v
	dir2=dir2.normalized()
	var dir := Vector3(dir2.x,0.,dir2.y)
	var near: bool=eye.distance_squared_to(p)<[78.*78.,117.*117.,169.*169.][_k]
	if q.kind==S.SHED or q.kind==S.BARN or q.kind==S.HOUSE:
		ruins.destroy(q,dir,near,record.get("point",p))
		if near:
			var strike:Vector3=record.get("point",p-dir*minf(q.size.x,q.size.y))
			_scatter(strike+Vector3.UP*.56,dir,1 if q.kind==S.HOUSE else 0,2.1)
			_scatter(p+Vector3.UP*q.h*.71,dir,0,1.4)
		return
	var f := Fall.new()
	f.id=q.id
	f.kind=q.kind
	f.pose=_objects.pose(q.id)
	f.color=_objects.tint(q.id)
	f.duration=.67
	f.angle=1.44
	f.axis=Vector3.UP.cross(dir).normalized()
	f.translation=dir*.33
	f.dims=Vector3(1.,.85,1.)
	var rubble := 0
	var burst := 1.
	match q.kind:
		S.OAK,S.FIR,S.POPLAR,S.APPLE,S.POLE:
			f.duration=clampf(.41+q.h*.052,.61,1.44)
			var tip := q.p+dir2*q.h*.78
			var rise := _land.height(tip)-q.y
			f.angle=clampf(atan2(q.h*.78,rise),1.12,1.95)
			f.translation=Vector3(0.,.082,0.)
			f.dims=Vector3(.62,.89,.62) if q.kind!=S.POLE else Vector3(.85,1.,.85)
			var r := clampf(q.size.x/.295,.44,1.67)
			_drop(0,p,Vector3(r,.79,r),q.yaw)
		S.HAZEL,S.HAY:
			f.duration=.42
			f.dims=Vector3(1.1,.13,1.25)
			f.angle=.064
			f.translation=dir*.73
			burst=.3
		S.WALL,S.BLOCK:
			f.duration=.47
			f.dims=Vector3(.97,.22,.87)
			f.translation=Vector3.DOWN*.23
			f.angle=.25
			rubble=1
			burst=1.67
			for i in 3:
				var at := q.p+q.u*((i-1)*q.size.x*.64)
				_drop(2,Vector3(at.x,_land.height(at),at.y),Vector3(1.35,.68,.58),q.yaw)
		S.LOGS:
			f.angle=.049
			f.duration=.78
			f.dims=Vector3(1.07,.147,1.06)
			f.translation+=Vector3.DOWN*.142
			burst=1.71
		S.FENCE:
			f.duration=.49
			var away := q.v*(1. if dir2.dot(q.v)>=0 else -1.)
			f.axis=Vector3.UP.cross(Vector3(away.x,0.,away.y)).normalized()
			f.angle=1.54
			f.translation=dir*.19+Vector3.UP*.063
			var at := q.p-q.u*q.size.x*.88
			_drop(1,Vector3(at.x,_land.height(at),at.y),Vector3(.51,.39,.55),q.yaw)
		S.DRUM,S.BOX,S.CART:
			f.duration=.77
			f.translation=dir*_rng.randf_range(1.48,2.48)
			var at := q.p+Vector2(f.translation.x,f.translation.z)
			f.translation.y=_land.height(at)-q.y+(.37 if q.kind!=S.CART else .45)
			f.angle=_rng.randf_range(1.31,1.81)
			if q.kind==S.DRUM:
				rubble=2
			else:
				f.dims=Vector3(.64,.51,.64)
				f.translation.y-=.196
	if near:
		_scatter(p+Vector3.UP*minf(.93,q.h*.51),dir,rubble,burst)
	if not near or _free.is_empty():
		_finish(f)
		return
	f.visual=_free.pop_back()
	f.visual.multimesh.mesh=_objects.detail_mesh(q.id) if eye.distance_to(p)<54. else _objects.middle_mesh(q.id)
	f.visual.multimesh.set_instance_transform(0,f.pose)
	f.visual.multimesh.set_instance_custom_data(0,f.color)
	f.visual.multimesh.visible_instance_count=1
	f.visual.visible=true
	_in_flight.append(f)

func tick(dt: float) -> void:
	if dt<=0.:return
	if not ruins._active.is_empty():ruins.step(dt)
	for j in range(_in_flight.size()-1,-1,-1):
		var f := _in_flight[j]
		f.age+=dt
		if f.age>=f.duration:
			_finish(f)
			_in_flight.remove_at(j)
		else:
			f.visual.multimesh.set_instance_transform(0,_tip(f,f.age/f.duration))
	if not _jobs.is_empty():
		_chips_step(dt)
