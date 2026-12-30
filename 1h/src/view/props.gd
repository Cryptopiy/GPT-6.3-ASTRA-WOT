extends Node3D
## Instanced scenery and finite, deterministic debris. The simulation owns all collision flags.
const Geo=preload("res://view/geometry.gd")
const Field=preload("res://sim/field.gd")
var HIDE:=Transform3D(Basis.from_scale(Vector3.ONE*.001),Vector3(0,-17.,0))
var world:Field
var material:ShaderMaterial
var leaves:ShaderMaterial
var batches:Dictionary={}
var links:Dictionary={}
var pools:Dictionary={}
var falling:Array[Dictionary]=[]
var fragments:Array[Dictionary]=[]
var knocked:Dictionary={}
var last_frame:=0
var last_gap:=0
var walls:Dictionary={}
var wires:=ImmediateMesh.new()
var cable:=StandardMaterial3D.new()
var rng:=RandomNumberGenerator.new()
var head:=0.
var broken_wires:=false
var built:=false
var canopies:Array[MultiMeshInstance3D]=[]
func set_quality(high:bool)->void:
	for node in canopies:
		node.visibility_range_end=386. if high else 253.
		node.visibility_range_end_margin=16.

func make(field:Field,stone:ShaderMaterial,canopy:ShaderMaterial)->void:
	world=field
	material=stone
	leaves=canopy
	rng.seed=13795
	for entry in world.props.all:
		var tag:String=entry.kind
		var t:Transform3D=entry.pose
		if tag=="tree":
			var tree:=Transform3D(t.basis.scaled_local(Vector3.ONE*entry.scale),t.origin)
			register(entry.id,"trunk"+str(entry.variant),tree)
			register(entry.id,"crown"+str(entry.variant),tree)
		elif tag=="pane":
			register(entry.id,tag,Transform3D(t.basis.scaled_local(entry.half*2.),entry.box.origin))
		else:register(entry.id,tag,t)
	for batch in batches.values():
		var label:String=batch.label
		var crown:=label.begins_with("crown")
		var node:=Geo.batch(self,Geo.fetch(label),leaves if crown else material,batch.poses,label!="pane",batch.colors)
		node.name="Village_"+label
		if label=="pane":node.visibility_range_end=168.
		elif crown or label.begins_with("trunk"):canopies.append(node)
		elif label in ["fence","sign"] or Field.Valley.DETAILS.has(label):node.visibility_range_end=213.
		else:node.visibility_range_end=394.
		for i in batch.ids.size():
			var key:int=batch.ids[i]
			if not links.has(key):links[key]=[]
			links[key].append({"mesh":node.multimesh,"slot":i,"original":batch.poses[i]})
	batches.clear()
	var cable_node:=MeshInstance3D.new()
	cable_node.mesh=wires
	cable_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cable_node)
	cable.albedo_color=Color("25231d")
	cable.roughness=.95
	for shape in ["glass","tile","plank","chunk","chip","stump"]:
		var poses:=[]
		for i in (96 if shape in ["tile","stump"] else 180):poses.append(HIDE)
		var ob:=Geo.batch(self,Geo.fetch(shape),material,poses,false)
		ob.multimesh.visible_instance_count=0
		ob.custom_aabb=AABB(Vector3(-512,-28,-512),Vector3(1024,96,1024))
		ob.visibility_range_end=0.
		pools[shape]={"mesh":ob.multimesh,"cursor":0,"capacity":poses.size(),"tokens":{}}
	_draw_wires()
	_rebuild_walls()
	built=true

func register(idx:int,label:String,t:Transform3D)->void:
	var key:=label+str(Vector2i((Field.flat(t.origin)/92.).floor()))
	if not batches.has(key):batches[key]={"label":label,"poses":[],"ids":[],"colors":[]}
	batches[key].poses.append(t)
	batches[key].ids.append(idx)
	var f:=rng.randf_range(.81,1.17)
	batches[key].colors.append(Color(f,f,f,1))

func _rebuild_walls()->void:
	for type in ["wall","crate"]:
		var poses:=[]
		for ob in world.pieces:
			if ob.kind!=type:continue
			var scale_factor:Vector3=ob.size/(Vector3(12,1.62,.83) if type=="wall" else Vector3(4,1.45,2))
			poses.append(Transform3D(Basis(Vector3.UP,ob.yaw).scaled_local(scale_factor),ob.base))
		if walls.has(type):
			walls[type].visible=false
			walls[type].queue_free()
			walls.erase(type)
		if not poses.is_empty():walls[type]=Geo.batch(self,Geo.fetch(type),material,poses,true)

func reset()->void:
	if not built:return
	for idx in knocked:
		for ref in links[idx]:ref.mesh.set_instance_transform(ref.slot,ref.original)
	if last_gap>0:_rebuild_walls()
	knocked.clear()
	falling.clear()
	fragments.clear()
	for pool in pools.values():
		pool.mesh.visible_instance_count=0
		pool.cursor=0
		pool.tokens.clear()
	last_frame=0
	last_gap=0
	rng.seed=447801
	_draw_wires()

func _wire_pair(left:Vector3,right:Vector3,drop:float,loose:bool)->void:
	var previous:=left
	for j in range(1,15):
		var f:=j/14.
		var q:=left.lerp(right,f)-Vector3.UP*drop*sin(PI*f)
		if loose:q.y=maxf(world.surface(q.x,q.z)+.026,q.y)
		wires.surface_add_vertex(previous)
		wires.surface_add_vertex(q)
		previous=q

func _draw_wires()->void:
	wires.clear_surfaces()
	wires.surface_begin(Mesh.PRIMITIVE_LINES,cable)
	var previous:Dictionary={}
	for idx in world.props.poles:
		var ob:=world.props.all[idx]
		if not previous.is_empty() and previous.variant==ob.variant and previous.origin.distance_to(ob.origin)<46.:
			var a:Transform3D=knocked.get(previous.id,previous.pose)
			var b:Transform3D=knocked.get(idx,ob.pose)
			for side in [-1.,1.]:
				var p:=a*Vector3(side*.95,7.921,.0)
				var q:=b*Vector3(side*.95,7.921,.0)
				if not previous.broken and not ob.broken:_wire_pair(p,q,.93,false)
				else:
					var fa:=minf(1.,maxf(absf(p.y-previous.pose.origin.y-7.921),absf(q.y-ob.pose.origin.y-7.921))*.27)
					var low:=p.lerp(q,.48)
					low.y=lerpf(low.y-.94,world.surface(low.x,low.z)+.033,fa)
					_wire_pair(p,low+(p-low)*fa*.166,.41+fa*1.29,true)
					_wire_pair(low+(q-low)*fa*.126,q,.41+fa*1.86,true)
		previous=ob
	wires.surface_end()

func _fragment(shape:String,pos:Vector3,velocity:Vector3,sz:Vector3,angle:float,permanent:=false)->void:
	var pool:Dictionary=pools[shape]
	var mesh:MultiMesh=pool.mesh
	var i:int=pool.cursor%pool.capacity
	pool.cursor+=1
	pool.tokens[i]=pool.cursor
	mesh.visible_instance_count=mini(pool.capacity,pool.cursor)
	var axis:=Vector3(rng.randf_range(-1,1),rng.randf_range(-.81,.91),rng.randf_range(-1,1)).normalized()
	var rest:=Basis(Vector3.UP,angle).scaled_local(sz)
	mesh.set_instance_transform(i,Transform3D(rest,pos))
	if permanent:return
	fragments.append({"kind":shape,"id":i,"token":pool.cursor,"pose":pos,"vel":velocity,
		"axis":axis,"spin":rng.randf_range(-7.8,7.8),"yaw":angle,"size":sz,"phase":0.,"t":0.,"bounces":0})

func _burst(anchor:Vector3,heading:Vector2,extent:float,kind:String)->void:
	var push:=Vector3(heading.x,0,heading.y)
	var tangent:=push.cross(Vector3.UP)
	var count:int={"pane":19,"shed":26,"wall":17,"crate":12,"tree":8,"pole":5,"gate":10,"bags":9,"timber":13,"fruit":10,"cart":15,"skip":13}.get(kind,6)
	for i in count:
		var shape:="chip"
		var size:=Vector3(.11,.066,rng.randf_range(.156,.44))
		var p:=anchor+Vector3.UP*rng.randf_range(.15,.85)+tangent*extent*rng.randf_range(-.43,.43)
		match kind:
			"pane":
				shape="glass"
				size=Vector3(rng.randf_range(.058,.156),.023,rng.randf_range(.124,.296))
				p.y+=rng.randf_range(0.,.46)
			"shed":
				shape="tile" if i<6 else "plank"
				size=Vector3(.5,.093,rng.randf_range(1.34,2.68)) if i<6 else Vector3(.179,.092,rng.randf_range(.79,2.12))
				p.y+=2.15 if i<6 else rng.randf_range(.15,1.28)
				p+=push*rng.randf_range(-1.22,1.22)
			"wall":
				shape="chunk"
				size=Vector3(rng.randf_range(.22,.56),rng.randf_range(.147,.42),rng.randf_range(.29,.63))
			"crate","fence","sign","gate","cart","timber","fruit":
				shape="plank"
				size=Vector3(.151,.059,rng.randf_range(.41,1.756))
			"skip","bags":
				shape="chunk"
				size=Vector3(rng.randf_range(.158,.42),rng.randf_range(.119,.284),rng.randf_range(.233,.542))
		var motion:=push*rng.randf_range(.46,3.06)+tangent*rng.randf_range(-2.73,2.73)+Vector3.UP*rng.randf_range(.1,4.6)
		_fragment(shape,p,motion,size,rng.randf_range(0.,TAU))

func _knock(ob:Dictionary)->void:
	var base:Vector3=ob.pose.origin
	var direction:Vector2=ob.direction
	var key:int=ob.id
	knocked[key]=ob.pose
	_burst(base,direction,ob.half.x*1.75,ob.kind)
	if ob.kind in ["tree","pole"]:
		var radius:float=ob.half.x
		var end:Vector3=base+Vector3(direction.x,0,direction.y)*ob.half.y*1.92
		var delta:=world.surface(end.x,end.z)-base.y
		var stop:=clampf(PI*.5-atan2(delta+(.51 if ob.kind=="tree" else .05),ob.half.y*1.92),1.12,1.86)
		falling.append({"id":key,"pole":ob.kind=="pole","angle":.04,"spin":.61,"pose":ob.pose,"axis":Vector3(direction.y,0.,-direction.x),"stop":stop,"bounces":0})
		if ob.kind=="tree":
			_fragment("stump",base,Vector3.ZERO,Vector3.ONE*clampf(radius*2.08,.51,1.12),ob.yaw,true)
		else:broken_wires=true
	else:
		for ref in links[key]:ref.mesh.set_instance_transform(ref.slot,HIDE)

func advance(dt:float)->void:
	while last_frame<world.props.broken.size():
		_knock(world.props.broken[last_frame])
		last_frame+=1
	if last_gap<world.debris.size():
		_rebuild_walls()
		while last_gap<world.debris.size():
			var gap:=world.debris[last_gap]
			last_gap+=1
			_burst(gap.p,Vector2(-gap.axis.y,gap.axis.x),gap.length,"crate" if gap.crate else "wall")
	for i in range(falling.size()-1,-1,-1):
		var e:=falling[i]
		e.spin+=dt*(.67+2.56*sin(e.angle))
		e.angle+=dt*e.spin
		var done:=false
		if e.angle>e.stop:
			e.angle=e.stop
			e.spin*=-.18
			e.bounces+=1
			done=e.bounces>=2
		var rot:=Basis(e.axis,e.angle)
		knocked[e.id]=Transform3D(rot*e.pose.basis,e.pose.origin)
		for ref in links[e.id]:
			ref.mesh.set_instance_transform(ref.slot,Transform3D(rot*ref.original.basis,ref.original.origin))
		if e.pole:broken_wires=true
		if done:falling.remove_at(i)
	head+=dt
	if broken_wires and (head>.05 or falling.is_empty()):
		_draw_wires()
		broken_wires=false
		head=0.
	for i in range(fragments.size()-1,-1,-1):
		var f:=fragments[i]
		var pool:Dictionary=pools[f.kind]
		if pool.tokens[f.id]!=f.token:
			fragments.remove_at(i)
			continue
		f.t+=dt
		f.phase+=dt*f.spin
		f.vel.y-=9.81*dt
		f.pose+=f.vel*dt
		var surface:float=world.surface(f.pose.x,f.pose.z)+f.size.y*.48
		var rest:bool=f.t>3.7
		if f.pose.y<=surface:
			f.pose.y=surface
			f.vel.y=absf(f.vel.y)*.24
			f.vel*=.66
			f.bounces+=1
			f.spin*=.64
			rest=f.bounces>=2 or f.vel.length()<.43
		var pose:=Basis(Vector3.UP,f.yaw)
		if rest:
			var n:=world.surface_normal(f.pose.x,f.pose.z,.28)
			pose=Basis(Quaternion(Vector3.UP,n))*pose
			f.pose.y=surface
			fragments.remove_at(i)
		else:pose=Basis(f.axis,f.phase)*pose
		var mesh:MultiMesh=pool.mesh
		mesh.set_instance_transform(f.id,Transform3D(pose.scaled_local(f.size),f.pose))
