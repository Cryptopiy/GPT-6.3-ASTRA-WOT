extends Node3D

## Two nested carpets of crossed botanical cards. Patch rotation and the
## parcel survey are world-locked, so camera movement cannot reseed them.
const Workshop = preload("res://valley/workshop.gd")
const Prints = preload("res://valley/prints.gd")
const WIDTH := 14.0
const NEAR := [17.,24.,28.]
const FAR := [36.,51.,66.]
# Packed heights cover -8..64.82 m. Include the tallest bent blades, local
# slope and wind here and in the CPU test. A tile may rotate by quarter turns.
const BOUNDS := AABB(Vector3(-10.,-14.,-10.),Vector3(20.,87.,20.))
var _a: MultiMesh
var _b: MultiMesh
var _material: ShaderMaterial
var _k := 1
var _all: Array[ArrayMesh]=[]
var _cell := Vector2i(-4096,-4096)
var _center := Vector2.INF
var _radius := 4
var _near_keys := PackedVector2Array()
var _far_keys := PackedVector2Array()
var _view := Transform3D.IDENTITY
var _lens := Projection()
var _planes := PackedVector3Array()

func _seed(count: int, pairs: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed=610298+count
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var coordinates := PackedVector2Array()
	var lateral := PackedVector2Array()
	var weights := PackedColorArray()
	var ids := PackedInt32Array()
	var stride := WIDTH/count
	for j in count:
		for i in count:
			var anchor := Vector3((i+rng.randf())*stride-WIDTH*.5,0.,(j+rng.randf())*stride-WIDTH*.5)
			var turn := rng.randf_range(0.,TAU)
			var values := Color(rng.randf(),rng.randf(),rng.randf(),rng.randf())
			for k in pairs:
				var angle := turn+k*(1.12+.61*values.a)
				var along := Vector2.from_angle(angle)
				var crosswise := Vector2(-along.y,along.x)
				var normal := Vector3(crosswise.x,.08,crosswise.y).normalized()
				# Bow the close cards at the root instead of two straight
				# intersecting lines. Distant stubble keeps just two triangles.
				var bow := (.08+.09*values.b)*(-1. if k==0 else 1.)
				for n in range(pairs+1):
					var u := float(n)/pairs
					var offset := along*(u-.5)
					if pairs>1:offset+=crosswise*bow*(.63-absf(u-.5)*2.)
					var first := vertices.size()
					for row in 2:
						vertices.append(anchor)
						normals.append(normal)
						coordinates.append(Vector2(u,1.-row))
						lateral.append(offset)
						weights.append(values)
					if n<pairs:
						ids.append_array(PackedInt32Array([first,first+3,first+2,first,first+1,first+3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=coordinates
	arrays[Mesh.ARRAY_TEX_UV2]=lateral
	arrays[Mesh.ARRAY_COLOR]=weights
	arrays[Mesh.ARRAY_INDEX]=ids
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.custom_aabb=BOUNDS
	mesh.surface_set_material(0,_material)
	return mesh

func _add(label: String, capacity: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.use_colors=true
	mm.instance_count=capacity
	mm.visible_instance_count=0
	# Preserve all four per-tuft seed channels on GL Compatibility.
	for slot in capacity:mm.set_instance_color(slot,Color.WHITE)
	var node := MultiMeshInstance3D.new()
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.name=label
	add_child(node)
	return mm

func setup(assets: Workshop, stamp: Texture2D, level: int) -> void:
	_material=assets.material(preload("res://valley/meadow.gdshader"),{
		"harvest":assets.harvest,"contours":assets.contour,"canopy":assets.foliage,
		"pressed":stamp,"impression_size":Prints.WINDOW
	})
	_all.resize(6)
	_a=_add("Tufts",25)
	_b=_add("Stubble",121)
	_near_keys.resize(_a.instance_count)
	_far_keys.resize(_b.instance_count)
	quality(level)

func quality(level: int) -> void:
	_k=clampi(level,0,2)
	_radius=ceili(FAR[_k]/WIDTH)
	_near_keys.fill(Vector2.INF)
	_far_keys.fill(Vector2.INF)
	if _all[_k]==null:
		_all[_k]=_seed([14,22,26][_k],2)
		_all[_k+3]=_seed([8,12,15][_k],1)
	_a.mesh=_all[_k]
	_b.mesh=_all[_k+3]
	_material.set_shader_parameter("dense_range",NEAR[_k])
	_material.set_shader_parameter("stray_range",FAR[_k])
	_cell=Vector2i(-4096,-4096)

func _clip(camera: Camera3D) -> void:
	_planes.clear()
	if camera==null:return
	_view=camera.get_camera_transform()
	_lens=camera.get_camera_projection()
	# For each outward plane keep a tile whenever ANY point of the full
	# displaced box may be inside. No terrain reads or assumed eye height.
	for plane in camera.get_frustum():
		var n := plane.normal
		var limit := plane.d-n.y*BOUNDS.get_center().y+n.abs().dot(BOUNDS.size*.5)
		_planes.append(Vector3(n.x,n.z,limit+.02))

func _put(mm: MultiMesh, keys: PackedVector2Array, slot: int, key: Vector2i, sparse: bool) -> void:
	if keys[slot]==Vector2(key):return
	keys[slot]=Vector2(key)
	var n := absi(hash(key))
	var axis := Basis(Vector3.UP,float(n%4)*PI*.5)
	mm.set_instance_transform(slot,Transform3D(axis,Vector3(key.x*WIDTH,0.,key.y*WIDTH)))
	mm.set_instance_custom_data(slot,Color((n%203)*.004926,((n>>9)%127)*.007873,1. if sparse else 0.,1.))

func _arrange() -> void:
	var near_count := 0
	var far_count := 0
	var dense2: float=NEAR[_k]*NEAR[_k]
	var stray2: float=FAR[_k]*FAR[_k]
	# Without a live view cover the entire observer cell. With a camera,
	# use exactly the same horizontal anchor distance as meadow.gdshader.
	var eye := Vector2(_cell)*WIDTH if _planes.is_empty() else Vector2(_view.origin.x,_view.origin.z)
	var half := WIDTH if _planes.is_empty() else WIDTH*.5
	for z in range(-_radius,_radius+1):
		for x in range(-_radius,_radius+1):
			var key := _cell+Vector2i(x,z)
			var p := Vector2(key)*WIDTH
			var d := ((p-eye).abs()-Vector2.ONE*half).max(Vector2.ZERO)
			var d2 := d.length_squared()
			if d2>=stray2:continue
			var visible_tile := true
			for plane in _planes:
				if p.x*plane.x+p.y*plane.y>plane.z:
					visible_tile=false
					break
			if not visible_tile:continue
			_put(_b,_far_keys,far_count,key,true)
			far_count+=1
			if d2<dense2:
				_put(_a,_near_keys,near_count,key,false)
				near_count+=1
	if _a.visible_instance_count!=near_count:_a.visible_instance_count=near_count
	if _b.visible_instance_count!=far_count:_b.visible_instance_count=far_count

func tick(eye: Vector3, center: Vector2) -> void:
	var grid := Vector2i(roundi(eye.x/WIDTH),roundi(eye.z/WIDTH))
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var changed := grid!=_cell or (camera==null)!=_planes.is_empty()
	if camera!=null and not changed:
		changed=_view!=camera.get_camera_transform() or _lens!=camera.get_camera_projection()
	if changed:
		_cell=grid
		_clip(camera)
		_arrange()
	if center!=_center:
		_center=center
		_material.set_shader_parameter("impression_center",center)
