extends SceneTree

## Standalone regression checks. --render additionally captures and times the
## same paths on GL Compatibility. --full uses the production survey and rigs.
const Stage = preload("res://valley/stage.gd")
const Land = preload("res://valley/land.gd")
const Workshop = preload("res://valley/workshop.gd")
const Prints = preload("res://valley/prints.gd")
const Meadow = preload("res://valley/meadow.gd")
const Vehicle = preload("res://forces/vehicle.gd")
const Armour = preload("res://garage/armour.gd")
const S = preload("res://valley/scenery.gd")
const DT := 1./30.
const FRAMES := 80
const NAMES := ["m36","t52"]
const LEGS := ["turn","ford","bridge"]

var errors := 0
var checks := 0
var stage: Stage
var world: Land
var camera: Camera3D
var folder: String
var full := false
var tanks: Array[Armour]=[]
var shore := -18.

# In-memory test survey for the source-only archive. Keep the real height,
# water, driving, impact and reset code. Never write to res:// or fake a .bin.
class Survey extends Land:
	func _init() -> void:
		_fixed.resize(CELLS*CELLS)
		_breakable.resize(CELLS*CELLS)
		_left.resize(SIZE)
		_left.fill(640.)
		_right.resize(SIZE)
		_right.fill(-640.)
		_surface.resize(SIZE*SIZE)
		_surface.fill(100)
		var fence := S.new(0,PackedFloat32Array([S.FENCE,23.,265.,DECK,1.8,.15,1.35,0.,0.,0.]))
		props=[fence]
		_breakable[_slot(fence.p)].append(fence)

	func bed(p: Vector2) -> float:
		return clampf((absf(p.y)-18.)*DECK/14.,-1.625,DECK)

func _check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		if errors<16:push_error(label)

func _solid(color: Color, size: int=8) -> Image:
	var img := Image.create(size,size,false,Image.FORMAT_RGBA8)
	img.fill(color)
	return img

func _layers(images: Array[Image]) -> Texture2DArray:
	var tex := Texture2DArray.new()
	for img in images:
		if not img.has_mipmaps():img.generate_mipmaps()
	_check(tex.create_from_images(images)==OK,"Texture array")
	return tex

func _maps(assets: Workshop, land: Survey) -> void:
	var height := _solid(Color.BLACK,Land.SIZE)
	var field := _solid(Color(.52,.52,.29,0.),Land.SIZE)
	var cover := _solid(Color(.12,.55,0.,.92),Land.SIZE)
	field.fill_rect(Rect2i(636,0,9,Land.SIZE),Color(.58,.47,.32,.71))
	cover.fill_rect(Rect2i(635,0,11,Land.SIZE),Color(0.,0.,0.,.92))
	for z in Land.SIZE:
		var p := Vector2(0,z-Land.SPAN)
		var h := land.bed(p)
		var n := (land.bed(p-Vector2.DOWN*.5)-land.bed(p+Vector2.DOWN*.5))/2.833
		var code := roundi((h+8.)*900.)
		var row := Rect2i(0,z,Land.SIZE,1)
		height.fill_rect(row,Color8(code>>8,code&255,128,roundi((.5+n)*255.)))
		if h<.45:cover.fill_rect(row,Color(0.,0.,.81,.96))
	assets.contour=ImageTexture.create_from_image(height)
	field.generate_mipmaps()
	cover.generate_mipmaps()
	assets.harvest=ImageTexture.create_from_image(cover)
	var loam := _solid(Color(.51,.47,.42,1.))
	var grain := _solid(Color(.5,.5,.74,1.))
	assets.earth=assets.material(preload("res://valley/earth.gdshader"),{
		"contours":assets.contour,"harvest":assets.harvest,"field":ImageTexture.create_from_image(field),
		"loam":_layers([loam,loam,loam]),"furrows":_layers([grain,grain,grain])
	})
	var bank := Image.create(8,2,false,Image.FORMAT_RGBA8)
	for side in 2:
		bank.fill_rect(Rect2i(0,side,8,1),Color(.5+(side*2-1)*18./128.,.1,.19,.58))
	var waves := _solid(Color.BLACK,64)
	var grass := _solid(Color(.51,.47,.25,0.),64)
	var tread := _solid(Color(.21,.16,.1,.6),64)
	var ring := _solid(Color(0.,0.,0.,0.),64)
	for y in 64:
		for x in 64:
			var uv := Vector2(x,y)/64.
			var a := sin(TAU*(uv.x*3.+uv.y*4.))
			var b := cos(TAU*(uv.x*2.-uv.y*7.))
			waves.set_pixel(x,y,Color(.5+.16*a,.5+.14*b,.5+.1*a,.5+.06*b))
			var r := uv.distance_to(Vector2(.5,.5))
			ring.set_pixel(x,y,Color(.75,.79,.7,1.-smoothstep(.004,.042,absf(r-.42))))
			if y%16<4:tread.set_pixel(x,y,Color(.12,.09,.07,.95))
	var rng := RandomNumberGenerator.new()
	rng.seed=410
	for j in 96:
		var x := rng.randi_range(0,63)
		var drift := rng.randf_range(-.24,.24)
		var tint := rng.randf_range(.7,1.)
		for y in range(rng.randi_range(0,45),64):
			grass.set_pixel(clampi(x+roundi((64-y)*drift),0,63),y,Color(.62*tint,.57*tint,.24*tint))
	var leaves: Array[Image]=[]
	for i in 22:leaves.append(grass)
	assets.foliage=_layers(leaves)
	assets.residue=_layers([tread,tread,tread,tread,tread,tread,ring,tread,tread])
	waves.generate_mipmaps()
	var sky := _solid(Color(.66,.73,.79),64)
	sky.generate_mipmaps()
	assets.sky_map=ImageTexture.create_from_image(sky)
	assets.clouds=assets.material(preload("res://valley/cloudbank.gdshader"),{"dome":assets.sky_map})
	assets.water=assets.material(preload("res://valley/current.gdshader"),{
		"wavelets":ImageTexture.create_from_image(waves),"bank_profile":ImageTexture.create_from_image(bank),
		"contours":assets.contour,"dome":assets.sky_map
	})
	assets.leafy=assets.material(preload("res://valley/leaves.gdshader"),{})
	assets.painted=assets.material(preload("res://valley/facing.gdshader"),{})

func _beam(assets: Workshop, at: Vector3, dims: Vector3, angle: float=0.) -> void:
	var b := Basis(Vector3.RIGHT,angle).scaled_local(dims)
	assets.placements.append_array(PackedFloat32Array([0,0,0,5,b.x.x,b.x.y,b.x.z,b.y.x,b.y.y,b.y.z,
		b.z.x,b.z.y,b.z.z,at.x,at.y,at.z,1.,1.,1.,1.]))

func _fixture() -> void:
	var land := Survey.new()
	world=land
	var assets := Workshop.new()
	_maps(assets,land)
	var box := ArrayMesh.new()
	box.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,BoxMesh.new().get_mesh_arrays())
	var metal := StandardMaterial3D.new()
	metal.albedo_color=Color(.31,.33,.29)
	box.surface_set_material(0,metal)
	for j in 6:
		assets.models.append(box)
		assets.names.append("debris%d"%j)
		assets.triangles.append(12)
	assets.placements=PackedFloat32Array([0,0,0,2,3.6,0,0,0,1.35,0,0,0,.15,23,3.925,265,1,1,1,1])
	# Calibration geometry for comparing reflected and physical truss positions.
	_beam(assets,Vector3(0,2.93,0),Vector3(18.1,.64,64))
	for x in [-8.68,8.68]:
		for h in [4.05,9.91]:_beam(assets,Vector3(x,h,0),Vector3(.35,.38,63.2))
		for j in 9:
			_beam(assets,Vector3(x,6.67,(j-4)*7.9),Vector3(.36,6.85,.35))
			if j<8:
				_beam(assets,Vector3(x,7.055,(j-3.5)*7.9),Vector3(.34,.31,9.69),(-1. if j%2==0 else 1.)*atan2(5.61,7.9))
	_mount_fixture(assets)

# Allow other lab scenes to add calibration meshes before the one real
# Stage setup. The track tests keep exactly the same survey and placements.
func _mount_fixture(assets: Workshop) -> void:
	stage=Stage.new()
	root.add_child(stage)
	stage._build(world,assets,1)

func _reset() -> void:
	world.reset()
	stage.clear_changes()
	for model in tanks:model.visible=false

func _sample(v: Vehicle, leg: int, metres: float) -> Dictionary:
	# Fixed axle path so chassis, frame rate and graphics quality cannot move
	# the camera or alter the test. The simulation's drive() is checked separately.
	v.yaw=0.
	if leg==0:
		v.yaw=-metres/24.
		v.p=Vector2(14.-24.*cos(v.yaw),196.+24.*sin(v.yaw))
	elif leg==1:
		v.p=Vector2(-345.,shore+8.-metres)
	else:
		v.p=Vector2(0.,25.-metres)
	v.belts=Vector2.ONE*metres+Vector2(-1.,1.)*Vehicle.HALF_GAUGE*v.yaw
	v.speed=9.
	v.ground(world,true)
	v.articulate()
	var s := v.snapshot()
	s.wet=world.wet(v.p)
	return s

func _ink(p: Vector2) -> Color:
	var tr := stage._prints
	var px := Vector2i((p*Prints.SCALE).floor())-tr._origin
	return tr._pressure.get_pixelv(px)

func _state(p: Vector2, distance_m: float, yaw: float=0., model: int=0) -> Dictionary:
	var at := Vector3(p.x,world.height(p),p.y)
	return {"id":0,"active":true,"live":true,"type":model,"pose":Transform3D(Basis(Vector3.UP,yaw),at),
		"belts":Vector2.ONE*distance_m+Vector2(-1.,1.)*Vehicle.HALF_GAUGE*yaw,"yaw":yaw}

func _joins(model: int) -> void:
	var pool := stage._prints._treads
	var last := [Vector2.INF,Vector2.INF]
	var rail := [Vector2.INF,Vector2.INF]
	var phase := Vector2.ZERO
	var joins := 0
	for i in pool.used:
		var m := pool.mm.get_instance_transform(i)
		var data := pool.mm.get_instance_custom_data(i)
		var mid := Vector2(m.origin.x,m.origin.z)
		var k := 0 if mid.distance_to(Vector2(14.,196.))>24. else 1
		var step := Vector2(m.basis.z.x,m.basis.z.z)
		var side := Vector2(m.basis.x.x,m.basis.x.z)
		_check(absf(side.length()-(.796 if model==1 else .74))<.001,"Shoe width with feather")
		if last[k]!=Vector2.INF:
			joins+=1
			_check((mid-step*.5).distance_to(last[k])<.001,"Ribbon gap")
			_check(side.distance_to(rail[k])<.001,"Mismatched cross-section")
			_check(absf(data.b-phase[k])<.002,"Texture phase reset")
		last[k]=mid+step*.5
		rail[k]=side.rotated(data.a)
		phase[k]=fposmod(data.b+step.length(),8.*Prints.SHOE)
	_check(joins>40 and not Vector2.INF in last,"Both ribbons on GL")

func _turns(model: int, graphics: bool) -> void:
	_reset()
	var tr := stage._prints
	var eye := Vector3(-4,8,186)
	var v := Vehicle.new(0,model,0,Vector2.ZERO,0.,"player",1)
	for i in range(FRAMES+1):
		tr.tick(DT,eye,[_sample(v,0,i*.3)])
	tr.tick(DT,eye,[v.snapshot()])
	_check(tr._treads.used>44,"Missing turn geometry")
	for j in 241:
		var arm := Vector2.LEFT.rotated(j/240.)
		var center := Vector2(14.,196.)+arm*24.
		_check(_ink(center).r<.04,"Grass between tracks crushed")
		for side in [-1.,1.]:
			var ink := _ink(center+arm*Vehicle.HALF_GAUGE*float(side))
			_check(ink.r>.75,"Gap along arc at %d"%j)
			var dir := Vector2(ink.g,ink.b)*2.-Vector2.ONE*ink.r
			_check(dir.dot(Vector2(-arm.y,arm.x))>.7,"Bent grass direction")
	if graphics:_joins(model)
	var original := tr._pressure.get_data()
	var marked := tr.marked
	_check(marked.has_area(),"Empty track bounds on turn")
	tr.tick(DT,Vector3(400,1,400),[])
	_check(not tr.marked.has_area(),"Off-screen ink still affects the whole meadow")
	tr.tick(DT,eye,[])
	_check(marked==tr.marked,"Recenter changed track bounds")
	_check(original==tr._pressure.get_data(),"Recenter changed pressure")
	# A stationary pivot moves the two sides in opposite directions.
	tr.clear()
	var pivot := Vector2(-4,186)
	for i in 65:
		var theta := i*PI/128.
		tr.tick(DT,eye,[_state(pivot,0.,theta,model)])
	tr.tick(DT,eye,[_state(pivot,0.,PI*.5,model)])
	for j in 33:
		var r := Vector2.RIGHT.rotated(-j*PI/64.)*Vehicle.HALF_GAUGE
		_check(_ink(pivot+r).r>.75 and _ink(pivot-r).r>.75,"Pivot gap")
	_check(_ink(pivot).r==0.,"Pivot crossed centre")
	tr.clear()
	for j in 20:
		tr.tick(DT,eye,[_state(pivot+Vector2.DOWN*j*.18,-j*.18,0.,model)])
	_check(_ink(pivot+Vector2(1.265,1.4)).b>.94,"Reverse pressure direction")

func _interruptions() -> void:
	_reset()
	var tr := stage._prints
	var eye := Vector3(-20,8,130)
	var p := Vector2(-20,130)
	var s := _state(p,0.)
	for i in 4:tr.tick(DT,eye,[s])
	_check(tr._treads.used==0,"Idle vehicle")
	tr.tick(DT,eye,[_state(p+Vector2.UP*.6,.6)])
	var count := tr._treads.used
	_check(count==2,"First pair")
	tr.tick(DT,eye,[_state(p+Vector2.UP*4.6,.6)])
	tr.tick(DT,eye,[_state(p+Vector2.UP*33.,33.)])
	tr.tick(DT,eye,[])
	tr.tick(DT,eye,[_state(p+Vector2.UP*33.6,33.6)])
	s=_state(p+Vector2.UP*34.2,34.2)
	s.active=false
	tr.tick(DT,eye,[s])
	s.active=true
	tr.tick(DT,eye,[s])
	_check(tr._treads.used==count,"Movement connected across a gap")
	_check(_ink(p+Vector2(1.265,-2.3)).r==0.,"Phantom pressure")
	s.live=false
	for i in 3:tr.tick(DT,eye,[s])
	_check(tr._silt.used==1,"Wreck stamped more than once")
	tr.clear()
	# Force a wrap without filling thousands of slots. Only the two
	# oldest strips may be removed, including from the clipped mask.
	tr._treads.limit=6
	for i in 5:tr.tick(DT,eye,[_state(p+Vector2.UP*(.75*i),.75*i)])
	_check(tr._treads.used==6 and tr._treads.cursor==2,"History wrap")
	for x in [-1.265,1.265]:
		_check(_ink(p+Vector2(x,-.125)).r<.04,"Expired contact survived")
		_check(_ink(p+Vector2(x,-1.2)).r>.75,"Neighbour erased on eviction")
	tr.clear()
	tr._treads.limit=Prints.TRAIL

func _water_checks(model: int) -> void:
	_reset()
	var tr := stage._prints
	var eye := Vector3(-345,5,-18)
	var v := Vehicle.new(0,model,0,Vector2.ZERO,0.,"player",1)
	for i in 25:tr.tick(DT,eye,[_sample(v,1,.3*i)])
	_check(tr._treads.used==0 and tr._blocks.is_empty(),"Submerged soil")
	_check(tr._ripples.used>=2,"No independent wakes")
	for j in range(25,32):tr.tick(DT,eye,[_sample(v,1,.3*j)])
	_check(tr._treads.used>=2 and tr._belts[0].remaining>4.,"No damp exit")
	for side in [-1.,1.]:
		var x := -345.+float(side)*Vehicle.HALF_GAUGE
		_check(_ink(Vector2(x,shore+.375)).r==0.,"Pressure under water")
		_check(_ink(Vector2(x,shore-.375)).r>.75,"Missing bank contact")
	for j in range(32,75):tr.tick(DT,eye,[_sample(v,1,.3*j)])
	_check(tr._belts[0].remaining==0. and tr._belts[1].remaining==0.,"Runout did not dry")
	tr.tick(2.3,eye,[])
	for record in tr._foam:_check(record.is_empty(),"Expired wake")
	_check(tr._ripples.mm.visible_instance_count==0,"Expired wake still drawn")
	tr.clear()
	# Straddle a bank obliquely, then teleport while carrying water.
	for j in 7:
		var point := Vector2(-345.,-16.8)+Vector2(-.2,-.2)*j
		tr.tick(DT,eye,[_state(point,.28284*j,PI*.25,model)])
	_check(tr._belts[0].wet!=tr._belts[1].wet,"One side wetted the other")
	var used := tr._treads.used
	tr.tick(DT,eye,[_state(Vector2(-345.,-28.),0.,0.,model)])
	_check(tr._treads.used==used and tr._belts[0].remaining==0. and tr._belts[1].remaining==0.,"Wet teleport")
	tr.clear()
	for j in 33:tr.tick(DT,Vector3(0,5,17),[_sample(v,2,.3*j)])
	_check(tr._treads.used>0 and tr._blocks.is_empty() and tr._ripples.used==0,"Bridge treated as ford")

func _physical(model: int) -> void:
	_reset()
	var v := Vehicle.new(0,model,0,Vector2(-40.,170.),0.,"player",1)
	v.ground(world,true)
	var pairs := PackedVector2Array()
	var eye := Vector3(-40.,9.,155.)
	for j in 240:
		v.drive(world,1./60.,{"throttle":1.,"steer":.62 if j>63 else 0.})
		if j%2==1:
			stage._prints.tick(DT,eye,[v.snapshot()])
			if j%8==7:
				for x in [-Vehicle.HALF_GAUGE,Vehicle.HALF_GAUGE]:
					var contact: Vector3=v.pose*Vector3(x,0.,0.)
					pairs.append(Vector2(contact.x,contact.z))
	stage._prints.tick(DT,eye,[v.snapshot()])
	_check(v.p.distance_to(v.spawn)>16. and v.belts.y>v.belts.x,"Vehicle did not steer")
	for p in pairs:_check(_ink(p).r>.73,"Suspension contact missed")

func _restart(graphics: bool) -> void:
	_reset()
	var tr := stage._prints
	var blank := tr._pressure.get_data()
	var fence := world.props[0]
	var eye := Vector3(fence.p.x,7.,fence.p.y+8.)
	var upright := stage._dressing.pose(0)
	var batch := stage._dressing._batches[0]
	for settled in [false,true]:
		stage.tick(DT,eye,[_state(fence.p,0.)])
		world.impact({"id":0,"p":upright.origin,"kind":"wood","n":Vector3.RIGHT},1.,Vector3.FORWARD)
		world.impact({"id":-1,"p":upright.origin,"kind":"soil","n":Vector3.UP},1.,Vector3.DOWN)
		world.impact({"id":-1,"p":Vector3(-345,0,0),"kind":"water"},1.,Vector3.DOWN)
		stage.tick(DT,eye,[_state(fence.p+Vector2.UP*.6,.6)])
		_check(fence.down and not stage._collapse._in_flight.is_empty(),"Missing falling prop")
		if settled:
			stage.tick(1.,eye,[])
			_check(not stage._dressing.pose(0).is_equal_approx(upright),"Prop did not settle")
			if graphics:_check(not batch.mesh.get_instance_transform(0).is_equal_approx(upright),"Unchanged render batch")
		_check(tr._pressure.get_data()!=blank and tr._silt.used>0 and tr._ripples.used>0,"Missing effects")
		for pool: Prints.Pool in [tr._treads,tr._chips,tr._silt,tr._ripples]:
			_check(pool.item.visible==(pool.used>0),"Effect visibility out of sync")
		var box: Vector4=stage._assets.earth.get_shader_parameter("ink_box")
		_check(box.z>0. and box.w>0. and box==stage._meadow._material.get_shader_parameter("ink_box"),"Mismatched pressure bounds")
		_reset()
		_check(not tr.marked.has_area() and stage._assets.earth.get_shader_parameter("ink_box").z<0.,"Stale track bounds")
		_check(not fence.down and world.changes.is_empty() and stage._cursor==0,"Stale simulation")
		_check(stage._dressing.pose(0).is_equal_approx(upright),"Logical pose")
		_check(stage._collapse._in_flight.is_empty() and stage._collapse._jobs.is_empty(),"Old debris")
		_check(tr._pressure.get_data()==blank and tr._blocks.is_empty() and tr._belts.is_empty(),"Stale pressure")
		for pool: Prints.Pool in [tr._treads,tr._chips,tr._silt,tr._ripples]:
			_check(pool.used==0 and pool.mm.visible_instance_count==0,"Pool not cleared")
			_check(not pool.item.visible,"An empty effect is still visible")
		if graphics:
			_check(batch.mesh.get_instance_transform(0).is_equal_approx(upright),"Rendered pose")
			_check(batch.mesh.get_instance_custom_data(0).is_equal_approx(Color.WHITE),"Rendered tint")
			_check(tr.stamp.get_image().get_data()==blank,"Stale pressure texture")

func _coverage() -> void:
	var grass := stage._meadow
	for q in 3:
		stage.quality(q)
		var previous := {}
		for offset: Vector2 in [Vector2(6.99,6.99),Vector2(7.01,7.01),Vector2(-6.99,-6.99),Vector2(-7.01,-7.01)]:
			grass.tick(Vector3(offset.x,5.,offset.y),Vector2.ZERO)
			for mm: MultiMesh in [grass._a,grass._b]:
				var reach: float=Meadow.NEAR[q] if mm==grass._a else Meadow.FAR[q]
				var points := {}
				for k in mm.visible_instance_count:
					var m := mm.get_instance_transform(k)
					var p := Vector2(m.origin.x,m.origin.z)
					points[p]=true
					var key := Vector3(p.x,reach,p.y)
					var info := [m,mm.get_instance_custom_data(k)]
					if previous.has(key):_check(previous[key]==info,"Grass seed changed on turn")
					previous[key]=info
				for x in range(-6,7):
					for z in range(-6,7):
						var p := Vector2(x,z)*Meadow.WIDTH
						var d := ((p-offset).abs()-Vector2.ONE*Meadow.WIDTH*.5).max(Vector2.ZERO)
						if d.length()<reach:_check(points.has(p),"Missing grass tile at q%d"%q)
	stage.quality(1)

func _load_full() -> bool:
	for name in ["river","contours","harvest","clouds","canopy","residue","furrows","field","loam",
		"wavelets","banks","joinery","grain","craft"]:
		if not FileAccess.file_exists("res://valley/"+name+".bin"):
			push_error("--full requires valley/"+name+".bin")
			return false
	for name in ["foundry","stencil","swift","tusk"]:
		if not FileAccess.file_exists("res://garage/"+name+".dat"):
			push_error("--full requires garage/"+name+".dat")
			return false
	stage.free()
	world=Land.new()
	stage=Stage.new()
	root.add_child(stage)
	stage.setup(world,1)
	for k in 2:
		var tank := Armour.new()
		root.add_child(tank)
		tank.setup(k,0,170,1)
		tank.visible=false
		tanks.append(tank)
	shore=0.
	while shore>-58. and world.wet(Vector2(-345.,shore)):shore-=.125
	_check(shore<0. and shore>-58.,"Western ford exit not found")
	return errors==0

func _draw() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func _capture(tag: String) -> Image:
	await _draw()
	await _draw()
	var picture := root.get_texture().get_image()
	_check(picture!=null and not picture.is_empty(),"Empty frame "+tag)
	if picture!=null:
		_check(picture.get_size()==root.size,"Frame size "+tag)
		_check(picture.save_png(folder.path_join(tag+".png"))==OK,"Writing "+tag)
	return picture

func _seams() -> void:
	# Keep the optical camera fixed. Only the tile selector crosses the
	# corner, so any changed pixel is a tile popping in or dropping out.
	var pos := Vector3(6.9999,6.65,188.9999)
	camera.look_at_from_position(pos,Vector3(28.,3.5,210.))
	for q in 3:
		stage.quality(q)
		stage.tick(DT,pos,[])
		var first := await _capture("grass_q%d_a"%q)
		stage._meadow.tick(pos+Vector3(.0002,0.,.0002),stage._prints.center)
		var next := await _capture("grass_q%d_b"%q)
		_check(first.get_data()==next.get_data(),"Visible grass seam at q%d"%q)
	stage.quality(1)

func _advance(v: Vehicle, leg: int, i: int, follow: bool) -> void:
	var s := _sample(v,leg,i*.3)
	if follow:
		var p := v.pose.origin
		var back := Vector3(sin(v.yaw),0.,cos(v.yaw))
		if leg==2:
			camera.look_at_from_position(Vector3(-18.,5.,25.-i*.42),Vector3(4.,3.,9.-i*.21))
		else:
			var eye := p+Vector3(4.4,5.4,0.)+back*10.5
			eye.y=maxf(eye.y,4.6)
			camera.look_at_from_position(eye,p+back*2.6+Vector3.UP*.38)
	if full:
		var tank := tanks[v.type]
		tank.visible=true
		tank.sync(s,DT,camera.position.distance_to(v.pose.origin))
	stage.tick(DT,camera.position,[s])

func _photos() -> void:
	# Hold wind and waves at the same shader time in all three frames.
	Engine.time_scale=0.
	camera.fov=51.
	if not full:await _seams()
	for leg in 2:
		if leg==0:
			var h := world.height(Vector2(-6.,185.))
			camera.look_at_from_position(Vector3(-3.,h+8.8,201.),Vector3(-6.,h+.22,185.))
		else:
			camera.look_at_from_position(Vector3(-340.,5.2,shore+8.3),Vector3(-345.,1.,shore-.8))
		for k in 2:
			_reset()
			stage.tick(DT,camera.position,[])
			var prefix := "%s_%s_"%[NAMES[k],LEGS[leg]]
			var before := await _capture(prefix+"before")
			var v := Vehicle.new(0,k,0,Vector2.ZERO,0.,"player",1)
			for i in range(FRAMES+1 if leg==0 else 49):_advance(v,leg,i,false)
			var after := await _capture(prefix+"after")
			_check(before.get_data()!=after.get_data(),"No visible tracks "+prefix)
			_reset()
			stage.tick(DT,camera.position,[])
			var clean := await _capture(prefix+"reset")
			_check(clean.get_data()==before.get_data(),"Reset frame differs "+prefix)
			print("CAPTURE ",prefix," ",clean.get_size()," reset=",clean.get_data()==before.get_data())
	camera.fov=54.
	for side in [-1.,1.]:
		var left: bool=side<0.
		var eye := Vector3(-13.,5.3,30.) if left else Vector3(32.,4.1,-15.)
		var target := Vector3(5.,3.,-2.) if left else Vector3(-20.,2.,15.)
		camera.look_at_from_position(eye,target)
		stage.tick(DT,eye,[])
		await _capture("bridge_west" if left else "bridge_east")
	Engine.time_scale=1.

func _pass(timed: bool) -> PackedFloat64Array:
	var samples := PackedFloat64Array()
	for leg in 3:
		_reset()
		var v := Vehicle.new(0,leg%2,0,Vector2.ZERO,0.,"player",1)
		_advance(v,leg,0,true)
		await _draw()
		var last := Time.get_ticks_usec()
		for j in range(1,FRAMES+1):
			_advance(v,leg,j,true)
			await _draw()
			var now := Time.get_ticks_usec()
			if timed:samples.append((now-last)*.001)
			last=now
	return samples

func _benchmark() -> void:
	var log_file := FileAccess.open(folder.path_join("frames.tsv"),FileAccess.WRITE)
	if log_file==null:
		_check(false,"Cannot write frame timings")
		return
	log_file.store_line("quality\tleg\tframe\tms")
	camera.fov=54.
	for q in 3:
		stage.quality(q)
		for tank in tanks:tank.detail(q)
		print("WARMUP q",q," ",3*FRAMES," frames")
		await _pass(false)
		var values := await _pass(true)
		var n := values.size()
		_check(n==3*FRAMES and root.size==DisplayServer.window_get_size(),"Timing dimensions")
		for i in n:
			log_file.store_line("%d\t%s\t%d\t%.3f"%[q,LEGS[i/FRAMES],i%FRAMES+1,values[i]])
		log_file.flush()
		values.sort()
		var median := (values[n/2-1]+values[n/2])*.5
		print("TRACKS q%d %s n=%d median=%.3f ms p95=%.3f ms"%[q,root.size,n,median,values[ceili(n*.95)-1]])
	log_file.close()

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var render := "--render" in args or "--shots" in args
	var graphics := DisplayServer.get_name()!="headless"
	full="--full" in args
	if (render and not graphics) or (full and not render):
		push_error("Use --render or --shots with a graphics display for captures and --full")
		quit(2)
		return
	_fixture()
	for model in 2:
		_turns(model,graphics)
		_water_checks(model)
		_physical(model)
	_interruptions()
	_restart(graphics)
	if graphics:_coverage()
	print("TRACKS checks=",checks," errors=",errors)
	if render and errors==0:
		Engine.max_fps=0
		camera=Camera3D.new()
		root.add_child(camera)
		camera.near=.095
		camera.far=2900.
		camera.current=true
		var method := RenderingServer.get_current_rendering_method()
		_check(method=="gl_compatibility","Use --rendering-method gl_compatibility")
		folder=ProjectSettings.globalize_path("user://tf4-"+("full" if full else "fixture"))
		_check(DirAccess.make_dir_recursive_absolute(folder)==OK,"Capture directory")
		print("TRACKS ","full" if full else "fixture"," ",method," ",root.size," ",folder)
		if full and not _load_full():errors+=1
		if errors==0:
			await _photos()
			if "--render" in args and errors==0:await _benchmark()
	if graphics:await _draw()
	for tank in tanks:tank.queue_free()
	stage.queue_free()
	if camera:camera.queue_free()
	await process_frame
	print("TRACKS_COMPLETE checks=",checks," errors=",errors)
	quit(1 if errors else 0)
