extends Node3D

## Shared regular patches fetch their elevation on the GPU. Picking, tyre
## contact and the foreground surface use the same vertices and diagonals.
const Workshop = preload("res://valley/workshop.gd")
const SIDE := 80
const COUNT := 16
const DISTANCES := [Vector3(73,148,315),Vector3(98,217,426),Vector3(126,292,506)]
var _lods: Array[ArrayMesh]=[]
var _tiles: Array[MeshInstance3D]=[]
var _levels := PackedInt32Array()
var _last := Vector2.INF
var _scale := 1.
var _detail := 1
var _changed := true

func _patch(step_m: int, mat: Material) -> ArrayMesh:
	var n := SIDE/step_m
	var stride := n+1
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	vertices.resize(stride*stride)
	indices.resize(n*n*6)
	for j in stride:
		for i in stride:
			var id := j*stride+i
			vertices[id]=Vector3(i*step_m,0,j*step_m)
			if j>=n or i>=n: continue
			var k := (j*n+i)*6
			indices[k]=id
			indices[k+1]=id+1
			indices[k+2]=id+stride
			indices[k+3]=id+1
			indices[k+4]=id+stride+1
			indices[k+5]=id+stride
	# Lower the skirt below all possible LOD seams. No displacement
	# mismatch is exposed when a neighbour changes its tessellation.
	for side in 4:
		var start := vertices.size()
		for i in stride:
			var id: int=[i,i*stride+n,n*stride+n-i,(n-i)*stride][side]
			var p := vertices[id]
			vertices.push_back(p)
			vertices.push_back(p-Vector3.UP*3.12)
			if i<n:
				var a := start+2*i
				indices.append_array(PackedInt32Array([a,a+1,a+2,a+2,a+1,a+3]))
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=vertices
	data[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	mesh.surface_set_material(0,mat)
	mesh.custom_aabb=AABB(Vector3(0,-8,0),Vector3(SIDE,66,SIDE))
	return mesh

func setup(workshop: Workshop, k: int) -> void:
	for pitch: int in [1,2,4,8]:
		_lods.append(_patch(pitch,workshop.earth))
	_detail=k
	_tiles.resize(COUNT*COUNT)
	_levels.resize(COUNT*COUNT)
	_levels.fill(3)
	for j in COUNT:
		for i in COUNT:
			var tile := MeshInstance3D.new()
			tile.name="Ground_%d_%d"%[i,j]
			tile.mesh=_lods[3]
			tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tile.position=Vector3(i*SIDE-640,0,j*SIDE-640)
			_tiles[j*COUNT+i]=tile
			add_child(tile)
	var water := PlaneMesh.new()
	water.size=Vector2(3600,126)
	water.material=workshop.water
	var body := MeshInstance3D.new()
	body.name="Channel"
	body.mesh=water
	body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)

func quality(k: int) -> void:
	_detail=k
	_changed=true

func refresh(eye: Vector3, scale: float) -> void:
	var center := Vector2(eye.x,eye.z)
	if not _changed and center.distance_squared_to(_last)<36.0 and absf(scale-_scale)<.09:
		return
	var levels: Vector3=DISTANCES[_detail]
	_changed=false
	_scale=scale
	_last=center
	for j in COUNT:
		for i in COUNT:
			var pt := Vector2(i*SIDE-600,j*SIDE-600)
			var distance := center.distance_to(pt)*maxf(.58,scale)
			var level := 0 if distance<levels.x else (1 if distance<levels.y else (2 if distance<levels.z else 3))
			var id := j*COUNT+i
			if level!=_levels[id]:
				_levels[id]=level
				_tiles[id].mesh=_lods[level]
