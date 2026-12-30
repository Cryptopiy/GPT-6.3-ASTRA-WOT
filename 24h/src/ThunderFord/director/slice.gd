extends Node
## A frozen tank in two isolated worlds. The hull and all moving assemblies are
## the live game's meshes. The second pass is a stylised internal layout referred
## to the same hull, trunnion and gun transforms as the recorded shot.
const Tank=preload("res://garage/armour.gd")
const Ops=preload("res://director/operation.gd")
const PLATE=preload("res://interface/blue.gdshader")
const LENGTH:=Vector2i(920,852)
const SIZE:=8.8
const CREW:=Color("73dcdd")
const BELT:=Color("78948b")
const MECH:=Color("78cab4")
const FIRE:=Color("ec7460")
const GUN:=Color("c6b3e1")
const AMMO:=Color("edb967")
const ACTIVE:=Color("fff4cc")
# In an orthographic lens a shift along the view axis changes only depth.
# Keep the selected assembly in front, with its own surfaces still depth-tested.
const FOCUS_PASS:="""
shader_type spatial;
render_mode shadows_disabled, fog_disabled;
uniform vec3 tint : source_color;
uniform vec3 rim : source_color;
void vertex() {
	MODELVIEW_MATRIX[3].z += 10.0;
}
void fragment() {
	float edge = 1.0 - smoothstep(0.0, 0.48, abs(NORMAL.z));
	ALBEDO = mix(tint, rim, edge);
	ROUGHNESS = 0.78;
	EMISSION = ALBEDO * (0.3 + 0.32 * edge);
}
"""
var shell:SubViewport
var organs:SubViewport
var camera:Camera3D
var inside:Camera3D
var rig:Tank
var interior:Node3D
var cold:ShaderMaterial
var focus_pass:ShaderMaterial
var bits:Array[Node3D]=[]
var coatings:Array[StandardMaterial3D]=[]
var anchors:=PackedVector3Array()
var extent:=PackedVector3Array()
var model:=-1
var id:=-1
var moment:=-.12
var selected:=-1
var surface:Dictionary
var _specimen:Dictionary={}
var colors:Array[Color]=[]
var heading:=-1.14
var elevation:=.455
var zoom:=1.
var acquired:=false
var dirty:=true
var enabled:=false
var drag_now:=false
var down:=Vector2.ZERO
var moved:=false
var position3:=Vector3(0.,1.31,-.26)
var cube:BoxMesh
var ball:SphereMesh
var pipe:CylinderMesh
var arc:TorusMesh

func reset()->void:
	heading=-1.14
	elevation=.455
	zoom=1.
	acquired=false
	drag_now=false
	moved=false
	dirty=true
	selected=-1
	id=-1
	moment=-.12

func release()->void:
	drag_now=false
	moved=false
	id=-1
	acquired=false
	enabled=false
	surface={}
	if camera:camera.clear_current(false)
	if inside:inside.clear_current(false)
	if shell:shell.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if organs:organs.render_target_update_mode=SubViewport.UPDATE_DISABLED

func _layer(layer_name:String)->SubViewport:
	var v:=SubViewport.new()
	v.name=layer_name
	v.own_world_3d=true
	v.size=LENGTH
	v.transparent_bg=true
	v.msaa_3d=Viewport.MSAA_2X
	v.render_target_update_mode=SubViewport.UPDATE_DISABLED
	v.render_target_clear_mode=SubViewport.CLEAR_MODE_ALWAYS
	v.gui_disable_input=true
	v.audio_listener_enable_3d=false
	add_child(v)
	return v

func _lens(v:SubViewport)->Camera3D:
	var cam:=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.near=.1
	cam.far=58.
	cam.size=SIZE
	v.add_child(cam)
	cam.current=true
	return cam

func _initialize()->void:
	if shell:return
	shell=_layer("ArmourLayer")
	organs=_layer("CutawayLayer")
	camera=_lens(shell)
	inside=_lens(organs)
	var env:=Environment.new()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("c9ddf0")
	env.ambient_light_energy=.54
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color(0.,0.,0.,0.)
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	inside.environment=env
	camera.environment=env
	var key:=DirectionalLight3D.new()
	organs.add_child(key)
	key.basis=Basis.looking_at(Vector3(.5,-.83,.38).normalized(),Vector3.UP)
	key.light_color=Color("ffeedc")
	key.light_energy=1.12
	var fill:=DirectionalLight3D.new()
	organs.add_child(fill)
	fill.basis=Basis.looking_at(Vector3(-.62,-.43,-.65).normalized(),Vector3.UP)
	fill.light_color=Color("aacde0")
	fill.light_energy=.81
	cold=ShaderMaterial.new()
	cold.shader=PLATE
	focus_pass=ShaderMaterial.new()
	focus_pass.shader=Shader.new()
	focus_pass.shader.code=FOCUS_PASS
	focus_pass.set_shader_parameter("rim",ACTIVE)
	cube=BoxMesh.new()
	ball=SphereMesh.new()
	ball.radial_segments=16
	ball.rings=7
	pipe=CylinderMesh.new()
	pipe.radial_segments=16
	pipe.rings=1
	pipe.height=1.
	arc=TorusMesh.new()
	arc.inner_radius=.91
	arc.outer_radius=1.03
	arc.rings=52
	arc.ring_segments=10
	anchors.resize(13)
	for j in 13:
		var m:=StandardMaterial3D.new()
		m.roughness=.76
		m.metallic=.11
		m.emission_enabled=true
		m.emission_energy_multiplier=.07
		coatings.append(m)
		colors.append(CREW if j<4 else (BELT if j<6 else (MECH if j<8 else (GUN if j<11 else AMMO))))
	interior=Node3D.new()
	organs.add_child(interior)
	for i in 13:
		var part:=Node3D.new()
		part.name=Ops.CELL_NAMES[i]
		interior.add_child(part)
		bits.append(part)
	for i in 4:_member(i)
	_components()

func _solid(which:int,mesh:Mesh,center:Vector3,size:Vector3,rotation:=Vector3.ZERO,tint:Material=null)->MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.mesh=mesh
	part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.material_override=coatings[which] if tint==null else tint
	bits[which].add_child(part)
	part.transform=Transform3D(Basis.from_euler(rotation).scaled_local(size),center)
	return part

func _band(index:int,a:Vector3,b:Vector3,diam:float)->void:
	var mid:=(a+b)*.5
	var node:=_solid(index,pipe,mid,Vector3.ONE)
	node.basis=Basis(Quaternion(Vector3.UP,(b-a).normalized())).scaled_local(Vector3(diam,a.distance_to(b),diam))

func _member(i:int)->void:
	# Bent knees and forearms, compact radio headset with a padded helmet.
	_solid(i,ball,Vector3(0.,-.105,.044),Vector3(.441,.508,.308),Vector3(.02,0,0))
	_solid(i,ball,Vector3(0.,.059,.023),Vector3(.485,.216,.263))
	_solid(i,pipe,Vector3(.0,.164,.0),Vector3(.126,.11,.13))
	_solid(i,ball,Vector3(0.,.272,-.036),Vector3(.216,.269,.207))
	_solid(i,ball,Vector3(0.,.341,-.027),Vector3(.25,.167,.251))
	_solid(i,pipe,Vector3(0.,.35,-.044),Vector3(.26,.033,.276))
	for sym in [-1.,1.]:
		var shoulder:=Vector3(.19*sym,.043,.034)
		var elbow:=Vector3(.21*sym,-.155,-.058)
		var hand:=Vector3(.145*sym,-.092,-.244)
		var knee:=Vector3(.12*sym,-.354,-.262)
		_solid(i,pipe,Vector3(.111*sym,.268,-.006),Vector3(.103,.036,.104),Vector3(0,0,PI*.5))
		_band(i,shoulder,elbow,.115)
		_band(i,elbow,hand,.091)
		_solid(i,ball,elbow,Vector3.ONE*.114)
		_solid(i,ball,hand,Vector3.ONE*.083)
		_band(i,Vector3(.095*sym,-.259,.025),knee,.151)
		_band(i,knee,knee+Vector3(0,-.285,-.089),.108)
		_solid(i,ball,knee,Vector3.ONE*.141)

func _components()->void:
	# The actual tracks are in the hull pass. Only the selected / damaged
	# track gets a brighter pass, so it cannot mask the driver's position.
	for i in [4,5]:
		for j in 18:
			var z:float=-2.55+.3*j
			_solid(i,cube,Vector3(0.,-.455,z),Vector3(.4,.083,.24))
		for j in 6:
			var p:=Vector3(0.,.0,-2.22+.886*j)
			_solid(i,pipe,p,Vector3(.62,.163,.62),Vector3(0.,0.,PI*.5))
	for sym in [-1.,1.]:
		_band(6,Vector3(.35*sym,.0,.0),Vector3(1.21*sym,.0,.0),.247)
		_solid(6,cube,Vector3(.388*sym,.01,0.),Vector3(.357,.443,.53))
		_solid(7,cube,Vector3(.32*sym,.007,0.),Vector3(.481,.647,1.272),Vector3(0.,0.,sym*-.242))
		for i in 6:
			_solid(7,cube,Vector3(.335*sym,.342,-.583+i*.225),Vector3(.524,.127,.181),Vector3(0.,0.,sym*-.242))
		_band(7,Vector3(.185*sym,.401,-.526),Vector3(.185*sym,.401,.712),.106)
	_solid(6,pipe,Vector3.ZERO,Vector3(.724,.65,.69),Vector3(PI*.5,0.,0.))
	_solid(7,cube,Vector3(0.,-.251,0.),Vector3(1.,.247,1.48))
	_solid(7,pipe,Vector3(0.,0.,.804),Vector3(.762,.202,.762),Vector3(PI*.5,0,0))
	_solid(8,arc,Vector3.ZERO,Vector3(1.,1.4,1.))
	_solid(9,cube,Vector3.ZERO,Vector3(.41,.427,.785))
	for i in 3:
		_solid(9,cube,Vector3(0.,0.,i*.292-.281),Vector3(.49,.48,.116))
	_solid(10,pipe,Vector3.ZERO,Vector3(.162,2.21,.162),Vector3(PI*.5,0,0))
	for z in [-.51,.0,.51]:
		_solid(11,cube,Vector3(0.,0.,z),Vector3(.225,.76,.45))
		_solid(11,pipe,Vector3(0.,.393,z),Vector3(.154,.066,.154))
	for i in 7:
		for j in 2:
			var p:=Vector3((j-.5)*.154,-.014,(i-3.)*.176)
			_solid(12,pipe,p,Vector3(.138,.542,.138))
			_solid(12,ball,p+Vector3.UP*.275,Vector3(.128,.231,.128))
			_solid(12,pipe,p+Vector3.DOWN*.266,Vector3(.158,.048,.158))

func _armour(at:Dictionary)->void:
	# Running gear remembers the belt position at failure. A different
	# snapshot must not inherit a locked track, even on the same chassis.
	if model!=at.type or not is_same(_specimen,at):
		_specimen=at
		if rig:
			rig.visible=false
			rig.queue_free()
			rig=null
		model=at.type
		# The projection lab also runs with only the procedural interior.
		if FileAccess.file_exists(Tank.FILES[model]):
			rig=Tank.new()
			shell.add_child(rig)
			rig.setup(at.type,at.team,170,1)
	if not rig:return
	var copy:=at.duplicate(true)
	copy.pose=Transform3D.IDENTITY
	rig.sync(copy,.001,7.)
	for item in rig.find_children("*","GeometryInstance3D",true,false):
		var node:=item as GeometryInstance3D
		if node.name in [&"GroundContact",&"ChassisShadow"]:
			node.visible=false
			continue
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.material_override=cold
		if node.visible:
			var box:=node.get_aabb()
			for j in 8:extent.append(node.global_transform*box.get_endpoint(j))

func _fit(at:Dictionary)->void:
	var local:Transform3D=at.pose.affine_inverse()
	var swivel:Transform3D=local*at.turret
	var pivot:=swivel.basis
	var hinge:Basis=local.basis*at.gun.basis
	var muzzle:Vector3=local*at.muzzle
	var joint:Vector3=local*at.gun.origin
	# Keep the cutaway envelope even without the exterior meshes. Their
	# individual transformed bounds above also cover hatches and fittings.
	var body:=AABB(Vector3(-1.65,-.08,-3.15),Vector3(3.3,1.88,6.3))
	var head:=AABB(Vector3(-1.36,0.,-1.15),Vector3(2.72,1.48,2.72))
	extent.append(muzzle)
	extent.append(joint)
	for j in 8:
		extent.append(body.get_endpoint(j))
		extent.append(swivel*head.get_endpoint(j))
	for i in 13:
		var origin:Vector3=at.parts[Ops.CELL_NAMES[i]]
		var basis:=Basis.IDENTITY
		if i in [1,2,3]:basis=pivot
		elif i in [9,10]:basis=hinge
		bits[i].transform=Transform3D(basis,origin)
		anchors[i]=origin
		if i<4:anchors[i]+=Vector3.UP*.26
		if i==8:anchors[i]+=pivot*Vector3(-.16,.01,1.)
		if i in [4,5]:anchors[i].z=.93
		if i==10:
			var tube:=bits[i].get_child(0) as MeshInstance3D
			tube.position=hinge.inverse()*(joint.lerp(muzzle,.5)-origin)
			tube.scale.y=joint.distance_to(muzzle)
			anchors[i]=joint.lerp(muzzle,.62)
	surface=at

func _highlight(after:Dictionary,focus:int,hit:Dictionary)->void:
	for i in 13:
		var key:String=Ops.CELL_NAMES[i]
		var broken:bool=(after.crew[i]<0) if i<4 else after.faults.has(key) or (key=="fuel" and after.blaze>0.)
		var just_hit:bool=not hit.is_empty() and hit.parts.has(key)
		var tint:=colors[i]
		if i<4 and after.crew[i]!=i:tint=AMMO
		if broken or just_hit:tint=FIRE
		if i in [4,5]:bits[i].visible=i==focus or broken or just_hit
		coatings[i].next_pass=focus_pass if i==focus else null
		if i==focus:
			var spot:=tint.lerp(ACTIVE,.26 if not broken else .08)
			focus_pass.set_shader_parameter("tint",spot)
			coatings[i].albedo_color=spot
			coatings[i].emission=spot
			coatings[i].emission_energy_multiplier=.32
		else:
			coatings[i].albedo_color=tint.darkened(.06 if just_hit else .28)
			coatings[i].emission=tint
			coatings[i].emission_energy_multiplier=.15 if just_hit else .047
	selected=focus

func show_state(sample:Dictionary,after:Dictionary,record:Dictionary,focus:int)->void:
	_initialize()
	if not enabled:
		camera.make_current()
		inside.make_current()
	enabled=true
	var stamp:float=record.get("time",-1.)
	var plate:Dictionary=record.get("hit",{}).get("plate",after)
	if id!=sample.id or model!=sample.type or moment!=stamp or not acquired or not is_same(surface,sample) or not is_same(_specimen,plate):
		reset()
		# The two lenses use the same pose. The exterior, like the cutaway,
		# already shows the consequences of this particular impact.
		extent.clear()
		_armour(plate)
		_fit(sample)
		id=sample.id
		moment=stamp
		acquired=true
		if not record.is_empty():
			var point:Vector3=record.hit.entry
			extent.append(point)
			heading=atan2(point.x,-point.z)+.63
			elevation=.48
	focus=clampi(focus,0,anchors.size()-1)
	if selected!=focus:
		_highlight(after,focus,record.get("hit",{}))
		dirty=true
	if not dirty:return
	dirty=false
	var offset:=Vector3(sin(heading)*cos(elevation),sin(elevation),-cos(heading)*cos(elevation))
	var axes:=Basis.looking_at(-offset,Vector3.UP)
	var bounds:=Rect2()
	for point in extent:
		bounds=bounds.expand(Vector2(axes.x.dot(point),axes.y.dot(point)))
	var center:=axes.x*bounds.get_center().x+axes.y*bounds.get_center().y
	position3=center.lerp(anchors[focus],smoothstep(1.,1.86,zoom))
	# The top and bottom of the image carry the controls and zoom readout.
	var fit:=maxf(bounds.size.y/.78,bounds.size.x/(Vector2(LENGTH).aspect()*.90))
	camera.size=maxf(6.,fit)/zoom
	camera.transform=Transform3D(axes,position3+offset*17.)
	inside.size=camera.size
	inside.transform=camera.transform
	shell.render_target_update_mode=SubViewport.UPDATE_ONCE
	organs.render_target_update_mode=SubViewport.UPDATE_ONCE

func project(pos:Vector3,box:Rect2)->Vector2:
	return box.position+camera.unproject_position(pos)*box.size/Vector2(LENGTH)

func press(point:Vector2)->void:
	drag_now=true
	moved=false
	down=point

func orbit(point:Vector2,rel:Vector2)->void:
	if not drag_now:return
	if point.distance_squared_to(down)>12.:moved=true
	if not moved:return
	heading=wrapf(heading+rel.x*.011,-PI,PI)
	elevation=clampf(elevation+rel.y*.009,-.135,1.519)
	dirty=true

func zoom_by(change:int)->void:
	zoom=clampf(zoom*pow(1.17,change),.71,2.6)
	dirty=true

func overview_box(box:Rect2)->Rect2:
	return Rect2(box.end.x-194.,box.position.y+6.,185.,32.)

func plot_box(box:Rect2)->Rect2:
	return box.grow_individual(-6.,-46.,-6.,-40.)

func _surface_pick(pixel:Vector2)->int:
	# Reuse the four primitive meshes, without adding bodies to either world.
	var origin:=camera.project_ray_origin(pixel)
	var end:=origin+camera.project_ray_normal(pixel)*camera.far
	var nearest:=INF
	var found:=-1
	for i in bits.size():
		if not bits[i].visible:continue
		for part:MeshInstance3D in bits[i].get_children():
			var local:=part.global_transform.affine_inverse()
			var mesh:=part.mesh.generate_triangle_mesh()
			var hit:=mesh.intersect_segment(local*origin,local*end)
			if hit.is_empty():continue
			if i==selected:return i
			var depth:=origin.distance_squared_to(part.global_transform*hit.position)
			if depth<nearest:
				nearest=depth
				found=i
	return found

func pick(at:Vector2,box:Rect2)->int:
	var best:=28.
	var which:=-1
	if not acquired:return -1
	# The controller routes all left releases inside this pane through pick().
	var overview:=overview_box(box)
	if overview.has_point(at) and overview.has_point(down):
		reset()
		return -1
	if not plot_box(box).has_point(at):return -1
	for i in 13:
		var d:=project(anchors[i],box).distance_to(at)
		if d<best:
			which=i
			best=d
	if best<9.:return which
	var solid:=_surface_pick((at-box.position)*Vector2(LENGTH)/box.size)
	return solid if solid>=0 else which
