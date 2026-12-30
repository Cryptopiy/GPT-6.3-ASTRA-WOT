extends "res://lab/first_run.gd"
## Run from project.godot with Godot 4.7.2, --headless --audio-driver Dummy
## --script res://lab/observer_test.gd. Optional user flags: --samples, --survey.
## Reuse the game's input fixture without building meshes, sound banks or the stage.
const DirectorTest=preload("res://lab/director_test.gd")
const Sight=Command.Sight
const Fight=Command.Fight
const RATES:=[30,60,144]
const CENTER:=Vector2(720,405)
const TICK:=1./60.
var land:Command.Land
var emit_samples:=false

func _fresh(model:int,mission:=3)->void:
	app.cfg.model=model
	app.cfg.mission=mission
	var r:Sight=app.rig
	r.arm=10.58
	r.sensitiv=1.
	r.shake_amount=.65
	r.phase=0.
	r.zero=225.
	r.range_auto=true
	app.cfg.auto_zero=true
	app.start(false)

func _mount(s:Dictionary)->Vector3:
	return s.pose*Vector3(0.,2.97,-.25)+Vector3.UP*1.07

func _spawn(b:Fight,p:Vector2,yaw:=0.)->Dictionary:
	# Set just the starting pose of the range player. From here on use Battle.step.
	var v:=b.vehicles[0]
	v.p=p
	v.yaw=yaw
	v.ground(land,true)
	v.articulate()
	return v.snapshot()

func _aim(r:Sight)->Dictionary:
	return {"yaw":r.target_angles.x,"pitch":r.target_angles.y}

func _bearing_error(r:Sight,s:Dictionary)->float:
	var el:float=s.lift-(.086 if r.scope==0 else 0.)
	return maxf(absf(angle_difference(r.pan,s.yaw+s.turn)),absf(r.tilt-el))

func _home(model:int)->void:
	var worst_angle:=0.
	var cases:=0
	for tier in 3:
		for release in [false,true]:
			_fresh(model)
			var r:Sight=app.rig
			if tier:key(KEY_SHIFT)
			if tier==2:tap(CENTER,0,MOUSE_BUTTON_WHEEL_UP)
			move(CENTER,Vector2(-225.,-31.))
			_ticks(4)
			var before:=r.target_angles
			var start:float=app.units[0].turn
			key(KEY_C)
			move(CENTER,Vector2(680.,-32.))
			tap(CENTER)
			_ticks(9)
			var s:Dictionary=app.units[0]
			test(r.free and r.target_angles==before and app.stats.shots==0,"C freezes aim and blocks shot")
			test(absf(angle_difference(start,s.turn))>.001,"turret still moving under C")
			if release:
				key(KEY_C,false)
				_ticks(1)
				s=app.units[0]
			key(KEY_HOME)
			var err:=_bearing_error(r,s)
			worst_angle=maxf(worst_angle,err)
			test(err<.000002 and not r.free and r.easing==0. and r.scope==tier,"Home live tier=%d released=%s"%[tier,release])
			key(KEY_C,false)
			_ticks(1)
			test(_bearing_error(r,s)<.000002 and r.gaze.angle_to(Sight.aim_dir(r.pan,r.tilt))<.000002,"late release cannot undo Home")
			cases+=1
	for fps in RATES:
		for signum in [-1.,1.]:
			var b:=Fight.new(land,3,model)
			var s:=_spawn(b,Vector2(350,300),signum*(PI-.015))
			var r:=Sight.new(app.camera)
			r.reset(s)
			r.pan=signum*(PI-.19)
			r.set_free(true)
			r.look(Vector2(-signum*140.,40.))
			var delta:=absf(angle_difference(r.pan,r.held_view.x))
			r.set_free(false)
			var smooth:=true
			for j in ceili(.34*fps):
				r.advance(1./fps,s,land,b)
				var next:=absf(angle_difference(r.pan,r.held_view.x))
				smooth=smooth and next<=delta+.000001
				delta=next
			test(smooth and delta<.000002 and r.easing==0.,"short return across PI %d"%fps)
			for release in [false,true]:
				r.set_free(true)
				r.look(Vector2(150.,20.))
				b.step(.19,{"yaw":-signum*(PI-.16),"pitch":.12})
				s=b.sample()[0]
				if release:r.set_free(false)
				r.reset_bearing(s)
				var err:=_bearing_error(r,s)
				worst_angle=maxf(worst_angle,err)
				test(err<.000002 and not r.free and r.easing==0.,"Home at PI %d"%fps)
				cases+=1
	print("HOME model=",model," cases=",cases," max_rad=",worst_angle)

func _controls_test(model:int)->void:
	_fresh(model)
	var r:Sight=app.rig
	r.shake_amount=0.
	var target:Vector3=app.sim.vehicles[1].pose*Vector3(.04,1.17,0.)
	point(target)
	test(r.look_contact.victim==1,"visible range dummy")
	move(CENTER,Vector2(160.,8.))
	var input:=Vector2(r.pan,r.tilt)
	tap(CENTER,0,MOUSE_BUTTON_RIGHT)
	var undo:=absf(angle_difference(input.x,r.pan))
	test(r.scope==1 and undo<.000002 and absf(input.y-r.tilt)<.000002 and r.look_contact.victim!=1,"mouse and optic in same tick")
	key(KEY_PAGEUP)
	test(r.zero==250. and not r.range_auto,"manual range")
	key(KEY_C)
	var stored:=r.held_view
	var frozen:=r.target_angles
	move(CENTER,Vector2(-140.,15.))
	tap(CENTER,0,MOUSE_BUTTON_WHEEL_UP)
	key(KEY_SHIFT)
	_ticks(2)
	test(r.free and r.scope==1 and r.target_angles==frozen,"no zoom while free")
	key(KEY_ESCAPE)
	var now:float=app.sim.clock
	_ticks(5)
	test(app.screen==M.BREAK and app.sim.clock==now and not r.free and r.easing==0.,"pause cancels free")
	test(Vector2(r.pan,r.tilt)==stored and r.gaze.angle_to(Sight.aim_dir(stored.x,stored.y))<.000002,"pause bearing matches held view")
	key(KEY_ESCAPE)
	key(KEY_C,false)
	_ticks(1)
	test(r.scope==1 and r.zero==250. and not r.range_auto and r.target_angles.is_finite(),"resume in manual optic")
	move(CENTER,Vector2(184.,-20.))
	_ticks(1)
	key(KEY_HOME)
	var home:=Vector2(r.pan,r.tilt)
	key(KEY_SHIFT)
	test(r.scope==0 and home.distance_to(Vector2(r.pan,r.tilt))<.000002,"no stale aim on Home then Shift")
	for i in 5:tap(CENTER,0,MOUSE_BUTTON_WHEEL_UP)
	test(r.scope==2 and is_equal_approx(r.arm,6.45) and is_equal_approx(r.lens.fov,8.1),"rapid zoom to second optic")
	for i in 12:tap(CENTER,0,MOUSE_BUTTON_WHEEL_DOWN)
	test(r.scope==0 and is_equal_approx(r.arm,14.8) and is_equal_approx(r.lens.fov,56.) and r.zero==250.,"rapid zoom out")
	r.trauma(.64,true)
	r.set_free(true)
	r.reset(app.units[0])
	var clean:=r.look_contact.is_empty() and r.impact_pred.is_empty() and r.distance==0. and not r.has_solution
	clean=clean and r.ray_origin==Vector3.ZERO and r.vehicle_aim==Vector3.ZERO and r.predicted==Vector3.ZERO and r.reticle_position==Vector3.ZERO
	test(clean and r.drift==0. and not r.free and r.pressure==0. and r.recoil==0. and r.flash_t==0.,"no old coordinates after reset")
	test(r.arm==14.8 and r.zero==250. and not r.range_auto and r.shake_amount==0.,"reset preserves player settings")
	app.cfg.mission=0
	app.start(false)
	var s:Dictionary=app.units[0]
	test(r.vehicle_aim==r.look_contact.p and r.ray_origin==app.camera.global_position and r.ray_origin.distance_to(s.pose.origin)<17. and r.scope==0,"next sortie fresh ray")
	print("INPUT model=",model," same_tick_yaw_error_rad=",undo," reset_clean=",clean)

func _sight_changes(model:int)->void:
	var max_angle:=0.
	var misses:=0
	var count:=0
	var free_misses:=0
	var free_max:=0.
	var free_count:=0
	for fps in RATES:
		for z in [145,154,157,195,300]:
			var b:=Fight.new(land,3,model)
			_spawn(b,Vector2(350,z))
			b.step(1./fps)
			var s:Dictionary=b.sample()[0]
			var r:=Sight.new(app.camera)
			r.shake_amount=0.
			r.reset(s)
			var point_on_dummy:Vector3=b.vehicles[1].pose*Vector3(.04,1.17,0)
			r.advance(0.,s,land,b)
			var d:=_mount(s).direction_to(point_on_dummy)
			r.look(Vector2(angle_difference(atan2(-d.x,-d.z),r.pan),r.tilt-asin(d.y))/.00255)
			r.advance(1./fps,s,land,b)
			test(r.look_contact.victim==1,"initial range contact z="+str(z))
			for j in 10:
				for tier in [1,2,0]:
					var pin:=r.vehicle_aim
					r.change_scope(tier,s)
					r.advance(0.,s,land,b)
					var drift_angle:=r.gaze.angle_to(r.ray_origin.direction_to(pin))
					max_angle=maxf(max_angle,drift_angle)
					if r.look_contact.victim!=1:misses+=1
					count+=1
			# Release C and change optics during the return. Storing held_view
			# rounds the angles to float32, which must not invalidate the ray.
			for tier in [1,0,2,0]:
				r.reset(s)
				if tier==0:r.change_scope(1,s)
				r.advance(0.,s,land,b)
				var start:=_mount(s) if r.scope==0 else r.ray_origin
				d=start.direction_to(point_on_dummy)
				r.look(Vector2(angle_difference(atan2(-d.x,-d.z),r.pan),r.tilt-asin(d.y))*r.magnification()/.00255)
				r.advance(1./fps,s,land,b)
				test(r.look_contact.victim==1,"visible before free return")
				var pin:=r.vehicle_aim
				r.set_free(true)
				r.look(Vector2(931.,17.))
				for frame in 5:r.advance(1./fps,s,land,b)
				r.set_free(false)
				r.advance(1./fps,s,land,b)
				r.change_scope(tier,s)
				r.advance(0.,s,land,b)
				free_max=maxf(free_max,r.gaze.angle_to(r.ray_origin.direction_to(pin)))
				if r.look_contact.victim!=1:free_misses+=1
				free_count+=1
	test(misses==0 and max_angle<.00002,"switching preserves unoccluded world point")
	test(free_misses==0 and free_max<.00002,"switching during free return")
	print("OPTICS model=",model," switches=",count," lost=",misses," max_rad=",max_angle)
	print("RETURN model=",model," switches=",free_count," lost=",free_misses," max_rad=",free_max)

func _drive(model:int,fps:int,area:String,start:Vector2,travel:float,az:float,el:float)->void:
	land.reset()
	var b:=Fight.new(land,3,model)
	var s:=_spawn(b,start)
	var r:=Sight.new(app.camera)
	r.reset(s)
	r.pan=az
	r.tilt=el
	r.shake_amount=1.
	var dt:=1./fps
	var prior:=Vector3.INF
	var max_step:=0.
	var min_gap:=INF
	var min_arm:=INF
	var clipped:=0
	var history:=[]
	var peak_speed:=0.
	for i in 16*fps:
		if area=="open" and i==fps:r.trauma(.64,true)
		r.advance(dt,s,land,b)
		var eye:=r.ray_origin
		peak_speed=maxf(peak_speed,absf(s.speed))
		if prior.is_finite():max_step=maxf(max_step,eye.distance_to(prior))
		prior=eye
		min_arm=minf(min_arm,r.extension)
		min_gap=minf(min_gap,eye.y-land.height(Vector2(eye.x,eye.z)))
		if not land.cast(_mount(s),eye,2).is_empty() or not land.cast(eye,eye,2).is_empty():clipped+=1
		if area=="open":
			# Identical seeded inputs, including recoil. --samples exports all
			# camera, simulation and aiming values for direct byte comparison.
			var row:=[s.pose,s.turn,s.lift,r.lens.global_transform,r.lens.fov,r.gaze,r.target_angles,
				r.distance,r.vehicle_aim,r.reticle_position,r.predicted,r.has_solution,r.pressure,r.recoil,r.roll,r.flash_t]
			history.append(row)
			if emit_samples:print("SAMPLE ",model," ",fps," ",i," ",var_to_bytes(row).hex_encode())
		var cmd:=_aim(r)
		cmd.throttle=1.
		b.step(dt,cmd)
		s=b.sample()[0]
		if s.p.distance_to(start)>travel:break
	var label:="%s tank=%d fps=%d"%[area,model,fps]
	test(s.p.distance_to(start)>travel and peak_speed>5.,label+" drove full track")
	test(clipped==0 and min_gap>.30,label+" clear line and floor")
	test(max_step*fps<60.,label+" camera step below 1 m per 1/60 second")
	if area=="open":
		test(min_arm==r.arm and r.extension==r.arm,label+" unchanged chase arm")
		print("OPEN ",label," rows=",history.size()," hash=",hash(history))
	else:
		test(min_arm<r.arm-1.,label+" real obstruction reached")
		print("DRIVE ",label," max_step=%.5f m peak=%.3f m/s min_arm=%.3f floor=%.3f clips=%d"%[max_step,max_step*fps,min_arm,min_gap,clipped])

func _real_cover(model:int)->void:
	var b:=Fight.new(land,3,model)
	var s:=_spawn(b,Vector2(-7,-95),PI*.5)
	var r:=Sight.new(app.camera)
	r.shake_amount=0.
	r.reset(s)
	r.tilt=0.
	for tier in [0,1,2,0]:
		r.change_scope(tier,s)
		r.advance(0.,s,land,b)
		var wall:=land.cast(r.ray_origin,r.ray_origin+r.gaze*Sight.LENGTH,1)
		test(wall.get("id",-1)==0 and r.vehicle_aim.distance_to(wall.p)<.001 and r.look_contact.victim==-1,"house in front remains the first contact")
		var cmd:=_aim(r)
		for j in 12:b.step(TICK,cmd)
		s=b.sample()[0]
	s=_spawn(b,Vector2(-2.142341,-19.4639))
	r.arm=14.8
	r.reset(s)
	r.shake_amount=1.
	r.phase=1.08649051
	r.pan=-.43226504
	r.tilt=.20921060
	r.trauma(1.15,true)
	r.advance(0.,s,land,b)
	var stop:=land.cast(_mount(s),r.ray_origin,2)
	print("RAIL tank=",model," obstruction=",stop.get("id",-1)," eye=",r.ray_origin)
	test(stop.is_empty() and land.cast(r.ray_origin,r.ray_origin,2).is_empty(),"recoil stays in front of real bridge rail")

func _synthetic(fps:int)->void:
	# Test-only plane. These distances do not describe a wall on the real map.
	var plane:=Flat.new()
	var b:=Fight.new(plane,3,0)
	var s:Dictionary=b.sample()[0]
	var r:=Sight.new(app.camera)
	r.reset(s)
	r.tilt=0.
	var m:=_mount(s)
	plane.wall=m.z+.15
	r.trauma(1.,true)
	r.advance(1./fps,s,plane,b)
	var gap:float=plane.wall-r.ray_origin.z
	test(gap>0. and r.near_cover,"minimum boom and recoil cannot cross a plane")
	r.reset(s)
	plane.wall=m.z+1.8
	r.advance(1./fps,s,plane,b)
	var old:=r.extension
	plane.wall=-INF
	r.adjust_zoom(-1,s)
	r.advance(0.,s,plane,b)
	var jump:=r.extension-old
	test(absf(jump)<.0001,"zero-time wheel event must not bypass recovery")
	var ordered:=true
	for j in fps:
		r.advance(1./fps,s,plane,b)
		ordered=ordered and r.extension>=old and r.extension<=r.arm
		old=r.extension
	test(ordered and r.arm-r.extension<.002 and not r.near_cover,"unobstructed recovery within 1 s")
	print("PLANE fps=",fps," gap=%.4f zero_dt_jump=%.4f remaining=%.6f"%[gap,jump,r.arm-r.extension])

func _legacy_camera()->void:
	# Camera assertions from director_test, separated from its missing audio bank.
	var scene:=DirectorTest.Patch.new()
	var r:=Sight.new(app.camera)
	var s:={"pose":Transform3D.IDENTITY,"yaw":0.,"turn":.0,"lift":0.,"speed":0.,
		"direction":Vector3.FORWARD,"muzzle":Vector3(0.,2.29,-4.87),"drift":0.}
	r.reset(s)
	r.advance(TICK,s,scene,scene)
	test(app.camera.position.z>8. and not r.near_cover,"legacy chase")
	test(absf(r.distance-95.)<.03 and r.has_solution,"legacy contact")
	var center:=r.vehicle_aim
	r.change_scope(1,s)
	r.advance(TICK,s,scene,scene)
	test((center-r.ray_origin).normalized().dot(r.gaze)>.9999,"legacy preserved line")
	test(r.magnification()>3. and app.camera.fov<19.,"legacy optic")
	var before:=r.target_angles
	var angles:=Vector2(r.pan,r.tilt)
	r.set_free(true)
	r.look(Vector2(410,-80))
	r.advance(.1,s,scene,scene)
	test(before==r.target_angles and absf(r.pan)>.12,"legacy free look")
	r.set_free(false)
	for j in 26:r.advance(TICK,s,scene,scene)
	test(angles.distance_to(Vector2(r.pan,r.tilt))<.000001 and r.target_angles.distance_to(before)<.000001,"legacy return")
	r.change_scope(0,s)
	scene.barrier=true
	r.advance(.016,s,scene,scene)
	test(r.near_cover and app.camera.position.z<2.2,"legacy cover")
	scene.barrier=false
	for j in 48:r.advance(.016,s,scene,scene)
	test(app.camera.position.z>8. and not r.near_cover,"legacy recovery")

func _shots(model:int)->void:
	# Aim only via the existing mouse helper from lab/engage.gd. No direct
	# turret edits. Replay both ammunition choices at all three fields of view.
	var landed:=0
	var screened:=0
	var max_gap:=.0
	var max_error:=.0
	for ammo in 2:
		for setup in [[0,1],[1,1],[2,1],[1,2],[2,3]]:
			var tier:int=setup[0]
			var id:int=setup[1]
			_fresh(model)
			var r:Sight=app.rig
			if ammo:key(KEY_2)
			if tier:key(KEY_SHIFT)
			if tier==2:tap(CENTER,0,MOUSE_BUTTON_WHEEL_UP)
			var spot:Vector3=app.units[id].pose*Vector3(.04,1.17,0.)
			point(spot)
			_ticks(110)
			var limit:=550
			while not app.units[0].ready and limit>0:
				_ticks(1)
				limit-=1
			point(spot)
			_ticks(12)
			var pred:=r.impact_pred
			var contact:=r.look_contact
			var tag:="tank=%d ammo=%d tier=%d dummy=%d"%[model,ammo,tier,id]
			# With this seed and cadence three sight lines are crossed by
			# moving dummies. Preserve the original first contact AND shell result.
			var front:=id
			if id==3 and ammo==0:front=5
			if id==2 and ammo==1 and model==1:front=4
			test(app.units[0].ready and app.units[0].ammo==ammo and r.scope==tier,tag+" setup")
			test(r.has_solution and contact.victim==front and pred.victim==front,tag+" sight and prediction")
			var gap:float=contact.p.distance_to(pred.p)
			max_gap=maxf(max_gap,gap)
			tap(CENTER)
			var actual:Dictionary={}
			for j in ceili(60.*pred.flight)+32:
				_ticks(1)
				for e in app.sim.events:
					if e.kind=="hit" and e.id==0:actual=e
				if not actual.is_empty():break
			var err:float=actual.p.distance_to(pred.p) if not actual.is_empty() else INF
			if front!=id:
				screened+=1
				test(app.stats.shots==1 and app.stats.hits==0 and actual.get("mat")=="soil" and actual.victim==-1,tag+" moving obstruction")
			else:
				var hit:bool=actual.get("victim",-1)==id
				if hit:landed+=1
				max_error=maxf(max_error,err)
				test(hit and app.stats.shots==1 and app.stats.hits==1 and err<1.,tag+" clear shot hit within 1 m of prediction")
			test(gap<.50,tag+" aim and prediction gap")
			print("SHOT ",tag," sight=",contact.victim," actual=",actual.get("victim",-1)," gap=%.6f err=%.6f"%[gap,err])
			if emit_samples:print("SAMPLE SHOT ",tag," ",var_to_bytes([contact.p,pred.p,pred.flight,actual.get("p"),actual.get("victim")]).hex_encode())
	print("FIRE model=",model," hits=",landed,"/10 screened=",screened," max_aim_gap=",max_gap," clear_max_err=",max_error)

func _settings(model:int)->void:
	var b:=Fight.new(land,3,model)
	var s:Dictionary=b.sample()[0]
	for tier in 3:
		var r:=Sight.new(app.camera)
		r.reset(s)
		r.change_scope(tier,s)
		for gain in [.4,1.,1.7]:
			r.sensitiv=gain
			var pan:=r.pan
			var tilt:=r.tilt
			r.look(Vector2(16.,-8.))
			var unit:float=.00255*gain*tan(deg_to_rad([56.,18.5,8.1][tier]*.5))/tan(deg_to_rad(28.))
			test(absf(r.pan-pan+16.*unit)<.000001 and absf(r.tilt-tilt-8.*unit)<.000001,"mouse sensitivity")
		r.look(Vector2(0.,-50000.))
		test(r.tilt==.54,"upper look limit")
		r.look(Vector2(0.,50000.))
		test(r.tilt==-.82,"lower look limit")
		r.reset_bearing(s)
		for dist in [50.,225.,900.]:
			r.zero=dist
			r.range_auto=false
			r.sight_cooldown=0.
			r.advance(TICK,s,land,b)
			var sol:=b.solution(r.ray_origin+r.gaze*dist)
			test(r.distance>=4. and r.target_angles.distance_to(Vector2(sol.yaw,sol.pitch))<.000001 and r.has_solution==sol.in_range,"manual range "+str(dist))
		r.tilt=.35
		r.range_auto=true
		r.sight_cooldown=0.
		r.advance(TICK,s,land,b)
		var capped:=b.solution(r.ray_origin+r.gaze*875.)
		test(r.distance>875. and r.target_angles.distance_to(Vector2(capped.yaw,capped.pitch))<.000001,"auto range cap")

func _survey(model:int)->void:
	# Static geometry stress test, not a driven route. Use camera collision
	# rules, including destructible sheds that a moving tank might break.
	land.reset()
	var b:=Fight.new(land,3,model)
	var r:=Sight.new(app.camera)
	r.shake_amount=1.
	r.arm=14.8
	var total:=0
	var inside:=0
	var clipped:=0
	var rail:=0
	var sheds:=0
	var rng:=RandomNumberGenerator.new()
	rng.seed=4133
	for j in 2200:
		var p:=Vector2(rng.randf_range(-70.,70.),rng.randf_range(-290.,-57.))
		if j<250:p=Vector2(rng.randf_range(-6.5,6.5),rng.randf_range(-40.,40.))
		if not land.is_free(p,2.85):continue
		var s:=_spawn(b,p)
		var m:=_mount(s)
		if not land.cast(m,m,2).is_empty():continue
		for i in 6:
			r.reset(s)
			r.pan=rng.randf_range(-PI,PI)
			r.tilt=rng.randf_range(-.42,.54)
			r.phase=rng.randf()*2.
			r.trauma(1.15,true)
			r._camera_pose(0.,s,land)
			var eye:=r.lens.global_position
			var segment:=land.cast(m,eye,2)
			if not land.cast(eye,eye,2).is_empty():inside+=1
			if not segment.is_empty():
				clipped+=1
				if segment.id>=0:
					var kind:=land.props[segment.id].kind
					if kind==Command.Land.S.BEAM:rail+=1
					if kind==Command.Land.S.SHED:sheds+=1
			total+=1
	test(total>9000 and clipped==0 and inside==0,"survey of final eyes and boom segments")
	print("SURVEY model=",model," poses=",total," inside=",inside," clips=",clipped," beams=",rail," sheds=",sheds)

func _result_transition(model:int,fps:int)->void:
	# The endpoints can be clear even when the interpolated path cuts a roof.
	var b:=Fight.new(land,3,model)
	var r:=Sight.new(app.camera)
	var inside:=0
	var crossed:=0
	var peak:=0.
	for setup in [[Vector2(-7,-95),-PI*.5,10],[Vector2(5,-7),1.3,1],[Vector2(-5,-7),-1.8,9]]:
		var s:=_spawn(b,setup[0],setup[1])
		r.reset(s)
		r.pan=setup[2]*TAU/16.
		r.tilt=-.28
		r._camera_pose(0.,s,land)
		var last:=r.lens.global_position
		for frame in 3*fps:
			r.aftermath(s,land,1./fps)
			var eye:=r.lens.global_position
			if not land.cast(eye,eye,2).is_empty():inside+=1
			if not land.cast(last,eye,2).is_empty():crossed+=1
			peak=maxf(peak,last.distance_to(eye)*fps)
			last=eye
		test(last.distance_to(s.pose.origin)>3. and absf(r.lens.fov-46.)<.01,"result orbit reached")
	test(inside==0 and crossed==0 and peak<60.,"transition to result avoids roof and bridge beams")
	print("RESULT model=",model," fps=",fps," inside=",inside," crossed=",crossed," peak_m_s=",peak)

func _engagement(model:int)->void:
	# Repeat engage.gd's six-shot order, loads, wait limits and delays in one
	# continuous sortie. No renderer, model sockets or journal UI needed.
	_fresh(model)
	var r:Sight=app.rig
	var peak_aim:=0.
	var peak_impact:=0.
	var n:=0
	for id in [1,2,3,1,3,2]:
		var ammo:=0 if n<3 else 1
		var tier:=n%3
		n+=1
		if r.scope>0:key(KEY_SHIFT)
		if n==4:key(KEY_2)
		if tier>=1:tap(CENTER,0,MOUSE_BUTTON_RIGHT)
		if tier==2:tap(CENTER,0,MOUSE_BUTTON_WHEEL_UP)
		var wait:=1600
		while (not app.units[id].live or app.units[id].blaze>0.) and wait>0:
			_ticks(1)
			wait-=1
		test(app.units[id].live,"engagement live target")
		var spot:Vector3=app.units[id].pose*Vector3(.04,1.17,0.)
		point(spot)
		wait=550
		while (not app.units[0].ready or wait>452) and wait>0:
			_ticks(1)
			wait-=1
		test(wait>0 and app.units[0].ready and app.units[0].ammo==ammo,"engagement chamber ready")
		point(spot)
		step(12)
		var pred:=r.impact_pred
		var contact:=r.look_contact
		var gap:float=pred.p.distance_to(contact.p)
		peak_aim=maxf(peak_aim,gap)
		test(r.scope==tier and contact.victim==id and pred.victim==id and gap<.50,"engagement sight and prediction")
		tap(Vector2(110.,100.))
		step(1)
		test(app.stats.shots==n and app.units[0].live,"engagement round dispatched")
		var actual:Dictionary={}
		for j in ceili(60.*pred.flight)+32:
			_ticks(1)
			for ev in app.sim.events:
				if ev.kind=="hit" and ev.id==0:actual=ev
			if not actual.is_empty():break
		var err:float=actual.p.distance_to(pred.p) if not actual.is_empty() else INF
		peak_impact=maxf(peak_impact,err)
		test(actual.get("victim",-1)==id and app.stats.shots==n and err<1.,"engagement shell reached intended target")
		if emit_samples:print("SAMPLE SERIES ",model," ",n," ",var_to_bytes([contact.p,pred.p,pred.flight,actual.get("p"),actual.get("victim")]).hex_encode())
		if n==3:step(600)
	test(app.stats.hits==6,"engagement six hits")
	print("SERIES model=",model," shots=",app.stats.shots," hits=",app.stats.hits," gap=",peak_aim," err=",peak_impact)

func _fire_at_cover(model:int)->void:
	# The same real facade is both the visual obstruction and the shell stop.
	for tier in 3:
		land.reset()
		var b:=Fight.new(land,3,model)
		var s:=_spawn(b,Vector2(-7,-95),PI*.5)
		var r:=Sight.new(app.camera)
		r.shake_amount=0.
		r.reset(s)
		r.tilt=0.
		r.change_scope(tier,s)
		for j in 140:
			r.advance(TICK,s,land,b)
			b.step(TICK,_aim(r))
			s=b.sample()[0]
		r.advance(TICK,s,land,b)
		var cmd:=_aim(r)
		var contact:=r.look_contact
		var pred:=r.impact_pred
		var wall:=land.cast(r.ray_origin,r.ray_origin+r.gaze*Sight.LENGTH,1)
		test(s.ready and wall.get("id",-1)==0 and contact.victim==-1 and pred.victim==-1,"facade first on both rays")
		cmd.trigger=true
		b.step(TICK,cmd)
		var actual:Dictionary={}
		for e in b.events:
			if e.kind=="hit" and e.id==0:actual=e
		var err:float=actual.p.distance_to(pred.p) if not actual.is_empty() else INF
		test(actual.get("mat")=="stone" and actual.victim==-1 and err<.01 and contact.p.distance_to(pred.p)<.01,"shell hit facade, within 1 cm")
		print("COVER model=",model," tier=",tier," material=",actual.get("mat")," err=",err)
		if emit_samples:print("SAMPLE COVER ",model," ",tier," ",var_to_bytes([contact.p,pred.p,pred.flight,actual.get("p"),actual.get("victim")]).hex_encode())
	land.reset()

func run()->void:
	_set_up()
	land=Command.Land.new()
	app.land=land
	app.cfg.initialize(true)
	app.ready_for_input=true
	emit_samples="--samples" in OS.get_cmdline_user_args()
	_legacy_camera()
	for fps in RATES:_synthetic(fps)
	for model in 2:
		_settings(model)
		_shots(model)
		_engagement(model)
		_home(model)
		_controls_test(model)
		_sight_changes(model)
		_real_cover(model)
		_fire_at_cover(model)
		if "--survey" in OS.get_cmdline_user_args():_survey(model)
		for fps in RATES:
			_result_transition(model,fps)
			_drive(model,fps,"open",Vector2(350,300),68.,0.,-.05)
			_drive(model,fps,"house",Vector2(-7,-77),32.,-PI*.5,0.)
			_drive(model,fps,"bridge",Vector2(0,54),100.,0.,-.28)
			_drive(model,fps,"slope",Vector2(440,370),20.,0.,.22)
	ui.free()
	app.camera.free()
	app.free()
	print("OBSERVER ",checks-failures,"/",checks," failures=",failures)
	quit(1 if failures else 0)
