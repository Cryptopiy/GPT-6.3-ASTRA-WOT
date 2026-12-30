extends Node3D

## One daylight rig and renderer for the map, menu and all sorties.
const Workshop = preload("res://valley/workshop.gd")
const Land = preload("res://valley/land.gd")
const Assembly = preload("res://valley/assembly.gd")
const Scenery = preload("res://valley/scenery.gd")
const Relief = preload("res://valley/relief.gd")
const Prints = preload("res://valley/prints.gd")
const Meadow = preload("res://valley/meadow.gd")
const Collapse = preload("res://valley/collapse.gd")
const SUN := Vector3(-.75,.48,-.46)

enum ModelUse { SKYLINE=1, LOCAL=2, MOVABLE=4 }

var daylight: DirectionalLight3D
var environment: Environment
var _assets: Workshop
var _land: Land
var _dressing: Assembly
var _relief: Relief
var _prints: Prints
var _meadow: Meadow
var _collapse: Collapse
var _ridge: ShaderMaterial
var _level := 1
var _cursor := 0
var _forward := Vector3.FORWARD
var _focus := 1.
var _eye := Vector3.INF
var _marked := Rect2i(0,0,-1,-1)

func setup(land: Land, quality_level: int) -> void:
	var assets := Workshop.new()
	assets.assemble()
	_build(land,assets,quality_level)

func _build(land: Land, assets: Workshop, quality_level: int) -> void:
	_land=land
	_level=clampi(quality_level,0,2)
	_assets=assets
	_assets.water.set_shader_parameter("sun_axis",SUN.normalized())
	_sky()
	_relief=Relief.new()
	_relief.name="Floodplain"
	add_child(_relief)
	_relief.setup(_assets,_level)
	_dressing=Assembly.new()
	_dressing.name="Settlements"
	add_child(_dressing)
	_dressing.setup(_land,_assets,_level)
	_landscape_batches()
	_prints=Prints.new()
	_prints.name="Impressions"
	add_child(_prints)
	_prints.setup(_land,_assets,_level)
	_assets.earth.set_shader_parameter("pressed",_prints.stamp)
	_assets.earth.set_shader_parameter("impression_size",Prints.WINDOW)
	_meadow=Meadow.new()
	_meadow.name="Meadow"
	add_child(_meadow)
	_meadow.setup(_assets,_prints.stamp,_level)
	_sync_ink()
	_collapse=Collapse.new()
	_collapse.name="Fall"
	add_child(_collapse)
	_collapse.setup(_land,_dressing,_assets,_level)
	# Moving props briefly leave their static batches while falling.
	# Use the same colour channel in both places, including on reuse.
	for moving in _collapse._free:_preserve_colors(moving.multimesh)
	quality(_level)

func _preserve_colors(mm: MultiMesh) -> void:
	# On GL, custom data alone can multiply vertex COLOR by black. Set
	# the neutral instance multiplier once, before the first transform.
	if mm.use_colors:return
	var capacity := mm.instance_count
	mm.instance_count=0
	mm.use_colors=true
	mm.instance_count=capacity
	mm.visible_instance_count=0
	for slot in capacity:mm.set_instance_color(slot,Color.WHITE)

func _landscape_batches() -> void:
	# A model can be shared between several stamps. Only the non-playable
	# skyline may use its own distance shading.
	var uses := PackedByteArray()
	uses.resize(_assets.models.size())
	for i in _dressing._stamps.size():
		var s := _dressing._stamps[i]
		if s.detailed<0:continue
		if s.group==Assembly.RIDGE:
			if s.simple>=0:uses[s.simple]|=ModelUse.SKYLINE
			continue
		var usage: int=ModelUse.LOCAL
		if i<_land.props.size():
			var prop := _land.props[i]
			if prop.fragile or prop.kind==Scenery.WALL or prop.kind==Scenery.LOGS:
				usage|=ModelUse.MOVABLE
		uses[s.detailed]|=usage
		if s.middle>=0:uses[s.middle]|=usage
		if s.simple>=0:uses[s.simple]|=usage
	for i in uses.size():
		var batch := _dressing._batches[i]
		if batch.node==null:continue
		var finish := _assets.models[i].surface_get_material(0)
		var ridge := uses[i]==ModelUse.SKYLINE and finish!=null and finish==_assets.backdrop
		var moving := (uses[i]&ModelUse.MOVABLE)!=0 and finish==_assets.painted
		if not ridge and not moving and finish!=_assets.leafy:continue
		_preserve_colors(batch.mesh)
		if not ridge:continue
		if _ridge==null:
			_ridge=_assets.material(preload("res://valley/ridge.gdshader"),{
				"sun_axis":SUN.normalized(),"air":environment.fog_light_color
			})
		batch.node.material_override=_ridge

func _sky() -> void:
	var sky := Sky.new()
	sky.sky_material=_assets.clouds
	sky.radiance_size=Sky.RADIANCE_SIZE_128
	sky.process_mode=Sky.PROCESS_MODE_QUALITY
	environment=Environment.new()
	environment.background_mode=Environment.BG_SKY
	environment.sky=sky
	environment.background_energy_multiplier=1.
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color("#c3d1df")
	environment.ambient_light_energy=.61
	environment.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	environment.fog_enabled=true
	environment.fog_light_color=Color("#a7b4c0")
	environment.fog_light_energy=.96
	environment.fog_sun_scatter=.154
	environment.fog_density=.00161
	environment.fog_height=3.0
	environment.fog_height_density=.00091
	environment.fog_sky_affect=.065
	environment.tonemap_mode=Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure=1.0
	var holder := WorldEnvironment.new()
	holder.name="FrontClouds"
	holder.environment=environment
	add_child(holder)
	daylight=DirectionalLight3D.new()
	daylight.name="Sun"
	daylight.basis=Basis.looking_at(-SUN.normalized(),Vector3.UP)
	daylight.light_color=Color("#ffdfb8")
	daylight.light_energy=1.34
	daylight.shadow_enabled=true
	daylight.shadow_bias=.047
	daylight.shadow_normal_bias=1.24
	daylight.shadow_opacity=.87
	daylight.directional_shadow_split_1=.24
	daylight.directional_shadow_split_2=.47
	daylight.directional_shadow_split_3=.72
	daylight.directional_shadow_fade_start=.81
	daylight.directional_shadow_blend_splits=true
	add_child(daylight)

func quality(level: int) -> void:
	_level=clampi(level,0,2)
	if _assets==null:
		return
	_assets.quality(_level)
	_relief.quality(_level)
	_dressing.quality(_level)
	_prints.quality(_level)
	_meadow.quality(_level)
	_collapse.quality(_level)
	daylight.directional_shadow_mode=[DirectionalLight3D.SHADOW_ORTHOGONAL,DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][_level]
	daylight.directional_shadow_max_distance=[35.,91.,145.][_level]

func _sync_ink() -> void:
	if _marked==_prints.marked:return
	_marked=_prints.marked
	# The widest bent card reaches ~1 m from its anchor. Add the
	# bilinear footprint and a margin before rejecting texture reads.
	var area := Vector4(0.,0.,-1.,-1.)
	if _marked.has_area():
		var c := Vector2(_marked.get_center())
		var half := Vector2(_marked.size)*.5+Vector2.ONE*1.5
		area=Vector4(c.x,c.y,half.x,half.y)
	_assets.earth.set_shader_parameter("ink_box",area)
	_meadow._material.set_shader_parameter("ink_box",area)

func clear_changes() -> void:
	_cursor=0
	_prints.clear()
	_sync_ink()
	_collapse.clear()
	# Assembly keeps the dense indices and refreshes only changed poses.
	_dressing.restore()
	if _eye.is_finite():
		_dressing.refresh(_eye,_forward,_focus)
		# The camera may return only a few metres on restart. Restore the
		# old view immediately, then let the new view choose its own LOD
		# once, even inside the usual scenery and terrain refresh margins.
		_dressing.invalidate()
		_relief.quality(_level)

func tick(delta: float, eye: Vector3, vehicles: Array) -> void:
	_eye=eye
	var camera := get_viewport().get_camera_3d()
	if camera!=null:
		_forward=-camera.global_basis.z
		_focus=clampf(camera.fov/51.0,.31,1.)
	while _cursor<_land.changes.size():
		var record := _land.changes[_cursor]
		_prints.event(record)
		if record.op=="break":
			_collapse.event(record,eye)
			_dressing.changed_prop(record.id)
		_cursor+=1
	var center := _prints.center
	_prints.tick(delta,eye,vehicles)
	if center!=_prints.center:
		_assets.earth.set_shader_parameter("impression_center",_prints.center)
	_sync_ink()
	_meadow.tick(eye,_prints.center)
	_collapse.tick(delta)
	_relief.refresh(eye,_focus)
	_dressing.refresh(eye,_forward,_focus)
