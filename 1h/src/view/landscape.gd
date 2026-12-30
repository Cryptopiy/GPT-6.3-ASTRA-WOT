extends Node3D
const PropsView=preload("res://view/props.gd")
const Wear=preload("res://view/wear.gd")
var scenery:=PropsView.new()
var wear:=Wear.new()
const Field=preload("res://sim/field.gd")
const Geo=preload("res://view/geometry.gd")
const SOIL=preload("res://art/soil.png")
const GRAIN=preload("res://art/grain.png")
const SURFACE=preload("res://art/stone.png")
const LEAVES=preload("res://art/leaves.png")
const MEADOW=preload("res://art/meadow.png")
const GROUND=preload("res://shaders/land.gdshader")
const CLOUDS=preload("res://shaders/sky.gdshader")
const LEAF=preload("res://shaders/foliage.gdshader")
const BUILD=preload("res://shaders/masonry.gdshader")
var field
var masonry:ShaderMaterial
var crown:ShaderMaterial
var grass:ShaderMaterial
var sun:DirectionalLight3D
var environment:Environment
var sail:Node3D
var grass_root:Node3D
var grass_chunks:Dictionary={}
var chunk_queue:Array[Vector2i]=[]
var current_chunk:=Vector2i(400,400)
var rng:=RandomNumberGenerator.new()
var blocks:Dictionary={}
var dark_patch:Texture2D
var high:=true
var painted:Image
var ground_material:ShaderMaterial
var river_material:ShaderMaterial
var ripple:=Vector3(0,0,9.)
const Valley=Field.Valley

func make(world,pretty:=true)->void:
	name="Долина"
	field=world
	high=pretty
	rng.seed=982172
	masonry=ShaderMaterial.new()
	masonry.shader=BUILD
	masonry.set_shader_parameter("pattern",SURFACE)
	crown=ShaderMaterial.new()
	crown.shader=LEAF
	crown.set_shader_parameter("mask_tex",LEAVES)
	grass=ShaderMaterial.new()
	grass.shader=LEAF
	grass.set_shader_parameter("mask_tex",MEADOW)
	grass.set_shader_parameter("blades",1.0)
	grass.set_shader_parameter("sway",.081)
	grass.set_shader_parameter("end_distance",68.0 if high else 40.0)
	_light()
	_terrain()
	add_child(scenery)
	scenery.make(field,masonry,crown)
	_town()
	_waterway()
	_roadsides()
	_groves()
	_flush()
	grass_root=Node3D.new()
	grass_root.name="Луг"
	add_child(grass_root)
	set_quality(high)

func set_quality(pretty:bool)->void:
	high=pretty
	scenery.set_quality(high)
	sun.directional_shadow_max_distance=105.0 if high else 62.0
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if high else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	grass.set_shader_parameter("end_distance",68.0 if high else 40.0)
	for b in grass_chunks.values():
		if is_instance_valid(b):b.queue_free()
	grass_chunks.clear()
	chunk_queue.clear()
	current_chunk=Vector2i(400,400)
	if is_inside_tree():
		get_viewport().msaa_3d=Viewport.MSAA_2X if high else Viewport.MSAA_DISABLED

func _light()->void:
	var we:=WorldEnvironment.new()
	environment=Environment.new()
	we.environment=environment
	var dir:=Vector3(-.715,.514,-.484).normalized()
	var heavens:=Sky.new()
	var dome:=ShaderMaterial.new()
	dome.shader=CLOUDS
	dome.set_shader_parameter("clouds",GRAIN)
	dome.set_shader_parameter("sun_dir",dir)
	heavens.sky_material=dome
	heavens.radiance_size=Sky.RADIANCE_SIZE_128
	environment.sky=heavens
	environment.background_mode=Environment.BG_SKY
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color("bbc9db")
	environment.ambient_light_energy=.518
	environment.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	environment.fog_enabled=true
	environment.fog_light_color=Color("a4afb8")
	environment.fog_sky_affect=.065
	environment.fog_density=.00198
	environment.fog_sun_scatter=.169
	environment.fog_aerial_perspective=.156
	environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure=.978
	environment.tonemap_white=4.2
	add_child(we)
	sun=DirectionalLight3D.new()
	add_child(sun)
	sun.light_color=Color("ffdfbc")
	sun.light_energy=1.217
	sun.shadow_enabled=true
	sun.shadow_bias=.043
	sun.shadow_normal_bias=1.35
	sun.shadow_blur=1.16
	sun.directional_shadow_split_1=.094
	sun.directional_shadow_split_2=.224
	sun.directional_shadow_split_3=.482
	sun.directional_shadow_blend_splits=true
	sun.look_at_from_position(dir*85.0,Vector3.ZERO,Vector3.UP)

func _terrain()->void:
	var f:=FileAccess.open("res://art/terrain.bin",FileAccess.READ)
	var w:=f.get_32()
	var img:=f.get_buffer(f.get_32()).decompress(w*w*4,FileAccess.COMPRESSION_DEFLATE)
	painted=Image.create_from_data(w,w,false,Image.FORMAT_RGBA8,img)
	painted.generate_mipmaps()
	var count:=f.get_32()
	var raw:=f.get_32()
	var geom:=f.get_buffer(f.get_length()-f.get_position()).decompress(raw,FileAccess.COMPRESSION_DEFLATE)
	var pos:=geom.slice(0,count*12).to_vector3_array()
	var normals:=geom.slice(count*12,count*24).to_vector3_array()
	assert(count==Field.WIDTH*Field.WIDTH)
	var mat:=ShaderMaterial.new()
	mat.shader=GROUND
	ground_material=mat
	wear.make(field,mat,grass)
	mat.set_shader_parameter("soil",SOIL)
	mat.set_shader_parameter("mineral",SURFACE)
	mat.set_shader_parameter("macro_noise",GRAIN)
	mat.set_shader_parameter("details",ImageTexture.create_from_image(painted))
	var small:=PackedInt32Array()
	for y in 50:
		for x in 50:
			var i:int=y*51+x
			small.append_array(PackedInt32Array([i,i+1,i+52,i,i+52,i+51]))
	for cy in Field.TILES:
		for cx in Field.TILES:
			var vert:=PackedVector3Array()
			var norm:=PackedVector3Array()
			for row in 51:
				var start:=(cy*50+row)*Field.WIDTH+cx*50
				vert.append_array(pos.slice(start,start+51))
				norm.append_array(normals.slice(start,start+51))
			var land:=ArrayMesh.new()
			var arrays:=[]
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX]=vert
			arrays[Mesh.ARRAY_NORMAL]=norm
			arrays[Mesh.ARRAY_INDEX]=small
			land.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			var mesh:=MeshInstance3D.new()
			mesh.mesh=land
			mesh.material_override=mat
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mesh)
			wear.register(Vector2i(cx-7,cy-7),mesh,arrays)
	_ridges()

func _ridges()->void:
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://shaders/horizon.gdshader")
	mat.set_shader_parameter("grain",GRAIN)
	var batch:=SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count:=1200
	for band in range(8):
		for j in count:
			var angle:=float(j)*TAU/count
			var dir:=Vector2(sin(angle),cos(angle))
			var dist:=494./maxf(absf(dir.x),absf(dir.y))+band*55.
			var x:=dist*dir.x
			var z:=dist*dir.y
			var h:=Field.height(x,z)-7.0
			if band>0:
				h=6.5+band*6.81+(5.+band*.466)*sin(6.0*angle+band*2.48)+5.1*cos(9.*angle+.73*band)+2.871*cos(19.*angle)+1.6*sin(angle*38.31+band)+.77*sin(angle*104.07)+rng.randf_range(-.8,1.57)
			if band==7:h+=16.+13.*sin(5.*angle)
			var color:=Color("505f58").lerp(Color("a5b3bf"),smoothstep(0.,9.,float(band)))
			batch.set_color(Color(color.r,color.g,color.b,1.))
			batch.add_vertex(Vector3(x,h,z))
	for b in range(7):
		for j in count:
			var a:=b*count+j
			var c:=b*count+(j+1)%count
			for idx in [a,a+count,c,c,a+count,c+count]:batch.add_index(idx)
	batch.generate_normals()
	var ring:=MeshInstance3D.new()
	ring.mesh=batch.commit()
	ring.material_override=mat
	ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)

func _place(label:String,base:Vector3,yaw:float,size:Vector3,colour:=Color.WHITE,basis= null)->void:
	var b:=Basis(Vector3.UP,yaw) if basis==null else basis as Basis
	var tf:=Transform3D(b.scaled_local(size),base)
	var cell:=Vector2i((Field.flat(base)/105.).floor())
	var key:=label+"_"+str(cell)
	if not blocks.has(key):blocks[key]={"label":label,"poses":[],"colors":[]}
	blocks[key].poses.append(tf)
	blocks[key].colors.append(colour)

func _flush()->void:
	for data in blocks.values():
		var label:String=data.label
		var leaf:bool=label.begins_with("crown") or label in ["bush","distant"]
		var cast:bool=label not in ["distant","bush","cable","reed","rails"]
		var ob:=Geo.batch(self,Geo.fetch(label),crown if leaf else masonry,data.poses,cast,data.colors)
		ob.name=label
		if label in ["bush","reed","hay"]:
			ob.visibility_range_end=158. if label!="reed" else 119.
		elif label=="rails":ob.visibility_range_end=338.
		elif label=="distant":ob.visibility_range_end=556.
		else:ob.visibility_range_end=648.
	blocks.clear()

func _town()->void:
	for ob in field.pieces:
		var kind:String=ob.kind
		if kind in ["wall","crate"]:continue
		var base:Vector3=ob.base
		var sz:Vector3=ob.size
		var unit:=Vector3.ONE
		match kind:
			"house":
				kind+=str(ob.theme)
				unit=sz/Vector3(12,6,10)
			"wall":unit=sz/Vector3(12,1.62,.83)
			"crate":unit=sz/Vector3(4,1.45,2)
			"rock":
				kind="rock"+str(rng.randi_range(0,2))
				unit=sz*Vector3(.577,1.04,.612)
				var corner:=Vector3(sz.x*.39,.0,sz.z*.36)
				_place("rock1",base+corner,ob.yaw+.62,unit*.49)
			"mill":
				sail=Geo.part(self,"vanes",masonry)
				sail.transform=Transform3D(Basis(Vector3.UP,ob.yaw),base+Basis(Vector3.UP,ob.yaw)*Vector3(0,11.095,4.421))
		_place(kind,base,ob.yaw,unit,Color.WHITE*rng.randf_range(.91,1.055))

func _waterway()->void:
	for k in range(-43,43):
		_place("rails",Vector3(12*k+6,.87,Valley.LINE),0.,Vector3.ONE)
	var strip:=SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-525,526,2):
		var mid:=Valley.river(x)
		var width:=Valley.span(x)+3.15
		for s in [-1.,1.]:
			strip.set_normal(Vector3.UP)
			strip.set_uv(Vector2(x/12.,s))
			strip.add_vertex(Vector3(x,Valley.WATER,mid+s*width))
			if rng.randf()<.53 and absf(x-roundf(x/300.)*300.)>16.:
				var q:=Vector2(x+rng.randf_range(-.36,.36),mid+s*(width-rng.randf_range(2.17,3.92)))
				_place("reed",field.sit(q),rng.randf()*TAU,Vector3.ONE*rng.randf_range(.73,1.25))
	for k in 525:
		for j in [0,2,3,0,3,1]:strip.add_index(k*2+j)
	var water:=MeshInstance3D.new()
	water.mesh=strip.commit()
	river_material=ShaderMaterial.new()
	river_material.shader=preload("res://shaders/river.gdshader")
	river_material.set_shader_parameter("current",GRAIN)
	water.material_override=river_material
	water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.name="Переправа"
	add_child(water)

func _roadsides()->void:
	for i in 89:
		var p:=Vector2(rng.randf_range(-206,206),rng.randf_range(-182,202))
		if Field.lane(p.x,p.y)<15.5 or p.length()<93.0:continue
		_place("hay",Field.ground(p)+Vector3.UP*.727,rng.randf_range(-.31,.31),Vector3.ONE*rng.randf_range(.86,1.03))

	for k in 140:
		var p:=Vector2(rng.randf_range(-452.,452.),rng.randf_range(-414.,446.))
		if p.length()<223. or Field.lane(p.x,p.y)<11. or absf(p.y-303.)<36 or absf(p.y+315.)<30 or not field.free_at(p,2.):continue
		if p.distance_to(Valley.PLACES[2])<111.:continue
		_place("hay",field.sit(p)+Vector3.UP*.71,rng.randf_range(-.31,.31),Vector3.ONE*rng.randf_range(.86,1.03))

func _groves()->void:
	for i in 1368:
		var a:=rng.randf_range(-PI,PI)
		var dir:=Vector2.from_angle(a)
		var p:=dir*rng.randf_range(486.,524.)/maxf(absf(dir.x),absf(dir.y))
		if absf(p.y-303.)<24 or absf(p.y+315.)<4.:continue
		_place("distant",field.sit(p),a,Vector3.ONE*rng.randf_range(.62,1.37))
	for k in 927:
		var p:=Vector2(rng.randf_range(-476,476),rng.randf_range(-467,467))
		if p.length()<196. or Field.lane(p.x,p.y)<6.3 or not field.free_at(p,1.6) or absf(p.y+315.)<3.5 or Field.wet(p):continue
		_place("bush",field.sit(p),rng.randf()*TAU,Vector3.ONE*rng.randf_range(.5,1.251))
	for i in 233:
		var p:=Vector2(rng.randf_range(-186,186),rng.randf_range(-179,203))
		if Field.lane(p.x,p.y)<6.1:continue
		_place("bush",Field.ground(p),rng.randf()*TAU,Vector3.ONE*rng.randf_range(.64,1.371))
	for i in 88:
		var z:=rng.randf_range(-186,178)
		var x:=Field.road(z)+(1 if i%2 else -1)*rng.randf_range(6.73,12.31)
		if absf(z+9)<30:continue
		_place("bush",Field.ground(Vector2(x,z)),rng.randf()*TAU,Vector3.ONE*rng.randf_range(.56,1.075))

func contact(unit)->void:
	var f:Vector3=unit.drive.forward()
	var v:=Vector4(unit.position.x,unit.position.z,f.x,f.z)
	ground_material.set_shader_parameter("vehicle_base",v)
	grass.set_shader_parameter("vehicle_base",v)
	river_material.set_shader_parameter("vehicle_base",v)
	river_material.set_shader_parameter("speed",absf(unit.drive.speed))

func reset()->void:
	ripple.z=9.
	river_material.set_shader_parameter("ripple",ripple)
	scenery.reset()
	wear.reset()

func splash(pos:Vector3)->void:
	ripple=Vector3(pos.x,pos.z,0.)

func step(dt:float,focus:Vector3,full:=false)->void:
	if ripple.z<3.:
		ripple.z+=dt
		river_material.set_shader_parameter("ripple",ripple)
	scenery.advance(dt)
	wear.advance(dt)
	if sail:sail.rotate_object_local(Vector3.BACK,dt*.079)
	var chunk:=Vector2i((Field.flat(focus)/24.0).floor())
	if chunk!=current_chunk:
		current_chunk=chunk
		var radius:int=3 if high else 2
		chunk_queue.clear()
		for key in grass_chunks.keys():
			if (key-chunk).length()>radius+.57:
				if is_instance_valid(grass_chunks[key]):grass_chunks[key].queue_free()
				grass_chunks.erase(key)
		for x in range(-radius,radius+1):
			for y in range(-radius,radius+1):
				var k:=Vector2i(x,y)+chunk
				if Vector2i(x,y).length()<=radius+.57 and not grass_chunks.has(k):chunk_queue.append(k)
		chunk_queue.sort_custom(func(a,b):return (a-current_chunk).length_squared()>(b-current_chunk).length_squared())
	var n:=chunk_queue.size() if full else mini(1,chunk_queue.size())
	for j in n:
		_plant(chunk_queue.pop_back())

func _plant(chunk:Vector2i)->void:
	var pattern:=RandomNumberGenerator.new()
	pattern.seed=(chunk.x+58)*531+(chunk.y+31)*112371
	var poses:=[]
	var colors:=PackedColorArray()
	var origin:=Vector2(chunk)*24.
	var count:=832 if high else 501
	for j in count:
		var p:=origin+Vector2(pattern.randf(),pattern.randf())*24.
		var ix:=Vector2i((p+Vector2.ONE*Field.WORLD_RADIUS)*(painted.get_width()/(Field.WORLD_RADIUS*2.)))
		if ix.x<0 or ix.y<0 or ix.x>=painted.get_width() or ix.y>=painted.get_height():continue
		var w:=painted.get_pixelv(ix)
		if w.r<.241 or w.g>.51 or w.b>.19:continue
		var clump:=smoothstep(-.52,.63,sin(p.x*.52+p.y*.16)+.45*sin(p.y*.83-p.x*.14))
		if pattern.randf()<.351*clump:continue
		var size:=pattern.randf_range(.457,1.212)*smoothstep(.218,.412,w.r)
		var shape:=.703+.173*sin(p.x*.263)*cos(p.y*.329)
		poses.append(Transform3D(Basis(Vector3.UP,pattern.randf()*TAU).scaled_local(Vector3(size,size*shape,size)),field.sit(p)))
		var k:=pattern.randf_range(.858,1.136)*(1.-.14*clump)
		colors.append(Color(k*.92,k,k*.97))
	if poses.is_empty():
		grass_chunks[chunk]=null
	else:
		grass_chunks[chunk]=Geo.batch(grass_root,Geo.fetch("tuft"),grass,poses,false,colors)
