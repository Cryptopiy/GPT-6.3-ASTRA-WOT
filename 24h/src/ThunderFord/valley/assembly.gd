extends Node3D

## Static instancing by model. Near parts are inserted or removed from a
## compact prefix of each batch. There is no per-tree Node or process loop.
const Workshop = preload("res://valley/workshop.gd")
const Land = preload("res://valley/land.gd")
enum {FARM,SOLID,SMALL,GROVE,CABLE,BRIDGE,RIDGE,TRACK,SCRUB}
const LIMITS := [
	[Vector3(49,131,705),Vector3(30,75,304),Vector3(26,56,125),Vector3(29,81,646),Vector3(44,131,131),Vector3(87,213,1000),Vector3(0,0,4000),Vector3(142,292,415),Vector3(22,56,222)],
	[Vector3(68,162,840),Vector3(46,109,416),Vector3(36,73,146),Vector3(41,119,795),Vector3(71,175,175),Vector3(121,302,1200),Vector3(0,0,4000),Vector3(191,372,487),Vector3(34,83,318)],
	[Vector3(89,212,1050),Vector3(65,132,538),Vector3(46,86,211),Vector3(59,156,885),Vector3(99,208,208),Vector3(169,422,1500),Vector3(0,0,4000),Vector3(254,446,568),Vector3(45,112,343)]
]

class Stamp:
	var group: int
	var detailed: int
	var middle: int
	var simple: int
	var pose: Transform3D
	var color: Color
	var end1: int = -1
	var end2: int = -1
	var p: Vector2
	var fallen: bool = false
	var batch_id := -1
	var slot := -1
	var dirty := false

class Batch:
	var node: MultiMeshInstance3D
	var mesh: MultiMesh
	var writes: int = 0
	var capacity: int = 0
	var indices: PackedInt32Array
	var casts: bool = false
	var count: int = 0

var _land: Land
var _workshop: Workshop
var _level: int=1
var _batches: Array[Batch]=[]
var _stamps: Array[Stamp]=[]
var _last := Vector2.INF
var _facing := Vector2.ZERO
var _scale := 1.
var _stale := true
var _cursor := -1
const SLICE := 780
var _restored: Dictionary={}
var _connections:Dictionary={}
var _pending:Dictionary={}
var previous_draws := 0
var previous_tris := 0
var visible_stamps := 0

func setup(data: Land, materials: Workshop, k: int) -> void:
	_land=data
	_level=k
	_workshop=materials
	var records := materials.placements
	_stamps.resize(records.size()/20)
	_batches.resize(materials.models.size())
	for j in _batches.size():
		_batches[j]=Batch.new()
	for j in _stamps.size():
		var offset := j*20
		var s := Stamp.new()
		_stamps[j]=s
		s.detailed=int(records[offset])
		s.middle=int(records[offset+1])
		s.simple=int(records[offset+2])
		s.group=int(records[offset+3])
		var u := Vector3(records[offset+4],records[offset+5],records[offset+6])
		var v := Vector3(records[offset+7],records[offset+8],records[offset+9])
		var w := Vector3(records[offset+10],records[offset+11],records[offset+12])
		var center := Vector3(records[offset+13],records[offset+14],records[offset+15])
		s.pose=Transform3D(Basis(u,v,w),center)
		s.p=Vector2(center.x,center.z)
		if s.group==CABLE:
			s.end1=int(records[offset+16])
			s.end2=int(records[offset+17])
			for pole in [s.end1,s.end2]:
				if not _connections.has(pole):_connections[pole]=[]
				_connections[pole].append(j)
			s.color=Color.WHITE
		else:
			s.color=Color(records[offset+16],records[offset+17],records[offset+18],records[offset+19])
		if s.detailed<0:
			continue
		for id: int in [s.detailed,s.middle,s.simple]:
			if id<0: continue
			var batch := _batches[id]
			batch.capacity+=1
			if id!=s.simple and s.group!=CABLE and s.group!=RIDGE and s.group!=TRACK:
				batch.casts=true
	for j in _batches.size():
		var batch := _batches[j]
		if batch.capacity==0:
			continue
		var mesh := MultiMesh.new()
		mesh.transform_format=MultiMesh.TRANSFORM_3D
		mesh.use_custom_data=true
		mesh.mesh=materials.models[j]
		mesh.instance_count=batch.capacity
		mesh.visible_instance_count=0
		var instance := MultiMeshInstance3D.new()
		instance.name=materials.names[j]
		instance.multimesh=mesh
		instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if batch.casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		batch.node=instance
		batch.mesh=mesh
		batch.indices.resize(batch.capacity)
		batch.indices.fill(-1)
		batch.count=materials.triangles[j]

func quality(k: int) -> void:
	_level=k
	invalidate()

func invalidate() -> void:
	_stale=true

# A collision changes one prop and, at most, its connected cables.
# Apply those changes on this frame without rebuilding every visible batch.
func changed_prop(id:int)->void:
	_pending[id]=true
	if _connections.has(id):
		for line:int in _connections[id]:_pending[line]=true

func settle(id: int, transform0: Transform3D, tone: Color) -> void:
	var s := _stamps[id]
	if not s.fallen:
		_restored[id]=[s.pose,s.color]
	s.dirty=true
	s.fallen=true
	s.pose=transform0
	s.color=tone
	changed_prop(id)

func restore() -> void:
	for id in _restored:
		var s := _stamps[id]
		s.dirty=true
		s.fallen=false
		s.pose=_restored[id][0]
		s.color=_restored[id][1]
	_restored.clear()
	_pending.clear()
	_stale=true

# Each visible stamp owns a slot. Removing one moves only the last
# member in its batch. Previously a single change could re-upload a row
# of trees and all the buildings after it on the same frame.
func _upload(batch:Batch, slot:int, i:int, stamp:Stamp)->void:
	batch.indices[slot]=i
	batch.mesh.set_instance_transform(slot,stamp.pose)
	batch.mesh.set_instance_custom_data(slot,stamp.color)
	stamp.slot=slot
	stamp.dirty=false

func _place(i:int, stamp:Stamp, id:int)->void:
	if stamp.batch_id==id:
		if id>=0 and stamp.dirty:_upload(_batches[id],stamp.slot,i,stamp)
		return
	if stamp.batch_id>=0:
		var old:=_batches[stamp.batch_id]
		old.writes-=1
		if stamp.slot!=old.writes:
			var swapped:=old.indices[old.writes]
			_upload(old,stamp.slot,swapped,_stamps[swapped])
		old.indices[old.writes]=-1
		visible_stamps-=1
		previous_tris-=old.count
		if old.writes==0:previous_draws-=1
	stamp.batch_id=id
	stamp.slot=-1
	if id<0:return
	var batch:=_batches[id]
	_upload(batch,batch.writes,i,stamp)
	if batch.writes==0:previous_draws+=1
	batch.writes+=1
	visible_stamps+=1
	previous_tris+=batch.count

func refresh(eye: Vector3, forward: Vector3, scale: float) -> void:
	var here:=Vector2(eye.x,eye.z)
	var along:=Vector2(forward.x,forward.z).normalized()
	var delta2:=here.distance_squared_to(_last)
	var facing:=along.dot(_facing)
	var zoom:=absf(_scale-scale)
	# Ordinary motion is amortised. Teleports, cuts, destruction and
	# optics changes are synchronous so no hidden cover is exposed.
	var immediate:=_stale or delta2>400. or facing<.68 or zoom>.13
	if immediate or _cursor<0:
		if not immediate and delta2<22. and facing>.977 and zoom<.07:
			if _pending.is_empty():return
		else:
			_stale=false
			_last=here
			_facing=along
			_scale=scale
			_cursor=0
	var start:=maxi(0,_cursor)
	var stop:=_stamps.size() if immediate else (mini(_stamps.size(),start+SLICE) if _cursor>=0 else 0)
	var ranges:Array=LIMITS[_level]
	var original_count:=_land.props.size()
	var shadow_range:float=[40.,101.,157.][_level]
	var shadow2:=shadow_range*shadow_range
	var pending:=_pending.keys() if not immediate else []
	_pending.clear()
	for offset in range(start,stop+pending.size()):
		var i:int=offset if offset<stop else int(pending[offset-stop])
		if offset>=stop and i>=start and i<stop:continue
		var s:=_stamps[i]
		if s.detailed<0:continue
		if (i<original_count and _land.props[i].down and not s.fallen) or (s.group==CABLE and (_land.props[s.end1].down or _land.props[s.end2].down)):
			if s.batch_id>=0:_place(i,s,-1)
			continue
		var id:=s.simple
		if s.group!=RIDGE:
			var delta:=s.p-_last
			var distance2:=delta.length_squared()
			if distance2>shadow2 and delta.dot(_facing)<-14.0 and s.group!=TRACK and s.group!=BRIDGE and s.group!=CABLE:
				if s.batch_id>=0:_place(i,s,-1)
				continue
			var limits:Vector3=ranges[s.group]
			var dist:=sqrt(distance2)*_scale
			if dist>limits.z:id=-1
			elif dist<limits.x:id=s.detailed
			elif dist<limits.y:id=s.middle
		if id!=s.batch_id or s.dirty:_place(i,s,id)
	_cursor=-1 if stop==0 or stop==_stamps.size() else stop
	for batch in _batches:
		if batch.capacity>0 and batch.mesh.visible_instance_count!=batch.writes:
			batch.mesh.visible_instance_count=batch.writes

func detail_mesh(id: int) -> ArrayMesh:
	return _workshop.models[_stamps[id].detailed]

func middle_mesh(id: int) -> ArrayMesh:
	return _workshop.models[_stamps[id].middle]

func pose(id: int) -> Transform3D:
	return _stamps[id].pose

func tint(id: int) -> Color:
	return _stamps[id].color
