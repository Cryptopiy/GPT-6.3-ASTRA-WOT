extends Node3D
const Systems=preload("res://sim/systems.gd")
const Dents=preload("res://view/dents.gd")
var damage_mesh:=Dents.new()
var parts:Array[MeshInstance3D]=[]
var names:Array[String]=[]
var last_mark:=0
var snapped:=[false,false]
var last_suspension:=PackedFloat32Array()
const Geo=preload("res://view/geometry.gd")
const Tank=preload("res://sim/unit.gd")
const SKIN=preload("res://shaders/steel.gdshader")
const GRAIN=preload("res://art/grain.png")
var chassis:Node3D
var turret:Node3D
var barrel:Node3D
var model:Tank
var mats:Array[ShaderMaterial]=[]
var road_mesh:MultiMesh
var sprockets:MultiMesh
var links:MultiMesh
var profile:=PackedVector2Array()
var distances:=PackedFloat32Array()
var loop_length:=0.0
var count:=0
var rolling:=[0.0,0.0]
var dead:=false
var last_flash:=0.0
var live_tread:=true
var t:=0.0

func material(y:float,weight:float)->ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=SKIN
	mat.set_shader_parameter("grain",GRAIN)
	mat.set_shader_parameter("body_y",y)
	mat.set_shader_parameter("paint_seed",float(model.id)*0.242)
	mat.set_shader_parameter("side",float(model.team))
	mat.set_shader_parameter("patina",weight)
	mats.append(mat)
	return mat

func make(unit:Tank)->void:
	model=unit
	name="Machine_"+str(model.id)
	var suffix:="_a" if model.body_type==0 else "_b"
	chassis=Node3D.new()
	turret=Node3D.new()
	barrel=Node3D.new()
	add_child(chassis)
	add_child(turret)
	add_child(barrel)
	names.assign(["hull"+suffix,"tower"+suffix,"gun"+suffix])
	parts.append(Geo.part(chassis,names[0],material(0,1)))
	parts.append(Geo.part(turret,names[1],material(1.73,1)))
	parts.append(Geo.part(barrel,names[2],material(2.23,.68)))
	if model.id==0:
		Geo.part(chassis,"pack"+suffix,mats[0])
		Geo.part(turret,"basket"+suffix,mats[1])
	last_suspension=model.suspension.duplicate()
	var wheel_mat:=material(.48,.72)
	road_mesh=_repeat("wheel"+suffix,10,wheel_mat)
	sprockets=_repeat("idler"+suffix,4,wheel_mat)
	_build_path()
	links=_repeat("shoe" if model.id==0 else "shoe_lod",count*2,material(.26,.73))
	for s in 2:_animate_links(s,0.0)
	_marking(suffix)
	sync(0,0.0)

func _marking(suffix:String)->void:
	var mark:=Label3D.new()
	mark.text=model.team_mark
	mark.font_size=52
	mark.outline_size=0
	mark.pixel_size=.0046
	mark.modulate=Color("c6c1a1")
	mark.alpha_cut=Label3D.ALPHA_CUT_DISCARD
	mark.shaded=true
	mark.double_sided=false
	mark.position=Vector3(0,.425,1.834 if suffix=="_a" else 1.671)
	turret.add_child(mark)
	for signum in [-1,1]:
		var side:=mark.duplicate() as Label3D
		turret.add_child(side)
		side.pixel_size=.0056
		side.position=Vector3(1.271*signum,.594,.067)
		side.rotation=Vector3(-.27,signum*PI*.5,0)

func _repeat(label:String,n:int,mat:Material)->MultiMesh:
	var transforms:=[]
	for i in n:transforms.append(Transform3D.IDENTITY)
	var object:=Geo.batch(chassis,Geo.fetch(label),mat,transforms,model.id==0)
	object.custom_aabb=AABB(Vector3(-2,-.1,-3.4),Vector3(4,1.65,6.8))
	return object.multimesh

func _build_path()->void:
	profile.append(Vector2(-1.92,.068))
	profile.append(Vector2(1.92,.068))
	for j in 13:
		var a:=lerpf(-1.08,PI*.5,j/12.0)
		profile.append(Vector2(2.56+.352*cos(a),.713+.352*sin(a)))
	for j in 10:
		var z:=lerpf(2.42,-2.42,j/9.0)
		profile.append(Vector2(z,1.066-.024*pow(sin(z*2.131),2)))
	for j in 13:
		var a:=lerpf(PI*.5,PI+1.08,j/12.0)
		profile.append(Vector2(-2.56+.352*cos(a),.713+.352*sin(a)))
	profile.append(profile[0])
	distances.append(0.0)
	for i in range(1,profile.size()):
		loop_length+=profile[i].distance_to(profile[i-1])
		distances.append(loop_length)
	count=roundi(loop_length/.192)

func _sample_track(length:float)->Vector2:
	var f:=fposmod(length,loop_length)
	var hi:=clampi(distances.bsearch(f),1,distances.size()-1)
	return profile[hi-1].lerp(profile[hi],inverse_lerp(distances[hi-1],distances[hi],f))

func _animate_links(s:int,d:float)->void:
	var x:=1.306 if s else -1.306
	for j in 5:
		var pos:=Vector3(x,.533+model.suspension[s*5+j],j*.96-1.905)
		road_mesh.set_instance_transform(s*5+j,Transform3D(Basis(Vector3.RIGHT,-d/.425+j*.072),pos))
	for j in 2:
		sprockets.set_instance_transform(s*2+j,Transform3D(Basis(Vector3.RIGHT,-d/.303),Vector3(x,.713,-2.56+j*5.12)))
	for j in count:
		var l:=j*loop_length/count+d
		var z:=_sample_track(l)
		var v:=(_sample_track(l+.087)-_sample_track(l-.087)).normalized()
		var which:=clampf((z.x+1.905)/.96,0.,4.)
		var wheel:=int(which)
		var next:=mini(4,wheel+1)
		var dy:=lerpf(model.suspension[s*5+wheel],model.suspension[s*5+next],which-wheel)
		if z.y<.49:
			z.y+=dy*(1.-smoothstep(.15,.49,z.y))
		if snapped[s]:
			if z.y>.95 and z.x>-.41 and z.x<1.04:
				links.set_instance_transform(s*count+j,Transform3D(Basis.from_scale(Vector3.ONE*.001),Vector3(0,-.02,0)))
				continue
			if z.y>.95:
				z.y-=.48*(1.-smoothstep(.42,1.26,absf(z.x-.25)))
		var basis:=Basis(Vector3.RIGHT,Vector3(0,-v.x,v.y),Vector3(0,-v.y,-v.x))
		links.set_instance_transform(s*count+j,Transform3D(basis,Vector3(x,z.y,z.x)))
	rolling[s]=d

func sync(dt:float,distance:float)->void:
	chassis.transform=model.deck
	turret.transform=model.turret
	barrel.transform=model.bore.translated_local(Vector3(0,0,model.drive.kick*.36))
	if model.gear.serial!=last_mark and (distance<81. or model.id==0):
		for scar in model.gear.scars:
			if scar.id<=last_mark:continue
			damage_mesh.strike(parts[scar.body],names[scar.body],scar)
			last_mark=scar.id
			break
	if model.gear.broken(Systems.TUBE):barrel.rotate_object_local(Vector3.RIGHT,-.103)
	if not model.live():
		if not dead:
			dead=true
			for mat in mats:mat.set_shader_parameter("burnt",1.0 if model.gear.burning() else .37)
		turret.rotate_object_local(Vector3.RIGHT,-.065)
		barrel.rotate_object_local(Vector3.RIGHT,-.19)
	if absf(model.hit_flash-last_flash)>.015 or (model.hit_flash==0 and last_flash>0):
		last_flash=model.hit_flash
		for mat in mats:mat.set_shader_parameter("hit",model.hit_flash*2.6)
	t+=dt
	var need:=false
	for s in 2:
		var broken:=model.gear.broken(Systems.LEFT+s)
		if broken!=snapped[s]:need=true
		snapped[s]=broken
	if not need and (distance>68 or (model.id!=0 and t<.05)):return
	t=0.0
	for i in 10:
		if absf(last_suspension[i]-model.suspension[i])>.005:need=true
	if need:last_suspension=model.suspension.duplicate()
	for s in 2:
		var travel:=model.drive.left_travel if s==0 else model.drive.right_travel
		if need or absf(travel-rolling[s])>.001:_animate_links(s,travel)
