extends Node3D
## Wind, flash, spray and tracers on the original four atlas batches.
## The world stays in metres. Nothing here writes to a simulation snapshot.
const CAP := [265,220,180,296]
const MAX_PUFFS := 489
const MAX_SHARDS := 284
# The largest mission has nine vehicles. Smoke cooldown exceeds its lifetime.
# Reserve six cards in each soft bank per vehicle, plus room for shell cores.
const LIMIT := [CAP[0]-9*6,CAP[1]-9*6,CAP[2]-16]
const WIND := Vector3(1.68,0.,.48)
const ASH := Color(.195,.184,.174)
const SMOKE := Color(.81,.833,.82)
const DIRT := Color(.51,.417,.302)
const FLARE := Color(1.,.57,.22)
const BLAZE := Color(1.,.26,.043)
const WHITE := Color(1.,.94,.76)
const SPRAY := Color(.75,.83,.86)
const FOAM := Color(.87,.92,.91)
const SOOT := Color(.32,.348,.35)
const PORTS := [Vector3(.756,1.493,3.037),Vector3(.812,1.445,3.053)]
const GAUGE := 1.265
const RATE := [.68,1.,1.24]
const TERMINAL := Vector3.DOWN*(13.4/1.93)
const SEED := 415819
enum Source { OTHER, PIPE, DUST, WAKE, FIRE, PLUME, MUZZLE, GLOW, PRESSURE, HIT, BLAST, DEBRIS }

# Recycle fixed storage. Only active slots are traversed, even after a siege.
class Puff:
	var p:Vector3
	var v:Vector3
	var color:Color
	var a:float
	var span:float
	var size:float
	var life:float
	var time:float
	var idx:int
	var angle:float
	var spin:float
	var heat:float
	var depth:float
	var source:int
	var owner:int
	var ridge:Vector3 # horizontal tangent of a foam crest, zero for round cards

class Shard:
	var p:Vector3
	var v:Vector3
	var c:Color
	var left:float
	var life:float
	var w:float
	var length:float
	var water:bool
	var owner:int
	var contact:float

# Each outlet has its own spacing and random stream. Camera changes and
# interleaved events on another vehicle cannot restart the pattern.
class Outlet:
	var noise := RandomNumberGenerator.new()
	var remaining:float
	func _init(key:int) -> void:
		noise.seed=key
		remaining=noise.randf_range(.05,.65)

class Trail:
	var pose:Transform3D
	var model:int
	var live:bool
	var frame:int
	var idle:=0.
	var momentum:=Vector3.ZERO
	var pipe:=1.
	var exhaust:Outlet
	var fire:Outlet
	var bow:Outlet
	var belts:Array[Outlet]
	func _init(id:int,base:Transform3D,type:int,alive:bool) -> void:
		pose=base
		model=type
		live=alive
		var key:=SEED+101*id+17*type
		exhaust=Outlet.new(key+1)
		fire=Outlet.new(key+2)
		belts=[Outlet.new(key+3),Outlet.new(key+4)]
		bow=Outlet.new(key+5)
		if id%2:pipe=-1.

var arrays:Array[MultiMesh]=[]
var bank:Array[Texture2D]=[]
var cloud_list:Array[Puff]=[]
var shards:Array[Shard]=[]
var _free:Array[Puff]=[]
var _spare:Array[Shard]=[]
var _used:=PackedInt32Array([0,0,0])
var _order:=PackedInt64Array()
var _tracks:Dictionary[int,Trail]={}
var _waves:Array[Vector3]=[]
var _rounds:=PackedVector3Array()
var _held:=PackedFloat32Array()
var _fog:=PackedVector4Array()
var _fog_near:=INF
var burning:Dictionary={}
var _frame:=0
var _scope:=0.
var _clip:=.095
var _view:=Vector2.ONE
var _has_height:=false
var _has_road:=false
## A single projected light for a blast. Its falloff is evaluated on the
## visible surfaces, so no per-object light list changes during a shot.
class Pulse extends MeshInstance3D:
	var shader:=ShaderMaterial.new()
	var light_energy:=0.:
		set(value):
			light_energy=value
			shader.set_shader_parameter("power",value)
			visible=value>.001
	func _init()->void:
		var panel:=QuadMesh.new()
		panel.size=Vector2(2.,2.)
		shader.shader=preload("res://vfx/pulse.gdshader")
		shader.render_priority=1
		panel.material=shader
		mesh=panel
		cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		custom_aabb=AABB(Vector3.ONE*-15.,Vector3.ONE*30.)
		visible=false

var light:Pulse
var light_time:=0.
var light_start:=0.
var elapsed:=0.
var front:=Vector3.ZERO
var forward:=Vector3.FORWARD
var up:=Vector3.UP
var right:=Vector3.RIGHT
var counts:=PackedInt32Array([0,0,0,0])
var quality:=1:
	set(value):
		quality=clampi(value,0,2)
		if quality==0 and light:
			light_time=0.
			light_start=0.
			light.light_energy=0.
			light.visible=false
var rng:=RandomNumberGenerator.new()
var last_debris:=-1.
var emitted:=PackedInt32Array()
var refused_puffs:=0
var refused_shards:=0
var screen_count:=0

func build(mode:int)->void:
	quality=mode
	if not arrays.is_empty():
		reset()
		return
	var f:=FileAccess.open("res://vfx/clouds.dat",FileAccess.READ)
	if not f:
		push_error("Missing cloud textures")
		return
	for i in 4:
		var w:=f.get_32()
		var img:=Image.create_from_data(w,w,false,Image.FORMAT_RGBA8,f.get_buffer(w*w*4))
		img.generate_mipmaps()
		bank.append(ImageTexture.create_from_image(img))
		var mat:=StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo=true
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		mat.albedo_texture=bank[i]
		mat.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.render_priority=2+i
		if i>=2:mat.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
		var mesh:=QuadMesh.new()
		mesh.size=Vector2.ONE
		mesh.material=mat
		var group:=MultiMesh.new()
		group.transform_format=MultiMesh.TRANSFORM_3D
		group.use_colors=true
		group.mesh=mesh
		group.instance_count=CAP[i]
		group.visible_instance_count=0
		group.custom_aabb=AABB(Vector3(-850,-180,-850),Vector3(1700,820,1700))
		arrays.append(group)
		var draw:=MultiMeshInstance3D.new()
		draw.multimesh=group
		draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(draw)
	f.close()
	light=Pulse.new()
	add_child(light)
	for i in MAX_PUFFS:_free.append(Puff.new())
	for i in MAX_SHARDS:_spare.append(Shard.new())
	emitted.resize(Source.size())
	reset()
	if DisplayServer.get_name()!="headless":
		RenderingServer.frame_pre_draw.connect(_warm_flash,CONNECT_ONE_SHOT)

# Compile the transparent passes on the first garage frame. The zero
# intensity panel and fully transparent quads are invisible to the player.
func _warm_flash()->void:
	if not is_inside_tree():return
	if light.light_energy<=.001:
		light.extra_cull_margin=1500.
		light.visible=true
	for j in 4:
		if counts[j]!=0:continue
		arrays[j].set_instance_transform(0,Transform3D(Basis(right,up,-forward),front+forward*7.))
		arrays[j].set_instance_color(0,Color(0.,0.,0.,0.))
		arrays[j].visible_instance_count=1
	RenderingServer.frame_post_draw.connect(_end_warmup,CONNECT_ONE_SHOT)

func _end_warmup()->void:
	light.extra_cull_margin=0.
	light.visible=light.light_energy>.001
	for j in 4:arrays[j].visible_instance_count=counts[j]

func reset()->void:
	rng.seed=SEED
	_free.append_array(cloud_list)
	_spare.append_array(shards)
	cloud_list.clear()
	shards.clear()
	burning.clear()
	_tracks.clear()
	_order.clear()
	_fog.clear()
	_fog_near=INF
	_rounds.clear()
	_held.clear()
	_waves.clear()
	_used.fill(0)
	counts.fill(0)
	emitted.fill(0)
	screen_count=0
	refused_puffs=0
	refused_shards=0
	_frame=0
	_scope=0.
	light_time=0.
	light_start=0.
	elapsed=0.
	last_debris=-1.
	front=Vector3.ZERO
	forward=Vector3.FORWARD
	up=Vector3.UP
	right=Vector3.RIGHT
	for group in arrays:group.visible_instance_count=0
	if light:
		light.light_energy=0.
		light.visible=false
		light.position=Vector3.ZERO

func _spray(amount:float)->int:
	return maxi(1,roundi(amount*[.54,1.,1.25][quality]))

func _perturb(width:float,lift:float,noise:RandomNumberGenerator=rng)->Vector3:
	var a:=noise.randf_range(0.,TAU)
	return Vector3(cos(a)*width,noise.randf_range(0.,lift),sin(a)*width)

# Closed form of the old two drag regimes. Split exactly where the rising
# velocity crosses 1.5 m/s. Long frames no longer throw a puff past its apex.
func _move_puff(item:Puff,dt:float)->void:
	if item.source==Source.WAKE:
		var fall:=Vector3.DOWN*9.8
		item.p+=(item.v+fall*(.5*dt))*dt
		item.v+=fall*dt
		return
	var target:=Vector3.UP*.22+WIND*(.08 if item.idx==2 else .56)
	if item.v.y>1.5:
		var rise:=minf(dt,log((item.v.y-.22)/1.28)/1.48)
		var drag:=1.-exp(-1.48*rise)
		item.p+=target*rise+(item.v-target)*(drag/1.48)
		item.v=item.v.lerp(target,drag)
		dt-=rise
	if dt>0.:
		var drag:=1.-exp(-4.35*dt)
		item.p+=target*dt+(item.v-target)*(drag/4.35)
		item.v=item.v.lerp(target,drag)

func puff(p:Vector3,v:Vector3,tint:Color,a:float,span:float,size:float,life:float,kind:=-1,heat:=0.,
		source:=Source.OTHER,owner:=-1,age:=0.,noise:RandomNumberGenerator=rng,ridge:=Vector3.ZERO)->void:
	if life<=age or a<.007:return
	var idx:=noise.randi_range(0,1) if kind<0 else kind
	if idx<2 and LIMIT[idx]-_used[idx]<16 and LIMIT[1-idx]-_used[1-idx]>LIMIT[idx]-_used[idx]:
		idx=1-idx
	# Thin incoming cosmetic sprays under pressure. Never evict a bright
	# particle or silently lose the front of a depth-sorted batch.
	var spare:int=LIMIT[idx]-_used[idx]
	var important:=source==Source.GLOW or source==Source.FIRE
	if _free.is_empty() or spare<=0 or (not important and (_free.size()<=12 or spare<5 and noise.randf()*5.>=spare)):
		refused_puffs+=1
		return
	var item:Puff=_free.pop_back()
	item.p=p
	item.v=v
	item.a=a
	item.color=tint
	item.span=span
	item.size=size
	item.life=life
	item.idx=idx
	item.angle=noise.randf_range(-PI,PI)
	item.spin=noise.randf_range(-.8,.85)
	item.heat=heat
	item.source=source
	item.owner=owner
	item.ridge=ridge
	item.time=0.
	if age>0.:_move_puff(item,age)
	item.time=age
	cloud_list.append(item)
	_used[idx]+=1
	emitted[source]+=1

func _move_shard(mote:Shard,dt:float)->void:
	var drag:=1.-exp(-1.93*dt)
	mote.p+=TERMINAL*dt+(mote.v-TERMINAL)*(drag/1.93)
	mote.v=mote.v.lerp(TERMINAL,drag)
	mote.left-=dt

func _spark(pos:Vector3,vel:Vector3,tint:Color,life:float,width:float,reach:float,water:=false,age:=0.,owner:=-1)->void:
	if age>=life:return
	if _spare.is_empty():
		refused_shards+=1
		return
	var mote:Shard=_spare.pop_back()
	mote.p=pos
	mote.v=vel
	mote.c=tint
	mote.life=life
	mote.left=life
	mote.w=width
	mote.length=reach
	mote.water=water
	mote.owner=owner
	mote.contact=1.
	if age>0.:_move_shard(mote,age)
	if water and mote.p.y<=0. and mote.v.y<0.:
		_spare.append(mote)
		return
	shards.append(mote)

func _burst(p:Vector3,axis:Vector3,amount:float)->void:
	for i in _spray(amount):
		var vel:=(_perturb(rng.randf_range(1.,7.),12.)+axis*rng.randf_range(1.,9.))
		_spark(p,vel,Color(1.,rng.randf_range(.48,.9),.25),rng.randf_range(.18,.68),rng.randf_range(.034,.078),rng.randf_range(.12,.48))

func _flash(p:Vector3,intensity:float)->void:
	if quality==0 or (_frame>0 and p.distance_squared_to(front)>220.*220.):return
	if light_time>.04 and light_start>intensity:return
	light.global_position=p
	light_time=.124
	light_start=intensity
	light.light_energy=light_start

func _muzzle(e:Dictionary)->void:
	var p:Vector3=e.p
	var dir:Vector3=e.dir
	var owner:int=e.get("id",-1)
	_flash(p+dir*.87,4.6)
	var away:=dir.cross(Vector3.UP).normalized()
	for i in _spray(14):
		var pos:=p+dir*rng.randf_range(.09,2.45)
		var kick:=away*rng.randf_range(-3.1,3.1)+dir*rng.randf_range(2.,6.)+_perturb(.9,.47)
		puff(pos,kick,SMOKE.lerp(DIRT,rng.randf()*.32),.52,.65,rng.randf_range(2.25,4.7),rng.randf_range(.84,2.25),-1,.21,Source.MUZZLE,owner)
	for j in _spray(7):
		var u:=rng.randf_range(.0,2.2)
		puff(p+dir*u,dir*8.+_perturb(2.,1.),WHITE.lerp(FLARE,u*.45),1.,1.7,4.5-.79*u,rng.randf_range(.051,.122),2,0.,Source.GLOW,owner)
	# Land is supplied to tick(), sometimes after the first event of a sortie.
	if _waves.size()<16:_waves.append(p-dir*4.)
	_burst(p,dir,6.)

func _pressure(land)->void:
	for center in _waves:
		for i in _spray(6):
			var radial:=_perturb(rng.randf_range(1.75,2.57),.32)
			var p:=center+radial
			var at:=Vector2(p.x,p.z)
			var wet:bool=land.wet(at)
			var y:=_floor_at(land,at,wet,center.y-2.29)
			if y<0. or absf(center.y-y)>4.4:continue
			p.y=y+.16+radial.y
			if wet:
				var life:=rng.randf_range(.33,.55)
				radial.y=4.9*life
				puff(p,radial,SPRAY,.36,.6,1.75,life,-1,0.,Source.WAKE)
			else:
				var strength:=.12 if _has_road and land.road(at) else .25
				puff(p,radial*.9,DIRT,strength,1.25,3.6,rng.randf_range(.74,1.1),-1,0.,Source.PRESSURE)
	_waves.clear()

func _strike(e:Dictionary)->void:
	var p:Vector3=e.p
	var n:Vector3=e.n
	var solid:bool=e.victim>=0 or e.get("mat","")=="metal"
	var he:bool=e.ammo==1
	var water:bool=e.get("mat","")=="water"
	if solid:_burst(p,n,34. if e.get("ricochet",false) else 21.)
	var cloud:=SPRAY if water else (ASH.lerp(SMOKE,.38) if solid else DIRT)
	var spread:=1.43 if he else 1.0
	if solid or he:
		puff(p+n*.25,n*2.,WHITE,1.,1.38,5.2*spread,.118,2,0.,Source.GLOW)
		_flash(p+n*.6,2.81 if he else 1.6)
	for i in _spray(18. if he else 10.):
		var launch:=(n*rng.randf_range(.9,5.7)+_perturb(rng.randf_range(.2,2.7),5.5))*(.9 if solid else 1.28)*spread
		var span:=rng.randf_range(1.5,3.83)*spread
		var life:=rng.randf_range(.68,1.84)*spread
		if water:
			life=clampf(launch.y/4.9,.36,1.32)
			launch.y=4.9*life
			launch.x*=.64
			launch.z*=.64
		puff(p+n*.13,launch,cloud.lerp(SMOKE,rng.randf()*.18),.8,.36,span,life,-1,.14 if he and not water else 0.,Source.WAKE if water else Source.HIT)
	if water:
		for i in _spray(19):
			_spark(p+Vector3.UP*.21,_perturb(2.1,9.2),Color(.39,.52,.61),rng.randf_range(.3,.92),.076,.21,true)

func _blast(p:Vector3)->void:
	_flash(p,7.4)
	_burst(p,Vector3.UP,52.)
	for i in _spray(18):
		var v:=_perturb(rng.randf_range(1.2,6.9),8.6)
		puff(p,v,BLAZE.lerp(WHITE,rng.randf()*.82),.92,3.3,rng.randf_range(5.,9.),rng.randf_range(.44,.94),2,0.,Source.GLOW)
		puff(p,v*1.17,ASH.lerp(DIRT,rng.randf()*.42),.91,1.9,rng.randf_range(4.,9.),rng.randf_range(2.2,5.),-1,.49,Source.BLAST)

func house_break(p:Vector3,extent:Vector3,axis:Vector3)->void:
	if p.distance_squared_to(front)>186.*186.:return
	var other:=axis.cross(Vector3.UP)
	var n:=_spray(16)
	for i in n:
		var angle:=TAU*i/n+rng.randf_range(-.15,.15)
		var outward:=axis*cos(angle)+other*sin(angle)
		var off:=axis*cos(angle)*extent.x+other*sin(angle)*extent.z
		var src:=p+off*.75+Vector3.UP*rng.randf_range(.38,extent.y*.44)
		puff(src,outward*rng.randf_range(.9,2.8)+Vector3.UP*.85,Color(.49,.42,.333),.51,1.28,3.27,1.36,-1,0.,Source.DEBRIS)

func breakage(p:Vector3,kind:String)->void:
	if elapsed-last_debris<.035 or p.distance_squared_to(front)>325.*325.:return
	last_debris=elapsed
	var tone:=DIRT
	if kind in ["glass","window","pane"]:tone=Color(.66,.78,.79)
	elif kind in ["tree","leaf","bush"]:tone=Color(.382,.354,.187)
	for i in _spray(5):
		puff(p+_perturb(.78,.58),_perturb(.88,1.64),tone,.44,.67,1.95,.72,-1,0.,Source.DEBRIS)

func on_event(e:Dictionary)->void:
	match e.kind:
		"fire":_muzzle(e)
		"hit":_strike(e)
		"wreck":
			burning[e.id]=elapsed
			_blast(e.p+Vector3.UP*.55)

func _floor_at(land,at:Vector2,wet:bool,fallback:float)->float:
	if wet:return 0. # valley/land.gd WATER (the bed is below this level)
	return land.height(at) if _has_height else fallback

func _exhaust(id:int,tr:Trail,base:Transform3D,dt:float,strength:float,fade:float)->void:
	var outlet:=tr.exhaust
	var dice:=outlet.noise
	var rate:float=(3.8+4.45*strength)*RATE[quality]
	outlet.remaining-=dt*rate
	while outlet.remaining<=0.:
		var age:float=-outlet.remaining/rate
		outlet.remaining+=dice.randf_range(.69,1.31)
		var mount:=tr.pose.interpolate_with(base,1.-age/dt)
		var pipe:Vector3=PORTS[tr.model]
		pipe.x*=tr.pipe
		tr.pipe=-tr.pipe
		var vel:=mount.basis.z*dice.randf_range(1.34,1.9)+Vector3.UP*dice.randf_range(.3,.53)
		vel+=tr.momentum*.12
		var port:=mount*pipe
		if port.y<=0.:continue
		puff(port,vel,SOOT,(.25+.14*strength)*fade,.38,dice.randf_range(1.46,1.91),
				dice.randf_range(.82,1.08),-1,0.,Source.PIPE,id,age,dice)

func _fire(id:int,tr:Trail,base:Transform3D,dt:float,wreck_age:float)->void:
	var outlet:=tr.fire
	var dice:=outlet.noise
	var rate:float=13.33*RATE[quality]
	outlet.remaining-=dt*rate
	while outlet.remaining<=0.:
		var age:float=-outlet.remaining/rate
		outlet.remaining+=dice.randf_range(.72,1.28)
		var hot:=1.-smoothstep(19.,23.,wreck_age-age)
		var strength:=1.-smoothstep(49.,64.,wreck_age-age)
		var origin:=tr.pose.interpolate_with(base,1.-age/dt)*Vector3(.17,1.73,1.51)
		var v:=Vector3.UP*dice.randf_range(2.4,5.1)+WIND*dice.randf_range(.51,.78)
		if hot>0.:
			puff(origin+_perturb(.44,.3,dice),v*1.16,BLAZE.lerp(FLARE,dice.randf()),.95*hot,
					dice.randf_range(2.44,3.21),2.37,dice.randf_range(.35,.48),2,0.,Source.FIRE,id,age,dice)
		if dice.randf()<.48+.24*hot:
			var color:=ASH.lerp(SMOKE,.28-.245*hot)
			puff(origin+_perturb(.32,.39+hot,dice),v,color,.92*strength,1.41,dice.randf_range(7.2,8.6),
					dice.randf_range(5.1,6.1),-1,.06+.28*hot,Source.PLUME,id,age,dice)

# Thin secondary foam first, leaving reserve for shots and paired crests.
func _foam_room()->int:
	return mini(_free.size(),LIMIT[0]+LIMIT[1]-_used[0]-_used[1])

# At the largest suspension slope a leading shoe is less than 2 m below
# the centre. Check the centre support too: a shoe can overhang the deck.
func _can_reach_water(land,p:Vector3)->bool:
	return p.y<2.4 and (not _has_height or land.height(Vector2(p.x,p.z))<2.4)

# Snapshot depth tunes displacement, but cannot wet a dry corner.
func _immersion(land,at:Vector2,depth:float)->float:
	if not land.wet(at):return 0.
	var local:float=-land.height(at) if _has_height else .35
	var bite:=smoothstep(.025,.22,local)
	var strength:=.42+.58*smoothstep(.05,.95,lerpf(local,depth,.55))
	return bite*strength*(1.-smoothstep(1.28,2.58,depth))

func _bow(land,id:int,tr:Trail,base:Transform3D,dt:float,span:float,fade:float,depth:float)->void:
	# Sample both leading shoes at the same distance, including in reverse.
	# Pitch, recoil, a pivot and repeated physics poses cannot pump the bow.
	var axis:=Vector3(base.basis.z.x,0.,base.basis.z.z).normalized()
	var run:=(base.origin-tr.pose.origin).dot(axis)
	var speed:=minf(absf(run)/span,14.)
	var drive:=smoothstep(.2,1.4,speed)*(.31+.69*smoothstep(.8,10.,speed))*fade
	if drive<.025:return
	var outlet:=tr.bow
	var dice:=outlet.noise
	outlet.remaining-=absf(run)
	while outlet.remaining<=0.:
		var t:=1.+outlet.remaining/absf(run)
		outlet.remaining+=(.31+.027*speed)*dice.randf_range(.88,1.12)/RATE[quality]
		var room:=_foam_room()
		if room<40:continue
		var mount:=tr.pose.interpolate_with(base,t)
		if not _can_reach_water(land,mount.origin):continue
		var lip:=dice.randf()<smoothstep(48.,142.,room)
		var drops:=(1.+quality)*smoothstep(56.,160.,_spare.size())
		var age:=dt*(1.-t)
		var ahead:=Vector3(mount.basis.z.x,0.,mount.basis.z.z).normalized()*signf(run)
		var nose:=mount.origin+ahead*2.79
		nose.y=.045
		for side in [-1.,1.]:
			var out:=ahead.cross(Vector3.UP)*float(side)
			var p:=nose+out*(GAUGE+.15)
			var power:=drive*_immersion(land,Vector2(p.x,p.z),depth)
			if power<.02:continue
			# Two swept half-crests meet just ahead of the hull. Check the
			# inner end separately on an oblique entry or along a bank.
			var crest:=nose+out*.71+ahead*.19
			var swell:=minf(power,drive*_immersion(land,Vector2(crest.x,crest.z),depth))
			if swell>.02:
				var life:=.17+.07*swell
				var roll:=ahead*(speed*.81)+out*.51+Vector3.UP*(4.9*life)
				puff(crest,roll,FOAM,.68*swell,1.84,2.32,life,-1,0.,Source.WAKE,id,age,dice,
						(out-ahead*.25).normalized())
			# A low breaking lip and fine, faster droplets at the outside edge.
			if lip:
				var life:=dice.randf_range(.21,.27)+.15*power
				var jet:=ahead*(speed*.4)+out*(1.5+1.55*power)+Vector3.UP*(4.9*life)
				puff(p,jet,SPRAY,.54*power,.34,.55+.47*power,life,-1,0.,Source.WAKE,id,age,dice)
			var detail:=sqrt(power*(1.-smoothstep(44.,88.,p.distance_to(front))))
			for j in roundi(drops*detail):
				var drop:=out*dice.randf_range(1.6,3.6)+ahead*speed*dice.randf_range(.18,.65)
				drop.y=dice.randf_range(1.25,2.5)+2.15*power
				_spark(p,drop,Color(.43,.54,.58)*detail,.62,.039,.095,true,age,id)

func _contact(land,mount:Transform3D,id:int,side:float,sign_z:float,power:float,age:float,dice:RandomNumberGenerator,depth:float)->void:
	var lateral:=mount.basis.x*side
	var back:=mount.basis.z*sign_z
	var p:=mount*Vector3(side*(GAUGE+dice.randf_range(-.06,.15)),0.,sign_z*dice.randf_range(1.87,2.34))
	var at:=Vector2(p.x,p.z)
	var v:=lateral*dice.randf_range(.51,.86)+back*(.4+power*1.48)
	if land.wet(at):
		# Churn at the leaving end stays flat against the existing wake marks.
		if not _can_reach_water(land,mount.origin) or dice.randf()>=smoothstep(68.,158.,_foam_room()):return
		power*=_immersion(land,at,depth)
		p.y=.038
		var life:=.25+.1*power
		v.y=4.9*life
		var trail:=back+lateral*.38
		puff(p,v,SPRAY,.34*power,.76,1.62,life,-1,0.,Source.WAKE,id,age,dice,
				Vector3(trail.x,0.,trail.z).normalized())
	else:
		if _has_height:p.y=land.height(at)
		# wet() deliberately excludes the last 25 mm of water.
		if p.y<0.:return
		p.y+=dice.randf_range(.15,.26)
		v.y=dice.randf_range(.43,.86)
		var road:bool=_has_road and land.road(at)
		var tint:=DIRT.lerp(SMOKE,dice.randf_range(.025,.16) if road else dice.randf_range(0.,.06))
		puff(p,v,tint,(.12 if road else .26)*power,.56,1.22+1.46*power,
				dice.randf_range(1.12,1.51),-1,0.,Source.DUST,id,age,dice)

func _tracks_at(land,id:int,tr:Trail,base:Transform3D,dt:float,span:float,fade:float,depth:float)->void:
	_bow(land,id,tr,base,dt,span,fade,depth)
	for i in 2:
		var side:float=2.*i-1.
		var shoe:=Vector3(side*GAUGE,0.,0.)
		var motion:=base*shoe-tr.pose*shoe
		motion.y=0.
		var travel:=motion.length()
		if travel<.0001:continue
		var speed:=travel/span
		var power:float=(.16+.84*smoothstep(.7,10.,speed))*smoothstep(.12,1.1,speed)*fade
		var sign_z:float=1. if motion.dot(base.basis.z)<0. else -1.
		var outlet:=tr.belts[i]
		outlet.remaining-=travel
		while outlet.remaining<=0.:
			var fraction:=1.+outlet.remaining/travel
			outlet.remaining+=outlet.noise.randf_range(.71,1.16)/RATE[quality]
			if power>.025:
				var mount:=tr.pose.interpolate_with(base,fraction)
				_contact(land,mount,id,side,sign_z,power,dt*(1.-fraction),outlet.noise,depth)

func _vehicle_emissions(dt:float,units:Array,land)->void:
	_frame+=1
	for s in units:
		if not s.get("active",true):continue
		var id:int=s.id
		var base:Transform3D=s.pose
		var model:int=s.type
		var live:bool=s.live
		if live:burning.erase(id)
		var burning_now:bool=s.blaze>0. or burning.has(id)
		var fade:=1.-smoothstep(139.,172.,base.origin.distance_to(front))
		if not burning_now and (not live or fade<=0.):continue
		var tr:Trail=_tracks.get(id)
		# Never connect distinct lives, a model change, a teleport or a long stall.
		if tr==null or tr.live!=live or tr.model!=model or dt>.4 or tr.pose.origin.distance_to(base.origin)>.64+16.*dt or tr.pose.basis.z.dot(base.basis.z)<.75:
			tr=Trail.new(id,base,model,live)
			_tracks[id]=tr
		var first:=tr.frame==0
		tr.frame=_frame
		var span:=tr.idle+dt
		var delta:=base.origin-tr.pose.origin
		var moved:=Vector2(delta.x,delta.z).length()
		var turned:=tr.pose.basis.x.distance_to(base.basis.x)
		if moved>.0001 or turned>.0001:
			# Physics may have advanced by one or several fixed ticks between
			# samples. Use measured chassis velocity only if the pose agrees.
			var velocity:Vector3=s.get("velocity",Vector3.ZERO)
			var measured:=Vector2(velocity.x,velocity.z).length()
			if moved>.0001 and measured>.1 and delta.dot(velocity)>0.:
				var travel_time:=moved/measured
				if absf(travel_time-span)<.018:span=travel_time
			tr.momentum=(delta/span).limit_length(14.)
			tr.idle=0.
			if live and fade>0.:
				var depth:=maxf(0.,float(s.get("depth",0.0)))
				_tracks_at(land,id,tr,base,dt,span,fade,depth if depth>0. else maxf(0.,-base.origin.y))
		else:
			# Render can run faster than the fixed physics step.
			tr.idle=0. if first else minf(.08,span)
			if span>.04:tr.momentum=Vector3.ZERO
		var window:=minf(dt,.4)
		if burning_now:
			_fire(id,tr,base,window,0. if live else elapsed-float(burning.get(id,elapsed)))
		if live and fade>0. and not s.faults.has("motor"):
			_exhaust(id,tr,base,window,smoothstep(1.7,10.,tr.momentum.length()),fade)
		tr.pose=base
	for id in _tracks.keys():
		if _tracks[id].frame!=_frame:_tracks.erase(id)

func _card(idx:int,p:Vector3,xx:Vector3,yy:Vector3,shade:Color)->void:
	var i:=counts[idx]
	if i>=CAP[idx] or shade.a<.007:return
	arrays[idx].set_instance_transform(i,Transform3D(Basis(xx,yy,-forward),p))
	arrays[idx].set_instance_color(i,shade)
	counts[idx]=i+1

func _billboard(idx:int,p:Vector3,diameter:float,angle:float,tint:Color)->void:
	var u:=cos(angle)*diameter
	var v:=sin(angle)*diameter
	_card(idx,p,right*u+up*v,up*u-right*v,tint)

func _outside(offset:Vector3,depth:float,margin:float)->bool:
	return absf(offset.dot(right))>depth*_view.x+margin or absf(offset.dot(up))>depth*_view.y+margin

# This is the same radius used by Flight.cloud_entry(), including the final
# two seconds. No wind, lagging puffs, timers or random state for the screen.
static func screen_radius(c:Dictionary)->float:
	return maxf(0.,c.r)*clampf(c.life*.5,0.,1.)

const SECTIONS := [-.78,-.41,0.,.42,.78,.958]

func _screen_clouds(clouds:Array)->void:
	screen_count=0
	_fog.clear()
	_fog_near=INF
	for c in clouds:
		var r:=screen_radius(c)
		var center:Vector3=c.p
		var offset:=center-front
		var depth:=offset.dot(forward)
		# A ray must cross 0.90 m to obscure a target. Feather the boundary.
		var opacity:=smoothstep(.78,1.08,minf(2.*r,depth+r))
		if opacity<=0. or _outside(offset,maxf(0.,depth+r),r*1.5):continue
		_fog_near=minf(_fog_near,depth-r)
		_fog.append(Vector4(offset.x,offset.y,offset.z,r*r-offset.length_squared()))
		var phase:float=float(c.get("id",0))*2.39996+(17.-float(c.life))*.27
		# Cross sections continue in front of an eye inside the sphere, even
		# when its centre is behind the camera. Feather each near-plane crossing.
		for j in 6:
			var z:float=SECTIONS[j]
			var d:=depth+r*z
			if d<=_clip:continue
			var size:=2.8*r*sqrt(1.-z*z)
			var color:=SMOKE.lerp(ASH,.09+.06*sin(phase+j*2.4))
			color.a=opacity*.79*smoothstep(_clip,_clip+minf(.49,.14*r),d)
			_billboard(j%2,center+forward*(z*r),size,phase*(1. if j%2 else -.84)+j*2.4,color)
		# Six softer, asymmetric rolls break up the edge without changing the core.
		for j in 6:
			var angle:=j*TAU/6.+phase*.19
			var wave:=sin(j*2.4+phase*1.38)
			var p:=center+(right*cos(angle)+up*sin(angle))*r*(.58+.048*wave)
			p+=forward*(r*.21*wave)
			var d:=forward.dot(p-front)
			if d<=_clip:continue
			var tint:=SMOKE.lerp(ASH,.13+.08*wave)
			tint.a=opacity*.59*smoothstep(_clip,_clip+minf(.62,.23*r),d)
			_billboard(j%2,p,r*(1.21-.12*wave),angle+phase,tint)
		screen_count+=1

# Other cards can draw after the smoke batch. Attenuate their centres by
# the ray length inside the sphere, including the case of an eye inside.
func _transmission(offset:Vector3)->float:
	var distance:=offset.length()
	var axis:=offset/maxf(distance,.001)
	var fraction:=1.
	for sphere in _fog:
		var shift:=Vector3(sphere.x,sphere.y,sphere.z)
		var along:=shift.dot(axis)
		var disc:=sphere.w+along*along
		if disc<=0.:continue
		var half:=sqrt(disc)
		var path:=minf(distance,along+half)-maxf(.0,along-half)
		fraction*=1.-smoothstep(.35,1.5,path)
		if fraction<.007:return 0.
	return fraction

func _stream(p:Vector3,velocity:Vector3,width:float,span:float,colour:Color,tracer:=false)->void:
	var offset:=p-front
	var depth:=offset.dot(forward)
	if depth<=_clip or _outside(offset,depth,span+width):return
	var speed:=velocity.length()
	if speed<.001:return
	# Perspective derivative at this point. An off-axis round receding
	# along the sight line is a point even when far from the reticle.
	var projection:=velocity-offset*(velocity.dot(forward)/depth)
	var length:=projection.length()
	var axis:=projection/length if length>.0001 else up
	var side:=axis.cross(forward)
	var reach:float=span*minf(1.5,length/speed)*minf(1.,speed*.5)
	var extra:=clampf(.0012*_view.y*depth,.002,.17)
	# The hot tracer retains a faint scattered glint in dense fog.
	colour.a*=smoothstep(_clip,_clip+.28,depth)
	if depth>=_fog_near:colour.a*=maxf(.055 if tracer else 0.,_transmission(offset))
	_card(3,p-axis*(reach*.5),side*(width+extra),axis*(width+reach),colour)

func _advance(dt:float,land)->void:
	elapsed+=dt
	light_time=maxf(0.,light_time-dt)
	var attenuation:=1.-smoothstep(196.,220.,front.distance_to(light.global_position)) if light_time>0. else 0.
	var energy:=light_start*pow(light_time/.124,2.)*attenuation
	if light.visible or energy>.001:
		light.light_energy=energy if energy>.001 else 0.
	for id in burning.keys():
		if elapsed-float(burning[id])>=64.:burning.erase(id)
	if dt<1.1:_pressure(land)
	else:_waves.clear()
	for j in range(cloud_list.size()-1,-1,-1):
		var item:=cloud_list[j]
		if item.time+dt>=item.life:
			_used[item.idx]-=1
			_free.append(item)
			cloud_list[j]=cloud_list.back()
			cloud_list.pop_back()
		else:
			_move_puff(item,dt)
			item.time+=dt
	for j in range(shards.size()-1,-1,-1):
		var mote:=shards[j]
		if mote.left>dt:
			_move_shard(mote,dt)
			var at:=Vector2(mote.p.x,mote.p.z)
			var floor_y:float=land.height(at) if _has_height else 0.
			if floor_y<0. and (mote.water or land.wet(at)):floor_y=0.
			if mote.p.y>floor_y:
				if mote.v.y<0.:mote.contact=smoothstep(0.,.035-mote.v.y*.042,mote.p.y-floor_y)
				continue
		_spare.append(mote)
		shards[j]=shards.back()
		shards.pop_back()

func _draw_rounds(shells:Array,dt:float)->void:
	# A result camera keeps moving over a frozen simulation. Allow repeated
	# physics samples at high FPS, then fade the stopped tracer in place.
	var prior:=_rounds.size()
	if dt>0.:
		_rounds.resize(shells.size())
		_held.resize(shells.size())
	for j in shells.size():
		var shell:Dictionary=shells[j]
		var p:Vector3=shell.p
		var held:=0.
		if j<prior and _rounds[j]==p:held=_held[j]+dt
		if dt>0.:
			_rounds[j]=p
			_held[j]=held
		var gain:=1.-smoothstep(.065,.23,held)
		var offset:=p-front
		var depth:=offset.dot(forward)
		if depth<=_clip or gain<=0.:continue
		_stream(p,shell.v,.094,2.6,Color(1.,.66,.29,.89*gain),true)
		if not _outside(offset,depth,.32):
			var alpha:=.75*gain*smoothstep(_clip,_clip+.28,depth)
			if depth>=_fog_near:alpha*=maxf(.055,_transmission(offset))
			_card(2,p,right*.43,up*.43,Color(1.,.88,.51,alpha))

func _draw_puffs()->void:
	# Sort compact depth keys only for potentially visible cards. 10 low bits
	# hold a stable slot index. Rendering never reorders the simulation pool.
	_order.clear()
	for j in cloud_list.size():
		var item:=cloud_list[j]
		var offset:=item.p-front
		item.depth=forward.dot(offset)
		if item.depth<=_clip or _outside(offset,item.depth,maxf(item.span,item.size)*.72):continue
		_order.append((-roundi(item.depth*4096.)<<10)|j)
	_order.sort()
	for key in _order:
		var item:=cloud_list[key&1023]
		var t:=item.time/item.life
		var diameter:=lerpf(item.span,item.size,1.-pow(1.-t,2.6))
		var alpha:=item.a*(1.-smoothstep(.06,1.,t))
		if item.source in [Source.PIPE,Source.DUST,Source.WAKE,Source.PLUME]:
			alpha*=smoothstep(0.,minf(.088,.12*item.life),item.time)
		if item.owner==0 and _scope>0.:
			# Keep ageing world-space trails under the sight. Reduce the nearby
			# player's own screen coverage, never the target's smoke or the screen.
			if item.source in [Source.MUZZLE,Source.GLOW]:
				alpha*=1.-.74*_scope*(1.-smoothstep(7.,16.,item.depth))
			else:
				alpha*=1.-.97*_scope*(1.-smoothstep(2.,9.,item.depth))
		if item.depth>=_fog_near:alpha*=_transmission(item.p-front)
		if alpha<.007:continue
		var tint:=item.color
		if item.heat>0.:tint=tint.lerp(Color(1.,.54,.194),clampf(1.-t/item.heat,0.,1.))
		tint.a=alpha*smoothstep(_clip,maxf(_clip+.13,diameter*.26),item.depth)
		if item.ridge!=Vector3.ZERO:
			# Project the tangent like a tracer. A crest seen exactly end-on
			# has no width and would submit a singular transform.
			var rim:=item.ridge-(item.p-front)*(item.ridge.dot(forward)/item.depth)
			if rim.length_squared()<.001:continue
			rim=rim.limit_length(1.1)*diameter
			_card(item.idx,item.p,rim,rim.cross(forward)*.19,tint)
		else:
			_billboard(item.idx,item.p,diameter,item.angle+item.spin*item.time,tint)

func tick(dt:float,cam:Camera3D,units:Array,clouds:Array,shells:Array,land,optic:bool)->void:
	if arrays.size()!=4:return
	var ct:=cam.global_transform
	front=ct.origin
	right=ct.basis.x
	up=ct.basis.y
	forward=-ct.basis.z
	var projection:=cam.get_camera_projection()
	_view=Vector2(1./projection.x.x,1./projection.y.y)
	_clip=maxf(.095,cam.near)
	# A zero step only reprojects the current state. Never catch up a long
	# pause with a queue of emissions at the last pose.
	if dt>0. and is_finite(dt):
		_has_height=land!=null and land.has_method("height")
		_has_road=land!=null and land.has_method("road")
		_scope=move_toward(_scope,1. if optic else 0.,dt*15.)
		_advance(dt,land)
		_vehicle_emissions(dt,units,land)
	counts.fill(0)
	_screen_clouds(clouds)
	# Authoritative shells get slots ahead of decorative fragments.
	_draw_rounds(shells,dt if dt>0. and is_finite(dt) else 0.)
	_draw_puffs()
	for mote in shards:
		var alpha:=mote.contact*smoothstep(.0,.6,mote.left/mote.life)
		if mote.water and mote.owner>=0:
			alpha*=smoothstep(0.,.035,mote.life-mote.left)
			if mote.owner==0 and _scope>0.:
				alpha*=1.-.97*_scope*(1.-smoothstep(2.,9.,mote.p.distance_to(front)))
		_stream(mote.p,mote.v,mote.w,mote.length,Color(mote.c,alpha))
	for i in 4:arrays[i].visible_instance_count=counts[i]
