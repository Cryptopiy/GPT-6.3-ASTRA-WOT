extends "res://valley/lab/tracks.gd"

## Standalone material, geometry and camera regression tests. The small
## calibration models below exist only in this source-only lab scene.
## --full replaces the entire fixture with the real survey, workshop and rigs.
const Assembly = preload("res://valley/assembly.gd")
const RUN_FRAMES := 96
const VIEWS := ["road","edge1","edge3"]
var _hills := -1
var _trees := -1
var _distant := -1
var _oak := -1
var _graphics := false

func _mesh(assets: Workshop, label: String, arrays: Array, mat: Material) -> int:
	var shape := ArrayMesh.new()
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	shape.surface_set_material(0,mat)
	assets.models.append(shape)
	assets.names.append(label)
	assets.triangles.append(arrays[Mesh.ARRAY_INDEX].size()/3)
	return assets.models.size()-1

func _place(assets: Workshop, a: int, b: int, group: int, p: Vector3, basis: Basis, tint: Color) -> void:
	assets.placements.append_array(PackedFloat32Array([a,a,b,group,
		basis.x.x,basis.x.y,basis.x.z,basis.y.x,basis.y.y,basis.y.z,
		basis.z.x,basis.z.y,basis.z.z,p.x,p.y,p.z,tint.r,tint.g,tint.b,tint.a]))

func _ridge_mesh(assets: Workshop) -> int:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var ids := PackedInt32Array()
	# A folded strip outside the playable square. One mesh is shared by
	# near and far ridges so a material must distinguish depth by position.
	for j in 97:
		var x := float(j-48)*44.
		var h := 108.+24.*sin(j*.37)+16.*cos(j*.83)+5.*sin(j*2.7)
		var z := 51.*sin(j*.61)
		for row in 2:
			verts.append(Vector3(x,h if row else -20.,z if row else z+103.))
			normals.append(Vector3(-.43*cos(j*.54),1.,.91).normalized())
			colors.append(Color(.49,.56,.50) if row else Color(.35,.43,.37))
		if j>0:
			var i := j*2
			ids.append_array(PackedInt32Array([i-2,i-1,i,i,i-1,i+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=ids
	return _mesh(assets,"RidgeTest",arrays,assets.backdrop)

func _crown(assets: Workshop, simple: bool) -> int:
	var sphere := SphereMesh.new()
	sphere.radial_segments=6 if simple else 9
	sphere.rings=3 if simple else 5
	var arrays := sphere.get_mesh_arrays()
	var colors := PackedColorArray()
	var uv2 := PackedVector2Array()
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		vertices[i].y+=.5
		var tip := vertices[i].y
		colors.append(Color(.56,.56,.29) if simple else Color(.93,.94,.91))
		uv2.append(Vector2(22. if simple else 1.,.009*tip))
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_TEX_UV2]=uv2
	return _mesh(assets,"OuterGrove" if simple else "GroveTest",arrays,assets.leafy)

func _mount_fixture(assets: Workshop) -> void:
	assets.backdrop=StandardMaterial3D.new()
	assets.backdrop.vertex_color_use_as_albedo=true
	assets.backdrop.vertex_color_is_srgb=true
	assets.backdrop.cull_mode=BaseMaterial3D.CULL_DISABLED
	assets.backdrop.roughness=1.
	_hills=_ridge_mesh(assets)
	for side in 4:
		var rot := Basis(Vector3.UP,side*PI*.5)
		for layer in 3:
			var p := rot*Vector3(319.*layer,0.,-847.-layer*382.)
			var b := rot.scaled_local(Vector3(1.,.72+layer*.78,1.))
			_place(assets,_hills,_hills,Assembly.RIDGE,p,b,Color.WHITE)
	# Exercise the textured and vertex-colour leaf paths, including LOD
	# switches and changes to instance order. No external textures or files.
	var leaf := _solid(Color(.54,.54,.24),32)
	var soil := _solid(Color(.51,.47,.42),32)
	for y in 32:
		for x in 32:
			var t := sin(.4*x+.83*y)*cos(.89*x-.23*y)
			leaf.set_pixel(x,y,Color(.54+.09*t,.54+.08*t,.24+.08*t,0. if t<-.72 else 1.))
			soil.set_pixel(x,y,Color(.51+.11*t,.47+.1*t,.42+.08*t))
	assets.leafy.set_shader_parameter("canopy",_layers([leaf,leaf]))
	assets.earth.set_shader_parameter("loam",_layers([soil,soil,soil]))
	_trees=_crown(assets,false)
	_distant=_crown(assets,true)
	# Land props occupy the first placement slots. Insert an isolated tree
	# ahead of the purely decorative records to exercise the fall pool too.
	_oak=world.props.size()
	var decor := assets.placements.slice(_oak*20)
	assets.placements.resize(_oak*20)
	var records := PackedFloat32Array()
	records.resize(_oak*10)
	records.append_array(PackedFloat32Array([S.OAK,250.,400.,Land.DECK,.32,.32,12.,0.,0.,0.]))
	var tree := S.new(_oak,records)
	world.props.append(tree)
	world._breakable[world._slot(tree.p)].append(tree)
	_place(assets,_trees,_distant,Assembly.GROVE,Vector3(250.,Land.DECK,400.),
		Basis.IDENTITY.scaled(Vector3(10.,12.,10.)),Color.WHITE)
	assets.placements.append_array(decor)
	var rng := RandomNumberGenerator.new()
	rng.seed=451
	for j in 380:
		var x := rng.randf_range(-450.,450.)
		var z := float(j%6)*63.-191.+rng.randf_range(-19.,19.)+sin(x*.048)*7.
		if absf(x)<9. or absf(z)<37.:continue
		var p := Vector3(x,Land.DECK,z)
		var b := Basis(Vector3.UP,rng.randf()*TAU).scaled_local(Vector3(5.,rng.randf_range(6.,15.),4.2))
		_place(assets,_trees,_distant,Assembly.GROVE,p,b,Color(rng.randf_range(.87,1.08),.98,1.,1.))
	super._mount_fixture(assets)

func _resources() -> Array:
	var a := stage._assets
	var ids := [a.earth,a.water,a.leafy,a.clouds,a.backdrop,a.painted,a.harvest,a.contour,
		stage._meadow._material,stage._prints.stamp,stage._ridge]
	var sig: Array=[]
	for item: Resource in ids:
		sig.append(item.get_instance_id() if item!=null else 0)
	for group in [a.models,stage._meadow._all,stage._relief._lods]:
		for mesh: ArrayMesh in group:
			var mat := mesh.surface_get_material(0)
			sig.append([mesh.get_instance_id(),mat.get_instance_id() if mat!=null else 0,
				mesh.surface_get_array_len(0),mesh.surface_get_array_index_len(0),mesh.get_aabb()])
	for batch in stage._dressing._batches:
		if batch.node!=null:
			var override := batch.node.material_override
			sig.append([batch.mesh.get_instance_id(),batch.mesh.instance_count,
				override.get_instance_id() if override!=null else 0])
	return sig

func _survey() -> Array:
	var samples := []
	for x in [-345.,-24.,0.,11.,350.]:
		for z in [-480.,-40.,-13.,0.,16.,47.,160.]:
			var p := Vector2(x,z)
			samples.append([world.height(p),world.wet(p),world.road(p),world.traction(p)])
	for s in stage._dressing._stamps:
		samples.append([s.pose,s.color,s.detailed,s.middle,s.simple,s.group])
	return samples

func _neutral(mm: MultiMesh) -> void:
	_check(mm.use_custom_data and mm.use_colors,"Missing instance colour channel")
	if _graphics and mm.use_colors:
		for i in [0,mm.instance_count/2,mm.instance_count-1]:
			_check(mm.get_instance_color(i).is_equal_approx(Color.WHITE),"Lost vertex colour or seed")

func _materials() -> void:
	var a := stage._assets
	_check(stage._ridge!=null and stage._ridge.shader!=null,"No dedicated skyline material")
	_check(a.earth.get_shader_parameter("pressed")==stage._prints.stamp,"Detached pressure map")
	_check(stage._meadow._material.get_shader_parameter("pressed")==stage._prints.stamp,"Detached grass")
	_check(is_equal_approx(stage.environment.fog_density,.00161),"Gameplay fog changed")
	_check(stage.environment.fog_enabled,"Missing gameplay fog")
	_neutral(stage._meadow._a)
	_neutral(stage._meadow._b)
	var bound := 0
	for batch in stage._dressing._batches:
		if batch.node==null:continue
		if batch.mesh.mesh.surface_get_material(0)==a.leafy:_neutral(batch.mesh)
		if batch.node.material_override!=null:
			_neutral(batch.mesh)
			_check(batch.node.material_override==stage._ridge,"Unexpected override")
			_check(batch.mesh.mesh.surface_get_material(0)==a.backdrop,"Changed workshop resource")
			bound+=1
	_check(bound>0,"No ridge batches")
	for stamp in stage._dressing._stamps:
		if stamp.group==Assembly.RIDGE or stamp.detailed<0:continue
		for index: int in [stamp.detailed,stamp.middle,stamp.simple]:
			if index>=0:
				_check(stage._dressing._batches[index].node.material_override==null,"Skyline shading on scenery")
	print("DEPTH sky_batches=",bound," models=",a.models.size()," placements=",stage._dressing._stamps.size())

func _fall_check() -> void:
	var tree := world.props[_oak]
	var upright := stage._dressing.pose(_oak)
	var pool := stage._collapse
	var count := pool._free.size()
	stage.quality(1)
	for settle in [false,true]:
		var eye := upright.origin+Vector3(0.,6.,76. if settle else 38.)
		camera.look_at_from_position(eye,upright.origin+Vector3.UP*6.)
		stage.tick(DT,eye,[])
		world.impact({"id":_oak,"p":upright.origin,"kind":"wood","n":Vector3.RIGHT},1.,Vector3.LEFT)
		stage.tick(.19,eye,[])
		_check(tree.down and pool._in_flight.size()==1,"Missing falling tree")
		if not pool._in_flight.is_empty():
			var moving := pool._in_flight[0].visual.multimesh
			_neutral(moving)
			_check(moving.mesh==stage._assets.models[_trees] and moving.visible_instance_count==1,"Crown handoff")
			if _graphics:
				_check(not moving.get_instance_transform(0).is_equal_approx(upright),"Frozen tree")
		if settle:
			stage.tick(1.5,eye,[])
			_check(pool._in_flight.is_empty() and stage._dressing._stamps[_oak].fallen,"Tree did not settle")
		_reset()
		stage.tick(DT,eye,[])
		_check(not tree.down and pool._free.size()==count and pool._in_flight.is_empty(),"Leaked falling tree")
		_check(stage._dressing.pose(_oak).is_equal_approx(upright),"Changed tree placement after restart")

func _keys(mm: MultiMesh, slots: PackedVector2Array) -> Dictionary:
	var out := {}
	_check(mm.visible_instance_count>=0 and mm.visible_instance_count<=mm.instance_count,"Tile capacity")
	for i in mm.visible_instance_count:
		var key := Vector2i(slots[i])
		_check(not out.has(key),"Repeated tile")
		if _graphics:
			var pose := mm.get_instance_transform(i)
			_check(Vector2(pose.origin.x,pose.origin.z).is_equal_approx(Vector2(key)*Meadow.WIDTH),"Stale grass transform")
			out[key]=[pose,mm.get_instance_custom_data(i)]
		else:out[key]=true
	return out

func _coverage_at(q: int) -> Array:
	var m := stage._meadow
	var near_tiles := _keys(m._a,m._near_keys)
	var far_tiles := _keys(m._b,m._far_keys)
	# Independent point-in-frustum tests. Sample both sides of tile edges,
	# a low blade and the top of a clump at each point.
	var eye := Vector2(camera.position.x,camera.position.z)
	var seen := 0
	for j in range(-11,12):
		for i in range(-11,12):
			var p := eye+Vector2(i,j)*6.39
			var d := p.distance_to(eye)
			if d>=Meadow.FAR[q]:continue
			var root_point := Vector3(p.x,world.bed(p),p.y)
			if not camera.is_position_in_frustum(root_point) and not camera.is_position_in_frustum(root_point+Vector3.UP*1.6):continue
			var key := Vector2i((p/Meadow.WIDTH).round())
			_check(far_tiles.has(key),"Visible sparse tile omitted")
			if d<Meadow.NEAR[q]:_check(near_tiles.has(key),"Visible dense tile omitted")
			seen+=1
	_check(seen>0,"Empty frustum probe")
	return [near_tiles,far_tiles,stage._dressing.visible_stamps,stage._dressing.previous_tris,stage._relief._levels.duplicate()]

func _view(index: int) -> void:
	var p: Vector3
	var target: Vector3
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	camera.fov=54.
	if index==0:
		p=Vector3(0.,world.height(Vector2(0.,142.))+5.,142.)
		target=Vector3(0.,4.,0.)
		camera.fov=51.
	elif index==1:
		p=Vector3(32.,4.1,-15.)
		target=Vector3(-20.,2.,15.)
	else:
		p=Vector3(-325.,world.height(Vector2(-325.,-234.))+6.,-234.)
		target=Vector3(-378.,world.height(Vector2(-378.,-165.))+2.5,-165.)
	camera.look_at_from_position(p,target)
	stage.tick(DT,p,[])

func _short_restart() -> void:
	# 4.32 m is inside both refresh thresholds. Returning from such a
	# short drive must select the same meshes as a fresh start here.
	stage.quality(1)
	camera.fov=51.
	var v := Vehicle.new(0,0,0,Vector2(0.,134.),0.,"player",1)
	_road_step(v,0)
	var a := stage._dressing
	var r := stage._relief
	var first := [a.previous_tris,a.visible_stamps,r._levels.duplicate()]
	var eye := Vector2(camera.position.x,camera.position.z)
	for i in range(1,13):_road_step(v,i)
	_reset()
	_road_step(v,0)
	_check(a._last==eye and r._last==eye,"Restart reused a previous LOD origin")
	_check(first==[a.previous_tris,a.visible_stamps,r._levels],"Different geometry after a short restart")
	_reset()

func _stability() -> void:
	for q in 3:stage.quality(q)
	_materials()
	var initial := _resources()
	var original := _survey()
	if not full:
		_fall_check()
		_short_restart()
	for q in 3:
		stage.quality(q)
		_view(0)
		var before := _coverage_at(q)
		for j in 24:
			var yaw := float(j)*TAU/24.
			var p := Vector3(6.9999 if j%2 else 7.0001,8.,188.9999 if j%3 else 189.0001)
			p.y=world.height(Vector2(p.x,p.z))+4.75
			camera.fov=[21.,51.,73.][j%3]
			camera.look_at_from_position(p,p+Vector3(sin(yaw),-.27,cos(yaw)))
			if j%4==0:camera.rotate_object_local(Vector3.FORWARD,.16)
			stage.tick(DT,p,[])
			_coverage_at(q)
		camera.projection=Camera3D.PROJECTION_ORTHOGONAL
		camera.size=39.
		camera.look_at_from_position(Vector3(-34.,40.,178.),Vector3(-19.,3.,196.))
		stage.tick(DT,camera.position,[])
		_coverage_at(q)
		stage.quality((q+1)%3)
		_view(2)
		_reset()
		stage.quality(q)
		_view(0)
		_check(before==_coverage_at(q),"Changed geometry on return to road")
		_check(_resources()==initial,"Material or mesh churn")
		_check(_survey()==original,"Changed terrain or placements")
		print("DEPTH q",q," road_tiles=",before[0].size(),"/",before[1].size()," visible_stamps=",before[2]," tris=",before[3])

func _first_contacts() -> void:
	# One draw, with no settling frames after the first two shoes enter
	# the pool. A second, frozen draw must already look exactly the same.
	stage.quality(1)
	camera.fov=51.
	for model in 2:
		_reset()
		var v := Vehicle.new(0,model,0,Vector2(0.,134.),0.,"player",1)
		_road_step(v,0)
		await _draw()
		_road_step(v,1)
		await _draw()
		_road_step(v,2)
		var pool := stage._prints._treads
		_check(pool.used==2 and pool.item.is_visible_in_tree(),"First two shoes missing")
		await _draw()
		var first := root.get_texture().get_image().get_data()
		await _draw()
		_check(first==root.get_texture().get_image().get_data(),"First tread frame was delayed")
		# Verify that the identical images actually contain the tread layer.
		pool.item.hide()
		await _draw()
		_check(first!=root.get_texture().get_image().get_data(),"Treads absent in both frames")
		pool.item.show()
	_reset()

func _pictures() -> void:
	Engine.time_scale=0.
	if not full:await _first_contacts()
	for q in 3:
		stage.quality(q)
		if not full:
			camera.fov=51.
			camera.look_at_from_position(Vector3(250.,9.25,580.),Vector3(250.,9.25,400.))
			stage.tick(DT,camera.position,[])
			var sample := await _capture("q%d_crown"%q)
			var leaf := sample.get_pixelv(sample.get_size()/2)
			_check(leaf.g>leaf.b+.035,"Vertex-colour crown turned grey")
			print("DEPTH crown q",q," ",leaf)
		for i in VIEWS.size():
			_view(i)
			var label := "q%d_%s"%[q,VIEWS[i]]
			var first := await _capture(label)
			_view((i+1)%VIEWS.size())
			await _draw()
			_view(i)
			var again := await _capture(label+"_return")
			_check(first.get_data()==again.get_data(),"Unstable return frame "+label)
			print("DEPTH image ",label," identical=",first.get_data()==again.get_data())
	Engine.time_scale=1.

func _road_step(v: Vehicle, i: int) -> void:
	var m := i*.36
	v.p=Vector2(0.,134.-m)
	v.speed=10.8
	v.belts=Vector2.ONE*m
	v.ground(world,true)
	v.articulate()
	var sample := v.snapshot()
	var at := v.pose.origin
	var eye := at+Vector3(.7*sin(m*.13),5.,10.5)
	camera.look_at_from_position(eye,at+Vector3(2.6*sin(m*.13),1.4,-14.))
	if full:
		tanks[0].visible=true
		tanks[0].sync(sample,DT,eye.distance_to(at))
	stage.tick(DT,eye,[sample])

func _road_run() -> Array:
	_reset()
	var v := Vehicle.new(0,0,0,Vector2(0.,134.),0.,"player",1)
	var records := []
	_road_step(v,0)
	await _draw()
	var previous := Time.get_ticks_usec()
	for i in range(1,RUN_FRAMES+1):
		_road_step(v,i)
		await _draw()
		var now := Time.get_ticks_usec()
		var tri := root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		var calls := root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		records.append([(now-previous)*.001,tri,calls])
		previous=now
	return records

func _time_road(q: int) -> void:
	var out := FileAccess.open(folder.path_join("road_q%d.tsv"%q),FileAccess.WRITE)
	if out==null:
		_check(false,"Cannot write timings")
		return
	out.store_line("quality\trun\tframe\tms\tvisible_primitives\tvisible_calls")
	stage.quality(q)
	camera.fov=51.
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	for tank in tanks:tank.detail(q)
	var size := root.size
	print("DEPTH warm-up q",q," ",root.size," frames=",RUN_FRAMES)
	await _road_run()
	for run in range(1,4):
		var records := await _road_run()
		var ms := PackedFloat64Array()
		var primitives := 0
		var calls := 0
		_check(root.size==size and size==DisplayServer.window_get_size(),"Benchmark resolution changed")
		for i in records.size():
			var row: Array=records[i]
			_check(row[0]>0. and row[1]>0 and row[2]>0,"Empty frame or counters")
			ms.append(row[0])
			primitives+=int(row[1])
			calls+=int(row[2])
			out.store_line("%d\t%d\t%d\t%.3f\t%d\t%d"%[q,run,i+1,row[0],row[1],row[2]])
		out.flush()
		ms.sort()
		var n := ms.size()
		_check(n==RUN_FRAMES,"Short run")
		print("DEPTH road q%d run=%d n=%d median=%.3f ms p95=%.3f ms mean_primitives=%.1f mean_calls=%.2f"%[
			q,run,n,(ms[n/2-1]+ms[n/2])*.5,ms[ceili(n*.95)-1],float(primitives)/n,float(calls)/n])
	out.close()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var shots := "--shots" in args
	var bench := "--bench" in args
	var q := 1
	for arg in args:
		if arg.begins_with("--quality="):
			var value := arg.get_slice("=",1)
			q=value.to_int() if value.is_valid_int() else -1
	_graphics=DisplayServer.get_name()!="headless"
	full="--full" in args
	if (shots or bench) and not _graphics:
		push_error("--shots and --bench require a graphics display")
		quit(2)
		return
	if q<0 or q>2:
		push_error("--quality=0, --quality=1 or --quality=2")
		quit(2)
		return
	_fixture()
	camera=Camera3D.new()
	root.add_child(camera)
	camera.near=.095
	camera.far=2900.
	camera.current=true
	if full and not _load_full():errors+=1
	if errors==0:
		_stability()
	if (shots or bench) and errors==0:
		Engine.max_fps=0
		_check(RenderingServer.get_current_rendering_method()=="gl_compatibility","Use GL Compatibility")
		folder=ProjectSettings.globalize_path("user://tf4b-"+("full" if full else "fixture"))
		_check(DirAccess.make_dir_recursive_absolute(folder)==OK,"Output directory")
		print("DEPTH ",folder," size=",root.size," msaa=",root.msaa_3d," adapter=",RenderingServer.get_video_adapter_name())
		if shots and errors==0:await _pictures()
		if bench and errors==0:await _time_road(q)
	if _graphics:await _draw()
	for tank in tanks:tank.queue_free()
	camera.queue_free()
	stage.queue_free()
	await process_frame
	print("DEPTH_COMPLETE checks=",checks," errors=",errors)
	quit(1 if errors else 0)
