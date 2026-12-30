extends SceneTree
## Run from the project root with Godot 4.7.2 --headless --script res://lab/particles.gd
## Optional user arguments after -- are --profile-only, --frames=N or --view.
const Atmosphere=preload("res://vfx/atmosphere.gd")
const Battle=preload("res://forces/battle.gd")
const Flight=preload("res://forces/trajectory.gd")
const Vehicle=preload("res://forces/vehicle.gd")
const Land=preload("res://valley/land.gd")
const Sight=preload("res://director/observer.gd")
const Flat=preload("res://forces/lab/flat.gd")
const ATLAS="res://vfx/clouds.dat"
const DIGEST="10dcc479feb2a4567bd3b84c8a89ab784353606108d0e9fb3f697f773451b4bc"
const HZ=[15,24,30,60,75,120,144,240]
const DT=1./60.
const FIRE={"kind":"fire","id":0,"dir":Vector3.FORWARD,"p":Vector3(0,2.29,-4.87)}
const HIT={"kind":"hit","p":Vector3(1.,1.7,-23.),"n":Vector3.BACK,"ammo":1,"victim":1,"mat":"metal"}
const WRECK={"kind":"wreck","id":1,"p":Vector3(2.,0.,-23.)}
const FOG={"p":Vector3(0.,2.,-31.),"r":11.9,"life":4.,"id":1}

class Bank extends Flat:
	func wet(p:Vector2)->bool:return p.x>=0.
	func height(p:Vector2)->float:return -.53 if wet(p) else 0.

# The dummy driver does not rasterise. Capture the exact card submissions
# before the driver and sample actual atlas alpha on specified sight lines.
class Probe extends Atmosphere:
	var capture:=false
	var cards:Array[Dictionary]=[]
	func _card(idx:int,p:Vector3,xx:Vector3,yy:Vector3,shade:Color)->void:
		var slot:=counts[idx]
		super(idx,p,xx,yy,shade)
		if capture and counts[idx]>slot:
			cards.append({"idx":idx,"p":p,"x":xx,"y":yy,"c":shade})

var cam:=Camera3D.new()
var fx
var bank:=Bank.new()
var field:=Flat.new()
var textures:Array[Image]=[]
var checks:=0
var failed:=0
var frames:=240
var profile_only:=false

func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--profile-only":profile_only=true
		elif arg.begins_with("--frames="):frames=clampi(arg.get_slice("=",1).to_int(),60,10000)
	call_deferred("run")

func check(ok:bool,label:String)->void:
	checks+=1
	if ok:return
	failed+=1
	if failed<=12:printerr("FAIL ",label)

func _camera(pos:=Vector3(0.,2.,12.),fov:=56.)->void:
	cam.global_transform=Transform3D(Basis.IDENTITY,pos)
	cam.fov=fov
	cam.near=.095
	cam.far=2900.

func _unit(id:=0,x:=-7.,z:=0.)->Dictionary:
	return {"active":true,"live":true,"id":id,"type":id%2,"blaze":0.,"faults":{},
		"pose":Transform3D(Basis.IDENTITY,Vector3(x,0.,z)),"velocity":Vector3.FORWARD*11.,"speed":11.}

func _atlas()->void:
	var sha:=FileAccess.get_sha256(ATLAS)
	check(sha==DIGEST,"original atlas checksum")
	var f:=FileAccess.open(ATLAS,FileAccess.READ)
	for i in 4:
		var n:=f.get_32()
		check(n==[144,144,96,96][i],"atlas dimensions")
		textures.append(Image.create_from_data(n,n,false,Image.FORMAT_RGBA8,f.get_buffer(n*n*4)))
		check(fx.bank[i].get_width()==n and fx.arrays[i].mesh.material.albedo_texture==fx.bank[i],"live atlas binding")
	check(f.get_position()==f.get_length(),"atlas exact length")
	f.close()
	print("ATLAS ",sha," Godot ",Engine.get_version_info().string," display=",DisplayServer.get_name())

func _caps()->bool:
	if fx.cloud_list.size()>489 or fx.shards.size()>284 or fx.arrays.size()!=4:return false
	for i in 4:
		if fx.arrays[i].visible_instance_count!=fx.counts[i] or fx.counts[i]>Atmosphere.CAP[i]:return false
	return true

func _percentile(samples:PackedInt64Array,q:float)->float:
	return .001*samples[ceili(q*samples.size())-1]

# This path also runs on the unmodified archive. No instrumented subclass,
# tests, asset loading, motion setup or printing inside the timed interval.
func _profile(quality:int,heavy:bool)->void:
	fx.reset()
	fx.quality=quality
	_camera()
	var cars:=[]
	for i in 8:
		cars.append(_unit(i,(i%4-1.5)*6.,-6.-(i/4)*15.))
	cars[3].blaze=4.
	var screens:=[FOG.duplicate(),{"p":Vector3(-7.,2.,-46.),"life":5.,"r":6.,"id":3}]
	var rounds:=[{"p":Vector3(.25,1.5,-14.),"v":Vector3(0.,3.,-172.)}]
	var pmax:=0
	var smax:=0
	var slots:=PackedInt32Array([0,0,0,0])
	var times:=PackedInt64Array()
	var nodes:int=fx.get_child_count()
	var bounded:=true
	for i in frames+60:
		for j in cars.size():
			cars[j].pose.origin.z=-8.-(j/4)*19.-9.*sin(i*.018+j*.6)
		rounds[0].p.z=-5.-(i%23)*2.9
		var optic:=i%9>=5
		cam.fov=18.5 if optic else 56.
		var start:=Time.get_ticks_usec()
		if heavy or i%95==1:fx.on_event(FIRE)
		if heavy or i%95==16:fx.on_event(HIT)
		if heavy and i%3==0:
			fx.on_event(WRECK)
			fx.breakage(Vector3(0.,1.,-5.),"glass")
		fx.tick(DT,cam,cars,screens,rounds,bank,optic)
		var cost:=Time.get_ticks_usec()-start
		if i>=60:times.append(cost)
		bounded=bounded and _caps() and nodes==fx.get_child_count()
		pmax=maxi(pmax,fx.cloud_list.size())
		smax=maxi(smax,fx.shards.size())
		for j in 4:slots[j]=maxi(slots[j],fx.counts[j])
	times.sort()
	check(bounded,"fixed nodes and capacities")
	var extra:=""
	if fx.get("refused_puffs")!=null:
		extra=" refused=%d/%d"%[fx.refused_puffs,fx.refused_shards]
		if heavy:check(fx.refused_puffs>0 and fx.refused_shards>0,"both budgets exhausted")
	print("CPU %s q%d n=%d median=%.3f p95=%.3f p99=%.3f max=%.3f ms peak=%d/%d slots=%s%s"%[
		"stress" if heavy else "normal",quality,frames,_percentile(times,.5),_percentile(times,.95),
		_percentile(times,.99),times[-1]*.001,pmax,smax,str(slots),extra])

func run()->void:
	root.add_child(cam)
	_camera()
	fx=Atmosphere.new()
	root.add_child(fx)
	fx.build(1)
	_atlas()
	if "--view" in OS.get_cmdline_user_args():
		await _playback()
		fx.free()
		cam.free()
		print("PLAYBACK ",checks-failed,"/",checks," failures=",failed)
		quit(1 if failed>0 else 0)
		return
	for q in 3:
		_profile(q,false)
		_profile(q,true)
	fx.free()
	if not profile_only:
		fx=Probe.new()
		root.add_child(fx)
		fx.build(1)
		_tests()
		fx.free()
	cam.free()
	print("PARTICLES ",checks-failed,"/",checks," failures=",failed)
	quit(1 if failed>0 else 0)

func _capture(dt:float,units:Array,clouds:Array,rounds:Array,land,optic:=false)->Array:
	fx.cards.clear()
	fx.capture=true
	fx.tick(dt,cam,units,clouds,rounds,land,optic)
	fx.capture=false
	return fx.cards.duplicate()

func _alpha(cards:Array,point:Vector3)->float:
	var origin:=cam.global_position
	var dir:=point-origin
	var normal:=cam.global_basis.z
	var trans:=1.
	for card in cards:
		if card.idx>1:continue
		var depth:float=normal.dot(card.p-origin)/normal.dot(dir)
		if depth<0. or depth>1.:continue
		var rel:Vector3=origin+dir*depth-card.p
		var u:float=.5+rel.dot(card.x)/card.x.length_squared()
		var v:float=.5-rel.dot(card.y)/card.y.length_squared()
		if u>=0. and v>=0. and u<1. and v<1.:
			var im:=textures[card.idx]
			var alpha:=im.get_pixel(int(u*im.get_width()),int(v*im.get_height())).a
			trans*=1.-alpha*card.c.a
	return 1.-trans

func _screens()->void:
	_camera()
	fx.reset()
	var c:=FOG.duplicate()
	var saved:=c.duplicate()
	var cards:=_capture(0.,[],[c],[],field)
	check(cards.size()==12 and fx.screen_count==1,"instantaneous smoke volume")
	check(fx.cloud_list.is_empty() and fx.elapsed==0.,"no emission on zero step")
	var center:Vector3=c.p
	var opacity:=PackedFloat32Array()
	for scale in [0.,.5,.75,.9,1.,1.18,1.35]:
		var dir:Vector3=center+Vector3.RIGHT*c.r*scale-cam.position
		opacity.append(_alpha(cards,cam.position+2.*dir))
	print("SCREEN axial alpha r*[0,.5,.75,.9,1,1.18,1.35] ",opacity)
	check(opacity[0]>.98 and opacity[2]>.7 and opacity[5]<.18,"screen core and falloff")
	var seed_state:int=fx.rng.state
	for q in 3:
		fx.quality=q
		cam.fov=Sight.FIELDS[q]
		var current:=_capture(.15,[],[c],[],field,q!=0)
		check(cards==current,"quality and optics preserve all screen cards")
	check(c==saved and fx.rng.state==seed_state,"smoke input and RNG untouched")
	var behind:Vector3=center+Vector3.FORWARD*20.
	fx.puff(behind,Vector3.ZERO,Color.BLACK,1.,3.,5.,1.)
	fx.puff(behind,Vector3.ZERO,Color.WHITE,1.,3.,5.,1.,2)
	check(_capture(0.,[],[c],[],field)==cards,"opaque screen hides distant plumes and additive flashes")
	fx.puff(center+Vector3.BACK*21.,Vector3.ZERO,Color.BLACK,1.,3.,5.,1.)
	check(_capture(0.,[],[c],[],field).size()==cards.size()+1,"near plume remains in front of smoke")
	var traces:=[{"p":Vector3(0,2,-65),"v":Vector3.FORWARD*175.}]
	for j in 40:
		fx.on_event(WRECK)
		fx.on_event(FIRE)
		fx.on_event(HIT)
	var heavy:=_capture(.016,[],[c],traces,field,true)
	check(heavy.slice(0,cards.size())==cards,"screen survives saturated pools")
	check(heavy[cards.size()].idx==3 and heavy[cards.size()+1].idx==2,"priority streak and core")
	var nine:=[]
	for j in 9:
		var copy:=c.duplicate()
		copy.id=j
		nine.append(copy)
	_capture(0.,[],nine,traces,field)
	check(fx.screen_count==9 and _caps(),"all nine smoke screens, shells and overload")
	fx.reset()
	_camera()
	for left in [2.,1.,.5,.15]:
		c.life=left
		var step:=_capture(DT,[],[c],[],field)
		var r:float=11.9*left*.5
		check(absf(fx.screen_radius(c)-r)<.0001,"end-of-life radius")
		var centroid:Vector3=step[2].p
		check(centroid.distance_to(c.p)<.0001 and absf(step[2].x.length()-2.8*r)<.001,"anchored core size")
		var ray:Vector3=c.p+Vector3.RIGHT*.65*r-cam.position
		var inside:=cam.position+ray*2.
		var outside:Vector3=cam.position+(c.p+Vector3.RIGHT*1.35*r-cam.position)*2.
		check(Flight.cloud_entry([c],cam.position,inside)<INF and _alpha(step,inside)>.74,"opacity on masked ray")
		check(Flight.cloud_entry([c],cam.position,outside)==INF and _alpha(step,outside)<.04,"clear ray beyond edge")
	c.life=4.
	c.p=cam.position+Vector3.BACK*2.
	check(_alpha(_capture(.01,[],[c],[],field),cam.position+Vector3.FORWARD*100.)>.92,"eye inside, centre behind eye")
	c.p=cam.position+Vector3.BACK*20.
	check(_capture(.01,[],[c],[],field).is_empty(),"volume behind observer")
	c.p=center
	c.life=.055
	check(Flight.cloud_entry([c],cam.position,center*2.)==INF and _capture(.01,[],[c],[],field).is_empty(),"too short to mask")
	c.life=0.
	check(_capture(.0,[],[c],[],field).is_empty(),"zero-life screen")
	c.life=17.
	c.r=1.55
	c.p+=Vector3(3.,-.2,4.)
	check(_capture(.0,[],[c],[],field)[2].p==c.p,"fresh displaced screen")
	check(_capture(0.,[],[],[],field).is_empty() and fx._fog.is_empty(),"removal without ghost frames")

func _rates()->void:
	var ref:=PackedInt32Array()
	var reference_area:=0.
	for hz in HZ:
		_camera()
		fx.reset()
		fx.quality=1
		var cars:=[_unit(0,-2.),_unit(1,2.),_unit(2,-8.,-22.)]
		cars[2].blaze=8.
		fx.tick(DT,cam,cars,[],[],bank,false)
		var area:=0.
		for i in 4*hz:
			# Repeat real 60 Hz poses on fast displays, skip samples on slow ones.
			var t:=floorf((i+1)*60./hz+.00001)/60.
			for s in cars:s.pose.origin.z=-11.*t-22.*float(s.id==2)
			cam.position.z=12.-11.*t
			if i>=3*hz:
				var batch:=_capture(1./hz,cars,[],[],bank)
				for card in batch:
					if card.idx<2:area+=card.x.length_squared()*card.c.a/hz
			else:fx.tick(1./hz,cam,cars,[],[],bank,false)
		var totals:=PackedInt32Array([fx.emitted[fx.Source.PIPE],fx.emitted[fx.Source.DUST],fx.emitted[fx.Source.WAKE],
			fx.emitted[fx.Source.FIRE],fx.emitted[fx.Source.PLUME]])
		if ref.is_empty():
			ref=totals
			reference_area=area
		print("RATE %3d Hz exhaust/dust/splash/flame/smoke=%s mean_area=%.2f"%[hz,str(totals),area])
		for k in totals.size():
			check(totals[k]>10 and absi(totals[k]-ref[k])<=2,"rate consistency %d Hz emitter %d"%[hz,k])
		check(absf(area/reference_area-1.)<.06,"mean alpha-weighted area at %d Hz"%hz)
		check(absf(fx.elapsed-4.-DT)<.0001 and _caps(),"clock at %d Hz"%hz)

func _motion()->void:
	fx.reset()
	fx.quality=1
	_camera()
	var s:=_unit(0,0.)
	for i in 90:fx.tick(DT,cam,[s],[],[],bank,false)
	check(fx.emitted[fx.Source.PIPE]>1,"idle exhaust")
	check(fx.emitted[fx.Source.DUST]+fx.emitted[fx.Source.WAKE]==0,"frozen pose despite reported speed")
	s.faults.motor=8.
	var pipes:int=fx.emitted[fx.Source.PIPE]
	var dry:=0
	var wet:=0
	var split:=true
	for i in 120:
		s.pose.origin.z-=11.*DT
		fx.tick(DT,cam,[s],[],[],bank,false)
		for item in fx.cloud_list:
			if item.time>=DT:continue
			if item.source==fx.Source.DUST:
				dry+=1
				split=split and item.p.x<0. and item.p.z>s.pose.origin.z+1.8 and item.p.y<.31 and item.v.z>0.
			if item.source==fx.Source.WAKE:
				wet+=1
				split=split and item.p.x>0. and item.p.y>0. and item.p.y<.15
	check(fx.emitted[fx.Source.PIPE]==pipes,"motor fault")
	check(dry>15 and wet>30 and split,"independent contacts on opposite banks")
	for i in 120:fx.tick(DT,cam,[s],[],[],bank,false)
	check(fx.cloud_list.is_empty() and fx.shards.is_empty(),"no wake or dust after stopping")
	var prior:PackedInt32Array=fx.emitted.duplicate()
	s.pose.origin=Vector3(-55.,0.,-30.)
	fx.tick(DT,cam,[s],[],[],bank,false)
	s.active=false
	fx.tick(DT,cam,[s],[],[],bank,false)
	s.active=true
	s.pose.origin=Vector3(-10.,0.,-28.)
	fx.tick(DT,cam,[s],[],[],bank,false)
	check(fx.emitted==prior,"teleport, gap, reactivation")
	var backward:=0
	for i in 100:
		s.pose.origin.z+=5.*DT
		fx.tick(DT,cam,[s],[],[],bank,false)
		for item in fx.cloud_list:
			if item.time<DT and item.source==fx.Source.DUST and item.p.z<s.pose.origin.z-1.8 and item.v.z<0.:backward+=1
	check(backward>12,"reverse with stale positive speed")
	fx.reset()
	s.pose=Transform3D(Basis.IDENTITY,Vector3(-9.,0.,-1.))
	var pivot:=[false,false]
	for i in 210:
		s.pose.basis=Basis(Vector3.UP,.9*i*DT)
		fx.tick(DT,cam,[s],[],[],field,false)
		for item in fx.cloud_list:
			if item.time<DT and item.source==fx.Source.DUST:
				var local:Vector3=s.pose.affine_inverse()*item.p
				if local.x*local.z>0.:pivot[int(local.x>0.)]=true
	check(pivot[0] and pivot[1],"counter-rotating tracks")
	print("CONTACT split dry=",dry," wet=",wet," reverse=",backward," pivot=",pivot)

func _terrain()->void:
	var land:=Land.new()
	for model in 2:
		for ford in [false,true]:
			fx.reset()
			var x:float=-345. if ford else 0.
			var v:=Vehicle.new(0,model,0,Vector2(x,8.),0.,"player",1)
			v.ground(land,true)
			v.speed=8.
			_camera(v.pose.origin+Vector3(0,3,12))
			var grounded:=true
			var pipes_on_side:=[false,false]
			for i in 102:
				v.drive(land,DT,{"throttle":1.})
				fx.tick(DT,cam,[v.snapshot()],[],[],land,false)
				for item in fx.cloud_list:
					if item.time>=DT:continue
					var at:=Vector2(item.p.x,item.p.z)
					if item.source==fx.Source.DUST:
						grounded=grounded and not land.wet(at) and absf(item.p.y-3.45)<.11
					if item.source==fx.Source.WAKE:
						grounded=grounded and land.wet(at) and item.p.y>=0. and item.p.y<.15
					if item.source==fx.Source.PIPE:
						var local:Vector3=v.pose.affine_inverse()*item.p
						var port:=Vector3(.756,1.493,3.037) if model==0 else Vector3(.812,1.445,3.053)
						if absf(absf(local.x)-port.x)<.04 and absf(local.y-port.y)<.06 and absf(local.z-port.z)<.29:
							pipes_on_side[int(local.x>0.)]=true
			check(grounded and pipes_on_side[0] and pipes_on_side[1],"real terrain and twin exhaust locations")
			check(fx.emitted[fx.Source.WAKE if ford else fx.Source.DUST]>6,"real contacts")
			check(fx.emitted[fx.Source.DUST if ford else fx.Source.WAKE]==0,"no spray on bridge or dust at ford")
			print("LAND model=",model," ford=",ford," z=",snappedf(v.p.y,.01)," dust=",fx.emitted[fx.Source.DUST]," water=",fx.emitted[fx.Source.WAKE]," ports=",pipes_on_side)
			for i in 265:
				v.drive(land,DT,{"brake":true})
				fx.tick(DT,cam,[v.snapshot()],[],[],land,false)
			var settled:bool=v.speed==0.
			for item in fx.cloud_list:
				settled=settled and item.source==fx.Source.PIPE
			check(settled,"vehicle braking and decay")
			land.reset()
	_camera()
	fx.reset()
	fx.on_event(FIRE)
	fx.tick(DT,cam,[],[],[],land,false)
	check(fx.emitted[fx.Source.PRESSURE]>0 and fx.emitted[fx.Source.WAKE]==0,"muzzle pressure on bridge")
	fx.reset()
	var water_shot:=FIRE.duplicate()
	water_shot.p.x=-345.
	fx.on_event(water_shot)
	fx.tick(DT,cam,[],[],[],land,false)
	check(fx.emitted[fx.Source.PRESSURE]==0 and fx.emitted[fx.Source.WAKE]>0,"muzzle pressure above ford")
	# Actual 60 Hz range session with unmodified terrain, simulation and rig.
	var sim:=Battle.new(land,3,0,1,172)
	var rig:=Sight.new(cam)
	fx.reset()
	rig.reset(sim.sample()[0])
	var shots:=0
	var hits:=0
	var fog_frames:=0
	var input_ok:=true
	var valid:=true
	for i in 1080:
		rig.scope=i%3
		fx.quality=(i/5)%3
		rig.advance(DT,sim.sample()[0],land,sim)
		sim.step(DT,{"trigger":true,"smoke":i==0,"yaw":0.,"pitch":0.})
		var units:=sim.sample()
		var before:=hash([sim.events,sim.shells,sim.clouds,units,sim.rng.state])
		for e in sim.events:
			fx.on_event(e)
			if e.kind=="fire":shots+=1
			if e.kind=="hit":hits+=1
		fx.tick(DT,cam,units,sim.clouds,sim.shells,land,rig.scope!=0)
		if not sim.clouds.is_empty() and fx.screen_count==1:fog_frames+=1
		input_ok=input_ok and before==hash([sim.events,sim.shells,sim.clouds,units,sim.rng.state])
		valid=valid and _caps() and fx.get_child_count()==5
	print("RANGE 1080 physics steps, shots=",shots," impacts=",hits," smoke frames=",fog_frames," unchanged=",input_ok)
	check(input_ok and valid,"read-only simulation and fixed batches")
	check(shots>=3 and hits>=2 and fog_frames>980 and sim.clouds.is_empty() and fx.screen_count==0,"actual fire, hits and complete smoke lifecycle")

func _snapshot()->Array:
	var snap:=[fx.elapsed,fx.rng.state,fx.light_time,fx.light.light_energy,fx.emitted.duplicate()]
	for item in fx.cloud_list:
		snap.append([item.p,item.v,item.time,item.life,item.source,item.angle,item.idx])
	for mote in fx.shards:snap.append([mote.p,mote.v,mote.left])
	return snap

func _time_and_reset()->void:
	fx.reset()
	_camera()
	fx.quality=2
	var s:=_unit()
	s.blaze=2.
	var units:=[s]
	var nodes:=fx.get_child_count() as int
	var pools:Array=fx.arrays.duplicate()
	for j in 32:fx.tick(0.,cam,units,[],[],bank,j%2==0)
	check(fx.cloud_list.is_empty() and fx._tracks.is_empty() and fx.elapsed==0.,"zero start")
	fx.on_event(FIRE)
	fx.on_event(HIT)
	var a:=_capture(.019,units,[FOG],[],bank)
	var state:=_snapshot()
	for j in 75:
		fx.tick(0.,cam,units,[FOG],[],bank,j%2==1)
	check(state==_snapshot() and a==_capture(0.,units,[FOG],[],bank),"zero-delta idempotence")
	cam.rotate_y(PI)
	check(_capture(0.,units,[FOG],[],bank).is_empty() and state==_snapshot(),"paused camera reprojects without emission")
	_camera()
	fx.reset()
	fx.on_event(FIRE)
	fx.on_event(HIT)
	check(a==_capture(.019,units,[FOG],[],bank) and state==_snapshot(),"deterministic restart")
	fx.on_event(WRECK)
	check(fx.light.light_energy>7.,"wreck light priority")
	fx.on_event(FIRE)
	check(fx.light.light_energy>7.,"no override by a weaker flash")
	fx.quality=0
	check(fx.light.light_energy==0.,"switch off light on low quality")
	fx.quality=2
	fx.tick(120.,cam,[],[],[],bank,false)
	check(fx.cloud_list.is_empty() and fx.shards.is_empty() and fx.burning.is_empty() and fx.light.light_energy==0.,"large dt expires everything")
	fx.tick(10000.,cam,units,[],[],bank,false)
	check(fx.cloud_list.size()<24 and fx.shards.is_empty(),"bounded stall catch-up")
	fx.on_event(WRECK)
	fx.on_event(FIRE)
	fx.tick(.016,cam,units,[FOG],[{"p":Vector3.ZERO,"v":Vector3.FORWARD}],bank,true)
	fx.on_event(FIRE)
	fx.reset()
	check(fx._tracks.is_empty() and fx._waves.is_empty() and fx._fog.is_empty() and fx._rounds.is_empty() and fx._held.is_empty(),"forget all history")
	check(fx._free.size()==489 and fx._spare.size()==284 and fx.light.light_energy==0. and fx.elapsed==0.,"all slots returned")
	check(fx.counts==PackedInt32Array([0,0,0,0]) and _caps() and fx.burning.is_empty() and fx._scope==0.,"nothing drawn after restart")
	for j in 30:
		fx.build(j%3)
		fx.on_event(WRECK)
		fx.tick(DT,cam,units,[FOG],[],bank,true)
		fx.reset()
	check(fx.get_child_count()==nodes and fx.arrays==pools and fx.bank.size()==4,"rebuilds reuse nodes, buffers and textures")
	check(_capture(DT,[],[],[],bank).is_empty(),"no residue on next tick")

func _trajectories()->void:
	_camera()
	var first:=[]
	var error:=0.
	for steps in [1,2,5,12,30,60,120]:
		fx.reset()
		fx.puff(Vector3(1.,3.,-4.),Vector3(5.,2.76,-4.),Color.WHITE,.86,.8,3.,2.)
		fx._spark(Vector3(-2.,4.,-2.),Vector3(6.,3.,-9.),Color.WHITE,1.,.074,.17)
		for j in steps:fx.tick(.63/steps,cam,[],[],[],field,false)
		var sample:=[fx.cloud_list[0].p,fx.cloud_list[0].v,fx.shards[0].p,fx.shards[0].v]
		if first.is_empty():first=sample
		for k in 4:error=maxf(error,first[k].distance_to(sample[k]))
	print("INTEGRATION 630 ms, max position/velocity delta=",error)
	check(error<.0001,"closed form at different steps and across the drag threshold")
	fx.reset()
	fx._spark(Vector3(0.,.012,0.),Vector3.DOWN,Color.WHITE,2.,.07,.1)
	fx.tick(.02,cam,[],[],[],field,false)
	check(fx.shards.is_empty(),"shard at terrain contact")
	var splash:=HIT.duplicate()
	splash.victim=-1
	splash.mat="water"
	splash.n=Vector3.UP
	splash.p=Vector3(1.,0.,-6.)
	fx.on_event(splash)
	check(fx.emitted[fx.Source.WAKE]>0 and fx.emitted[fx.Source.HIT]==0,"water impact, no dirt")
	var above:=true
	var downward:=false
	for j in 90:
		fx.tick(DT,cam,[],[],[],bank,false)
		for mote in fx.shards:above=above and mote.p.y>0.
		for item in fx.cloud_list:
			if item.source==fx.Source.WAKE:
				above=above and item.p.y>=0.
				downward=downward or item.v.y<-.1
	check(above and downward and fx.shards.is_empty() and fx.cloud_list.is_empty(),"spray rises, falls and clears")
	fx.reset()
	fx.puff(Vector3(0.,2.,-6.),Vector3.ZERO,Color.WHITE,.9,.5,1.,.8)
	var peak:=0.
	var tail:=1.
	var last:=0.
	var jump:=0.
	for j in 65:
		var batch:=_capture(.0125,[],[],[],field)
		var alpha:float=0. if batch.is_empty() else batch[0].c.a
		if j>0:jump=maxf(jump,absf(alpha-last))
		if j==60:tail=alpha
		peak=maxf(peak,alpha)
		last=alpha
	check(peak>.8 and tail<.04 and jump<.03 and last==0.,"smooth opacity tail")
	var round_state:=[{"p":Vector3(0.,2.,-10.),"v":Vector3(5.,1.,-155.)}]
	var trail:=_capture(DT,[],[],round_state,field)
	check(trail.size()==2 and trail[0].y.dot(Vector3(5.,1.,0.))>0. and trail[1].p==round_state[0].p,"true projected tracer axis")
	for j in 4:fx.tick(1./240.,cam,[],[],round_state,field,true)
	check(fx.counts[3]==1,"repeated physics samples keep tracer")
	for j in 24:fx.tick(DT,cam,[],[],round_state,field,false)
	check(fx.counts[2]==0 and fx.counts[3]==0,"frozen result does not suspend a shell")
	round_state[0].p+=Vector3.FORWARD
	check(_capture(.01,[],[],round_state,field).size()==2,"resumed round")
	round_state[0].p=cam.position+Vector3.BACK
	check(_capture(.01,[],[],round_state,field).is_empty(),"no behind-camera glow")
	round_state[0].p=cam.position+Vector3(5.,0.,-14.)
	round_state[0].v=Vector3(5.,0.,-14.)*12.
	var receding:=_capture(.01,[],[],round_state,field)
	check(receding[0].y.length()<.1,"off-axis end-on shell has no false streak")

func _bursts()->void:
	_camera()
	fx.quality=1
	fx.reset()
	var s:=_unit(1,2.,-23.)
	s.live=false
	fx.on_event(WRECK)
	for i in 120:fx.tick(DT,cam,[s],[],[],bank,false)
	check(fx.emitted[fx.Source.FIRE]>12 and fx.emitted[fx.Source.PLUME]>6,"persistent wreck")
	fx.tick(23.,cam,[s],[],[],bank,false)
	var flames:int=fx.emitted[fx.Source.FIRE]
	var smoke:int=fx.emitted[fx.Source.PLUME]
	for i in 90:fx.tick(DT,cam,[s],[],[],bank,false)
	check(fx.emitted[fx.Source.FIRE]==flames and fx.emitted[fx.Source.PLUME]>smoke,"cool wreck loses flame before plume")
	s.live=true
	fx.tick(DT,cam,[s],[],[],bank,false)
	check(not fx.burning.has(s.id),"reused range ID")
	s.blaze=1.
	for i in 30:fx.tick(DT,cam,[s],[],[],bank,false)
	s.blaze=0.
	flames=fx.emitted[fx.Source.FIRE]
	for i in 64:fx.tick(DT,cam,[s],[],[],bank,false)
	check(fx.emitted[fx.Source.FIRE]==flames,"extinguished fire emits no more flame")
	fx.reset()
	var axis:Vector3=FIRE.dir
	var varied:={}
	for k in 8:
		fx.on_event(FIRE)
		varied[fx.cloud_list[0].p]=true
		check((fx.cloud_list[0].p-FIRE.p).cross(axis).length()<.0001,"flash aligned with event")
		fx.tick(3.,cam,[],[],[],field,false)
	check(varied.size()==8,"new shot variation")
	var busy:=true
	var previous:int=fx.get_child_count()
	for i in 180:
		for k in 3:
			fx.on_event(FIRE)
			fx.on_event(HIT)
			fx.on_event(WRECK)
		fx.quality=i%3
		cam.fov=Sight.FIELDS[(i/2)%3]
		fx.tick([.0,.006,.016,.05,.092,.21][i%6],cam,[],[FOG],[],bank,i%2==0)
		busy=busy and _caps() and fx.get_child_count()==previous and fx.screen_count==1
		busy=busy and fx.cloud_list.size()+fx._free.size()==489 and fx.shards.size()+fx._spare.size()==284
	check(busy and fx.refused_puffs>0 and fx.refused_shards>0,"saturation, zero and variable dt, fast mode changes")
	fx.tick(8.,cam,[],[],[],bank,false)
	check(fx.cloud_list.is_empty() and fx.shards.is_empty() and fx.light.light_energy==0.,"all old bursts drained")
	fx.on_event(HIT)
	fx.tick(DT,cam,[],[],[],bank,false)
	check(fx.counts[0]+fx.counts[1]>0 and fx.counts[3]>0,"budgets recover after overload")

func _tests()->void:
	_screens()
	_angles()
	_rates()
	_motion()
	_terrain()
	_time_and_reset()
	_trajectories()
	_bursts()

func _angles()->void:
	fx.reset()
	fx.quality=1
	var min_core:=1.
	var max_halo:=0.
	var c:=FOG.duplicate()
	for k in 24:
		var axis:=Vector3(cos(.09*k)*sin(k*2.4),sin(.09*k),cos(.09*k)*cos(k*2.4))
		var observer:Vector3=c.p+axis*(28.+k*3.)
		_camera(observer)
		cam.look_at(c.p)
		cam.rotate_object_local(Vector3.UP,-.18+.015*k)
		c.life=2.+k*.5
		var cards:=_capture(0.,[],[c],[],field)
		for j in 16:
			var radial:Vector3=cam.global_basis.x*cos(j*TAU/16.)+cam.global_basis.y*sin(j*TAU/16.)
			var core:Vector3=observer+2.*(c.p-observer+radial*c.r*.77)
			var halo:Vector3=observer+2.*(c.p-observer+radial*c.r*1.39)
			if Flight.cloud_entry([c],observer,core)<INF:min_core=minf(min_core,_alpha(cards,core))
			if Flight.cloud_entry([c],observer,halo)==INF:max_halo=maxf(max_halo,_alpha(cards,halo))
	print("ANGLES 24x16 inner_min=%.4f outer_max=%.4f"%[min_core,max_halo])
	check(min_core>.65 and max_halo<.15,"oblique rays through screen")
	_camera(Vector3(-.16,2.46,-.32),8.1)
	fx.tick(.1,cam,[],[],[],field,true)
	fx.on_event(FIRE)
	var samples:=PackedFloat32Array()
	for i in 151:
		var cards:=_capture(DT,[],[],[],field,true)
		if i in [0,5,11,23,47,89,149]:
			samples.append(_alpha(cards,Vector3(0.,2.,-167.)))
	print("OPTIC 8.1 deg muzzle smoke alpha at ticks 1/6/12/24/48/90/150 ",samples)
	check(samples[0]>.05 and samples[4]<.85 and samples[5]<.25 and samples[6]==0.,"own muzzle clears in sight")

# Optional visual fixture for the partial archive. The two untextured planes
# replace missing landscape art. The chassis, camera fields, shots, trajectory
# and smoke lifecycle come from the project. No audio or player profile.
class Crossing extends Flat:
	func wet(p:Vector2)->bool:return absf(p.y-253.)<12.
	func height(p:Vector2)->float:return -.36*(1.-smoothstep(9.,12.,absf(p.y-253.)))

func _plane(parent:Node3D,pos:Vector3,size:Vector2,tint:Color)->void:
	var ground:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	var mat:=StandardMaterial3D.new()
	plane.size=size
	mat.albedo_color=tint
	plane.material=mat
	ground.mesh=plane
	ground.position=pos
	parent.add_child(ground)

func _playback()->void:
	var headless:=DisplayServer.get_name()=="headless"
	if not headless:Engine.max_fps=60
	var scene:=Node3D.new()
	root.add_child(scene)
	var world:=WorldEnvironment.new()
	world.environment=Environment.new()
	world.environment.background_mode=Environment.BG_COLOR
	world.environment.background_color=Color("adb8bf")
	world.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color=Color("a9b0bb")
	world.environment.ambient_light_energy=.66
	scene.add_child(world)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-43.,-32.,0.)
	sun.light_color=Color("ffedcf")
	sun.shadow_enabled=true
	scene.add_child(sun)
	_plane(scene,Vector3(350.,-.003,220.),Vector2(580,590),Color("827254"))
	_plane(scene,Vector3(350.,0.,253.),Vector2(580,24),Color("587e89"))
	var ground:=Crossing.new()
	var sim:=Battle.new(ground,3,0,1,172)
	var cars:=[]
	var chassis:Script=load("res://garage/armour.gd")
	for j in 2:
		var car=chassis.new()
		scene.add_child(car)
		car.setup(0,j,170+j,1)
		cars.append(car)
	var legend:=Label.new()
	legend.position=Vector2(24,20)
	legend.add_theme_font_size_override("font_size",20)
	legend.add_theme_color_override("font_outline_color",Color("202321"))
	legend.add_theme_constant_override("outline_size",6)
	scene.add_child(legend)
	var hits:=0
	var smoke:=0
	var fires:=0
	var stable:=true
	var wrecked:=false
	for frame in 2160:
		var t:=frame*DT
		var aim:=sim.solution(sim.vehicles[1].turret.origin+Vector3.UP*.22)
		sim.step(DT,{"throttle":1. if t<7. else 0.,"brake":t>=7.,"yaw":aim.yaw,"pitch":aim.pitch,
			"trigger":frame==540 or frame==765,"smoke":frame==1080})
		var state:=sim.sample()
		var pair:=[state[0].duplicate(),state[1].duplicate()]
		var p:Vector3=pair[0].pose.origin
		var target:Vector3=pair[1].pose.origin
		var scope:=0
		var title:="Гусеницы и выхлоп"
		if t<8.5:
			if ground.wet(pair[0].p):title="Брод"
			if t>7.:title="Торможение"
			cam.position=p+Vector3(7.+2.*sin(t*.66),3.1,7.7)
			cam.look_at(p+Vector3.UP*1.24)
		elif t<10.8:
			title="Выстрел"
			cam.position=p+Vector3(9.,3.55,5.)
			cam.look_at(p+Vector3(0.,1.74,-2.8))
		elif t<14.1 or (t>=21. and t<26.):
			scope=2 if t<14.1 else 1
			title="Оптика"
			cam.position=pair[0].pose*Vector3(-.16,2.46,-.32)
			cam.look_at(target+Vector3.UP*1.75)
		elif t<18.:
			title="Пожар"
			cam.position=target+Vector3(8.,3.75,-8.)
			cam.look_at(target+Vector3.UP*2.2)
		else:
			title="Дымовая завеса"
			cam.position=p+Vector3(8.,5.,10.)
			cam.look_at(p+Vector3(0.,2.,-8.))
		cam.fov=Sight.FIELDS[scope]
		fx.quality=clampi(int((t-18.)/5.),0,2) if t>=18. else 1
		for e in sim.events:
			fx.on_event(e)
			if e.kind=="hit":hits+=1
			if e.kind=="wreck" and e.id==1:wrecked=true
		# Guarantee a visible wreck interval even if both shots ricochet.
		# Only the local display copy changes. Do not affect the simulation.
		if frame==873 and not wrecked:
			fx.on_event({"kind":"wreck","id":1,"p":target})
			wrecked=true
		if wrecked and t<18.:pair[1].live=false
		for j in 2:
			cars[j].visible=j==1 or scope==0
			pair[j].wet=ground.wet(pair[j].p)
			cars[j].sync(pair[j],DT,cam.position.distance_to(pair[j].pose.origin))
		fx.tick(DT,cam,pair,sim.clouds,sim.shells,ground,scope!=0)
		if fx.screen_count>0:smoke+=1
		if fx.burning.has(1):fires+=1
		stable=stable and _caps()
		if not headless:
			legend.text="%s   /   %.1f°   /   Q%d   /   %.1f с"%[title,cam.fov,fx.quality,t]
			await process_frame
	print("VIEW 2160 ticks, shots=",sim.shots," impacts=",hits," smoke=",smoke," wreck=",fires," emissions=",fx.emitted)
	check(stable and sim.shots==2 and hits>=2 and smoke>900 and fires>100,"playback events")
	check(fx.emitted[fx.Source.WAKE]>20 and fx.emitted[fx.Source.DUST]>20 and fx.emitted[fx.Source.PLUME]>10,"playback movement and fire")
	fx.reset()
	scene.free()
