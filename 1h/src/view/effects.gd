extends Node3D
const Systems=preload("res://sim/systems.gd")
const Field=preload("res://sim/field.gd")
const Gun=preload("res://sim/gunnery.gd")
const GRAIN=preload("res://art/grain.png")
const SMOKE=preload("res://shaders/puffs.gdshader")
const RUT=preload("res://shaders/ruts.gdshader")
const LIMIT:=660
var strikes:MultiMesh
var strike_count:=0
var billboards:MultiMesh
var tracer:MeshInstance3D
var courses:ImmediateMesh
var trail_mat:StandardMaterial3D
var particles:Array[Dictionary]=[]
var embers:Array[Dictionary]=[]
var lamps:Array[OmniLight3D]=[]
var timer:=0.0
var last_dust:Dictionary={}
var last_track:Dictionary={}
var ruts:Array[Dictionary]=[]
var rut_mesh:=ImmediateMesh.new()
var rut_mat:ShaderMaterial
var radial:=0.0
var dirty:=false
var ground
var rng:=RandomNumberGenerator.new()
var show_far:=true
var far_sources:=[Vector3(-83,0,-97),Vector3(129,0,-125),Vector3(-165,0,-31)]
var cycles:=0.0

func make()->void:
	rng.seed=7153
	_wall_pool()
	var cloud:=MultiMeshInstance3D.new()
	var quad:=QuadMesh.new()
	quad.size=Vector2.ONE
	var mat:=ShaderMaterial.new()
	mat.shader=SMOKE
	mat.set_shader_parameter("field",GRAIN)
	billboards=MultiMesh.new()
	billboards.transform_format=MultiMesh.TRANSFORM_3D
	billboards.use_colors=true
	billboards.use_custom_data=true
	billboards.mesh=quad
	billboards.instance_count=LIMIT
	billboards.visible_instance_count=0
	cloud.multimesh=billboards
	cloud.material_override=mat
	cloud.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.custom_aabb=AABB(Vector3(-529,-28,-529),Vector3(1058,246,1058))
	add_child(cloud)
	tracer=MeshInstance3D.new()
	courses=ImmediateMesh.new()
	tracer.mesh=courses
	tracer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tracer)
	trail_mat=StandardMaterial3D.new()
	trail_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat.vertex_color_use_as_albedo=true
	trail_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	var tracks:=MeshInstance3D.new()
	tracks.mesh=rut_mesh
	tracks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rut_mat=ShaderMaterial.new()
	rut_mat.shader=RUT
	rut_mat.set_shader_parameter("field",GRAIN)
	add_child(tracks)
	for j in 3:
		var flash:=OmniLight3D.new()
		flash.light_color=Color("ffa455")
		flash.omni_range=15.
		flash.light_energy=0.
		flash.shadow_enabled=false
		add_child(flash)
		lamps.append(flash)
	for p in far_sources:
		for j in 12:
			var v:Vector3=Vector3(p.x+j*.7,Field.height(p.x,p.z)+j*2.1,p.z+j*.28)
			puff(v,Vector3(1.29,2.24,.38),9.,.74,13.+j*.49,Color(.148,.151,.16,.44),0.)
			particles[-1].age=j*.44

func puff(p:Vector3,v:Vector3,life:float,size:float,final_size:float,c:Color,hot:float,fall:=0.,ratio:=1.)->void:
	if particles.size()>=LIMIT-7:particles.pop_front()
	particles.append({"p":p,"v":v,"age":0.0,"ttl":life,"size":size,"end":final_size,"c":c,"hot":hot,
		"rot":rng.randf()*TAU,"spin":rng.randf_range(-.55,.55),"uv":rng.randf(),"ratio":ratio,"fall":fall})

func _flash(where:Vector3,intensity:float)->void:
	var chosen:=lamps[0]
	for lamp in lamps:
		if lamp.light_energy<chosen.light_energy:chosen=lamp
	chosen.position=where
	chosen.light_energy=intensity

func _v(s:float,y:float)->Vector3:
	return Vector3(rng.randf_range(-s,s),rng.randf_range(.19,y),rng.randf_range(-s,s))

func event(e:Dictionary)->void:
	match e.type:
		"fire":
			var dir:Vector3=e.dir
			_flash(e.p+dir*.42,5.8)
			for j in 8:
				var p:Vector3=e.p+dir*rng.randf_range(0,.68)
				puff(p,dir*rng.randf_range(5,20)+_v(6,4),rng.randf_range(.073,.137),.67,3.851,Color(1,.67,.21,.928),1.)
			for j in 13:
				puff(e.p,dir*rng.randf_range(-.6,8.3)+_v(3.,2.),rng.randf_range(1.25,2.757),.941,rng.randf_range(3.03,6.1),Color(.651,.641,.61,.531),0.)
			for j in 9:
				puff(e.p-Vector3.UP*1.6,_v(6.,1.2),.86,.621,3.9,Color(.49,.403,.301,.29),0.)
		"impact":
			var kill:bool=e.get("detonate",false)
			var burst:bool=e.get("ammo",0)==Gun.Round.HE
			var chip:bool=e.get("material","") in ["tree","shed","pane","pole","fence","fruit","gate","cart","timber","bags"]
			if e.get("material","")=="river":
				for j in (25 if burst else 13):
					var spray:=_v(3.12 if burst else 1.58,7.)+Vector3.UP*(4.2 if burst else 2.75)
					puff(e.p,spray,rng.randf_range(.42,1.17),.28,1.96 if burst else 1.24,Color(.663,.755,.721,.73),0.,12.5)
				return
			if e.get("ricochet",false):
				for j in 11:embers.append({"p":e.p,"v":_v(4.5,8.5)+e.normal*8.6,"age":0.,"ttl":rng.randf_range(.09,.37),"dust":false})
			if e.get("material","") in ["house","nave","tower","mill","wagon","bunker","parapet","station","barn","standpipe","well"]:_wall_strike(e.p,e.normal,burst)
			var dirt:bool=e.zone==Gun.Zone.GROUND
			var dir:Vector3=e.normal
			var loc:Vector3=e.p
			var earth:=Color(.366,.296,.208,.802) if dirt else Color(.259,.227,.208,.759)
			_flash(loc+dir*.46,11.3 if kill else (6.8 if burst else (.3 if chip else 1.5)))
			for j in (24 if kill else (18 if burst else (3 if chip else 6))):
				var speed:Vector3=_v(5.8,9.23)+dir*2.67
				puff(loc,speed,rng.randf_range(.56,1.764),.29,5.7 if kill else (3.1 if burst else 1.74),earth,0.,3.5)
			for j in (20 if kill else (0 if chip else 7)):
				var w:Vector3=_v(18.5,19)+dir*2.63
				embers.append({"p":loc,"v":w,"age":0.,"ttl":rng.randf_range(.21,1.03),"dust":dirt})
			for j in (16 if kill else (8 if burst else (0 if chip or e.get("ricochet",false) else 2))):
				puff(loc,_v(5.3,7.34),rng.randf_range(.237,.641) if kill else rng.randf_range(.09,.179),.4,5.2 if kill else 2.4,Color(1.,.43,.045,.914),1.)

func _emit_tracks(t)->void:
	var key:int=t.id
	var p:Vector3=t.position
	var travel:float=t.distance_driven
	var x:Vector3=t.deck.basis.x
	var f:Vector3=t.drive.forward()
	if not last_track.has(key):
		last_track[key]={"p":p,"x":x,"d":travel}
		return
	var prev:Dictionary=last_track[key]
	if prev.p.distance_to(p)<.528:return
	for side in [-1.,1.]:
		var strip:=PackedVector3Array()
		for v in [prev,{"p":p,"x":x}]:
			for z in [-.317,.317]:
				var q:Vector3=v.p+v.x*(1.29*side+z)
				q.y=ground.surface(q.x,q.z)+.045
				strip.append(q)
		ruts.append({"v":strip,"a":prev.d,"b":travel})
	if ruts.size()>350:ruts.pop_front();ruts.pop_front()
	last_track[key]={"p":p,"x":x,"d":travel}
	dirty=true

func _tracks()->void:
	rut_mesh.clear_surfaces()
	if ruts.is_empty():return
	rut_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,rut_mat)
	for i in ruts.size():
		var r:=ruts[i]
		var a:=.61*minf(1.,float(i+1)/25.) if ruts.size()>335 else .59
		for j in [0,1,2,1,3,2]:
			rut_mesh.surface_set_normal(Vector3.UP)
			rut_mesh.surface_set_color(Color(1,1,1,a))
			rut_mesh.surface_set_uv(Vector2(j%2,r.a if j<2 else r.b))
			rut_mesh.surface_add_vertex(r.v[j])
	rut_mesh.surface_end()

func _emit(game,dt:float)->void:
	ground=game.field
	cycles+=dt
	if cycles>.86:
		cycles=0
		for p in far_sources:
			puff(Vector3(p.x,Field.height(p.x,p.z),p.z),Vector3(1.512,2.13,.363),13.1,3.7,27.34,Color(.163,.16,.156,.73),0.)
	for t in game.units:
		if t.position.distance_to(game.player.position)>253.:continue
		if t.live() and t.position.distance_to(game.player.position)<86.:_emit_tracks(t)
		if t.gear.burning():
			var burn:Vector3=t.deck*Vector3(0.,1.71,1.69) if t.live() else t.pivot
			for j in 2:
				puff(burn+_v(.58,.52),_v(.74,3.2),rng.randf_range(.377,.87),1.36,.57,Color(.98,.392,.051,.815),1.)
			puff(burn+_v(.5,.726),_v(.59,3.38)+Vector3(1.21,2,0),5.76,1.47,8.7,Color(.102,.101,.105,.615),0.)
		if not t.live():continue
		if t.gear.broken(Systems.ENGINE) and not t.gear.burning():puff(t.deck*Vector3(.26,1.78,2.25),_v(.45,1.48),2.3,.46,2.53,Color(.278,.264,.239,.524),0.)
		var travel:float=absf(t.drive.speed)
		if travel>1.93 or absf(t.drive.turn)>.38:
			for s in [-1,1]:
				var v:Vector3=t.deck*Vector3(s*1.326,.24,signf(t.drive.speed)*2.76)
				if t.in_water:
					v.y=Field.Valley.WATER+.09
					puff(v,_v(.76,1.48)+t.deck.basis.x*(s*.81),rng.randf_range(.38,.76),.53,1.55,Color(.659,.734,.709,clampf(.13+travel*.035,.14,.529)),0.)
					continue
				puff(v,_v(.72,.91)-t.drive.forward()*t.drive.speed*.147,rng.randf_range(1.,2.155),.66,2.673,Color(.571,.453,.306,clampf(.062+travel*.026,.097,.361)),0.)
		if t.id==0 and not t.gear.broken(Systems.ENGINE) and rng.randf()<.64:
			puff(t.deck*Vector3(.98,1.14,3.28),_v(.17,.42)-t.drive.forward()*1.13,.93,.29,.84,Color(.147,.166,.162,.24),0.)
	for c in game.clouds:
		var a:=clampf(c.timer*.42,0.,1.)
		puff(c.center+_v(2.18,.99)-Vector3.UP*1.78,_v(.84,1.561),minf(3.37,c.timer),c.size,12.55,Color(.648,.669,.666,.927*a),0.)

func advance(dt:float,game,battle:bool)->void:
	for l in lamps:
		l.light_energy*=exp(-dt*18.3)
		if l.light_energy<.05:l.light_energy=0.
	timer+=dt
	radial+=dt
	if timer>.083:
		if battle:_emit(game,timer)
		timer=0.
	if radial>.16 and dirty:
		_tracks()
		radial=0.
		dirty=false
	var n:=0
	for i in range(particles.size()-1,-1,-1):
		var p:=particles[i]
		p.age+=dt
		if p.age>=p.ttl:
			particles.remove_at(i)
			continue
		var f:float=p.age/p.ttl
		p.p+=p.v*dt
		p.v.y-=p.fall*dt
		if p.ttl<5.:p.v*=exp(-dt*.967)
		var sz:=lerpf(p.size,p.end,sqrt(f))
		var tr:=Transform3D(Basis.from_scale(Vector3(sz,sz*p.ratio,sz)),p.p)
		billboards.set_instance_transform(n,tr)
		var col:Color=p.c
		col.a*=1.-smoothstep(.064,1.,f)
		billboards.set_instance_color(n,col)
		billboards.set_instance_custom_data(n,Color(p.rot+p.spin*p.age,p.uv+f*.044,p.uv+.055*f,p.hot))
		n+=1
	billboards.visible_instance_count=n
	courses.clear_surfaces()
	if game.shells.is_empty() and embers.is_empty():return
	var started:=false
	for s in game.shells:
		if s.age<.026:continue
		if not started:
			courses.surface_begin(Mesh.PRIMITIVE_LINES,trail_mat)
			started=true
		courses.surface_set_color(Color(1,.809,.362,1))
		courses.surface_add_vertex(s.p)
		courses.surface_set_color(Color(.87,.257,.039,.15))
		courses.surface_add_vertex(s.p-s.v*.044)
	for i in range(embers.size()-1,-1,-1):
		var e:=embers[i]
		e.age+=dt
		if e.age>e.ttl:
			embers.remove_at(i)
			continue
		e.v.y-=26.*dt
		e.p+=e.v*dt
		if not started:
			courses.surface_begin(Mesh.PRIMITIVE_LINES,trail_mat)
			started=true
		courses.surface_set_color(Color(.224,.171,.112,.937) if e.dust else Color(1.,.678,.04,1.))
		courses.surface_add_vertex(e.p)
		courses.surface_set_color(Color(.614,.281,.13,0.))
		courses.surface_add_vertex(e.p-e.v*.039)
	if started:courses.surface_end()

static var soot:ImageTexture
func _wall_pool()->void:
	if not soot:
		var raw:=Image.create(96,96,false,Image.FORMAT_RGBA8)
		var roll:=RandomNumberGenerator.new()
		roll.seed=5163
		for x in 96:
			for y in 96:
				var d:=Vector2(x-47.5,y-47.5)/48.
				var a:=d.angle()
				var r:=d.length()*(1.+.09*sin(7.*a+.8)+.087*cos(19.*a))
				var speck:=roll.randf()
				var color:=Color(.072,.051,.032)
				var alpha:float=clampf(1.-smoothstep(.13,.814+.135*speck,r),0.,1.)
				var rim:=smoothstep(.137,.21,r)*(1.-smoothstep(.21,.33,r))
				color=color.lerp(Color(.65,.54,.404),rim*speck*.696)
				color.a=alpha*lerpf(.97,.46,smoothstep(.13,.78,r))*(.73+speck*.27)
				raw.set_pixel(x,y,color)
		raw.generate_mipmaps()
		soot=ImageTexture.create_from_image(raw)
	var surface:=StandardMaterial3D.new()
	surface.albedo_texture=soot
	surface.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	surface.cull_mode=BaseMaterial3D.CULL_DISABLED
	surface.roughness=.98
	var quad:=QuadMesh.new()
	quad.size=Vector2.ONE
	strikes=MultiMesh.new()
	strikes.mesh=quad
	strikes.transform_format=MultiMesh.TRANSFORM_3D
	strikes.instance_count=80
	strikes.visible_instance_count=0
	var node:=MultiMeshInstance3D.new()
	node.multimesh=strikes
	node.material_override=surface
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _wall_strike(p:Vector3,n:Vector3,burst:bool)->void:
	if n.length_squared()<.1 or absf(n.y)>.97:return
	var x:=Vector3.UP.cross(n).normalized()
	var basis:=Basis(x,n.cross(x),n)
	var radius:=2.36 if burst else .73
	var orient:=basis.rotated(n,strike_count*2.39996)
	strikes.set_instance_transform(strike_count%80,Transform3D(orient.scaled_local(Vector3(radius,radius,1.)),p+n*.038))
	strike_count+=1
	strikes.visible_instance_count=mini(80,strike_count)
