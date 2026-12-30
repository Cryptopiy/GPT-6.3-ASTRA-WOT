extends RefCounted
## Orbit, chase and commander optic share a world-space sight line.
## All camera movement is local to the game. No input device access here.
var lens:Camera3D
var pan:=0.0
var tilt:=-.037
var scope:=0
var range_auto:=true
var zero:=225.
var free:=false
var held_view:=Vector2.ZERO
var easing:=0.
var arm:=10.58
var extension:=10.58
var sensitiv:=1.
var shake_amount:=.65
var look_contact:Dictionary={}
var impact_pred:Dictionary={}
var target_angles:=Vector2.ZERO
var vehicle_aim:=Vector3.ZERO
var predicted:=Vector3.ZERO
var ray_origin:=Vector3.ZERO
var gaze:=Vector3.FORWARD
var distance:=0.
var flash_t:=0.
var pressure:=0.
var recoil:=0.
var roll:=0.
var sight_cooldown:=0.
var near_cover:=false
var has_solution:=false
var drift:=0.
var intro_timer:=0.
var phase:=.0
var reticle_position:=Vector3.ZERO
var director_view:=false
var _last_mount:=Vector3.INF
var _last_dir:=Vector3.ZERO
var _recovering:=false
var _inspected_gaze:=Vector3.ZERO
var _ride_y:=INF
var _ride_at:=Vector2.INF
var _ride_delta:=0.
var _ride_angle:=0.
const FIELDS:=[56.0,18.5,8.1]
const LENGTH:=1200.0
const CLEARANCE:=.53

func _init(node:Camera3D)->void:
	lens=node
	node.near=.095
	node.far=2900.
	node.keep_aspect=Camera3D.KEEP_HEIGHT
	lens.fov=FIELDS[0]
	lens.current=true

static func aim_dir(az:float,el:float)->Vector3:
	return Vector3(-sin(az)*cos(el),sin(el),-cos(az)*cos(el))

func reset(s:Dictionary)->void:
	pan=s.yaw+s.turn
	tilt=-.037
	target_angles=Vector2(pan,s.lift)
	scope=0
	free=false
	held_view=Vector2.ZERO
	easing=0.
	extension=arm
	_last_mount=Vector3.INF
	_last_dir=Vector3.ZERO
	_recovering=false
	_inspected_gaze=Vector3.ZERO
	_ride_y=INF
	_ride_at=Vector2.INF
	_ride_delta=0.
	_ride_angle=0.
	pressure=0.
	recoil=0.
	roll=0.
	flash_t=0.
	sight_cooldown=0.
	near_cover=false
	gaze=aim_dir(pan,tilt)
	look_contact.clear()
	impact_pred.clear()
	distance=0.
	has_solution=false
	drift=0.
	ray_origin=Vector3.ZERO
	vehicle_aim=Vector3.ZERO
	predicted=Vector3.ZERO
	reticle_position=Vector3.ZERO
	intro_timer=0.
	lens.fov=FIELDS[0]
	director_view=false

func reset_bearing(s:Dictionary)->void:
	stop_free()
	pan=s.yaw+s.turn
	tilt=s.lift-.086 if scope==0 else s.lift
	gaze=aim_dir(pan,tilt)
	sight_cooldown=0.

func look(relative:Vector2)->void:
	var gain:float=.00255*sensitiv*tan(deg_to_rad(FIELDS[scope]*.5))/tan(deg_to_rad(FIELDS[0]*.5))
	pan=wrapf(pan-relative.x*gain,-PI,PI)
	tilt=clampf(tilt-relative.y*gain,-.82,.54)
	easing=0.
	if free:return
	sight_cooldown=0.

func set_free(on:bool)->void:
	if on==free:return
	if on:
		held_view=Vector2(pan,tilt)
		free=true
		easing=0.
	else:
		free=false
		easing=.32

func stop_free()->void:
	if free or easing>0.:
		pan=held_view.x
		tilt=held_view.y
	gaze=aim_dir(pan,tilt)
	easing=0.
	free=false

func adjust_zoom(amount:int,s:Dictionary)->void:
	if free:return
	if scope==0 and (amount<0 or arm>7.65):
		arm=clampf(arm-amount*1.38,6.45,14.8)
	else:change_scope(clampi(scope+amount,0,2),s)

func _mount(base:Transform3D)->Vector3:
	return base*Vector3(0.,2.97,-.25)+Vector3.UP*1.07

func _level_mount(base:Transform3D)->Vector3:
	var mount:=_mount(base)
	var forward:=-base.basis.z
	forward.y=0.
	var level:=base.origin+forward.normalized()*.25
	mount.x=lerpf(level.x,mount.x,.12)
	mount.z=lerpf(level.z,mount.z,.12)
	return mount

func change_scope(tier:int,s:Dictionary)->void:
	if free or tier==scope:return
	stop_free()
	# A mouse event or Home can precede the next inspection in the same tick.
	# Only reproject an actual sample of this bearing, once at the transition.
	# Storing the held angles in Vector2 rounds them to single precision.
	if (scope==0)!=(tier==0) and gaze.distance_squared_to(_inspected_gaze)<1.e-12:
		var base:Transform3D=s.pose
		# The chase eye moves back along the NEW ray, through the mount.
		# The arm length (including any wall compression) cancels out.
		var spot:=_level_mount(base) if tier==0 else base*Vector3(-.16,2.46,-.32)
		var aim:=vehicle_aim-spot
		if aim.length_squared()>2.0 and aim.dot(gaze)>0. and not look_contact.is_empty() and look_contact.get("kind","")!="smoke" and (vehicle_aim-base.origin).dot(gaze)>3.:
			pan=atan2(-aim.x,-aim.z)
			tilt=clampf(asin(clampf(aim.normalized().y,-1.,1.)),-.82,.54)
	scope=clampi(tier,0,2)
	lens.fov=FIELDS[scope]
	sight_cooldown=0.

func trauma(intensity:float,firing:=false)->void:
	pressure=minf(1.15,pressure+intensity)
	if firing:
		recoil=1.
		flash_t=.145

# A single, damped pitch response to a broken obstacle. No repeated random
# shake while the tracks are still in contact with a wall.
func bump(strength:float)->void:
	_ride_delta=maxf(_ride_delta,clampf(strength,0.,1.)*.18)

func magnification()->float:
	return tan(deg_to_rad(FIELDS[0]*.5))/tan(deg_to_rad(FIELDS[scope]*.5))

func _approach_limit(origin:Vector3,dir:Vector3,land,dt:float)->float:
	# Start retracting before a moving boom sweeps across a hard edge. Never
	# extrapolate a teleport or a mouse snap. The current cast remains binding.
	if dt<=0. or not _last_mount.is_finite():return arm
	var move:=(origin-_last_mount)/dt
	var swing:=(dir-_last_dir)/dt
	if move.length_squared()>625. or swing.length_squared()>6.25:return arm
	if move.length_squared()<.01 and swing.length_squared()<.0001:return arm
	var limit:=arm
	for i in range(1,5):
		var t:=i*.055
		var start:=origin+move*t
		var end:=start-(dir+swing*t).normalized()*arm
		var hit:Dictionary=land.cast(start,end,2)
		if hit.get("id",-1)>=0:
			limit=minf(limit,maxf(0.,start.distance_to(hit.p)-CLEARANCE))
	return minf(arm,maxf(limit,extension-34.*dt))

func _chase(origin:Vector3,dir:Vector3,land,dt:float)->Vector3:
	var length:=arm
	var wanted:=origin-dir*length
	var hit:Dictionary=land.cast(origin,wanted,2)
	var goal:=_approach_limit(origin,dir,land,dt)
	_last_mount=origin
	_last_dir=dir
	if not hit.is_empty():
		goal=clampf(origin.distance_to(hit.p)-CLEARANCE,0.,goal)
	var floor_y:float=land.height(Vector2(wanted.x,wanted.z))+.56
	# Input dispatch calls advance(0) for each wheel event. It must not
	# instantly release a compressed arm, even if the wall just disappeared.
	if goal<extension or (dt<=0. and not _recovering):extension=goal
	else:extension=lerpf(extension,goal,1.-exp(-dt*9.3))
	_recovering=extension<length-.01
	var pos:=origin-dir*extension
	if _recovering:floor_y=land.height(Vector2(pos.x,pos.z))+.41
	pos.y=maxf(pos.y,floor_y)
	near_cover=extension<2.77
	return pos

func _camera_pose(dt:float,s:Dictionary,land)->void:
	phase+=dt
	if easing>0.:
		easing=maxf(0.,easing-dt)
		pan=lerp_angle(pan,held_view.x,1.-exp(-dt*18.))
		tilt=lerpf(tilt,held_view.y,1.-exp(-dt*18.))
		if easing==0.:
			pan=held_view.x
			tilt=held_view.y
			sight_cooldown=0.
	gaze=aim_dir(pan,tilt)
	var base:Transform3D=s.pose
	var optic:=scope>0
	var speed:float=absf(s.speed)
	var origin:Vector3
	var mount:Vector3
	var desired_roll:=0.
	if optic:
		origin=base*Vector3(-.16,2.46,-.32)
		_last_mount=Vector3.INF
		_ride_y=INF
		near_cover=false
		desired_roll=clampf(-base.basis.x.y*.02,-.008,.008)
	else:
		mount=_level_mount(base)
		# Filter suspension travel, not steering. Re-anchor on a cut, so the
		# spring cannot drag the boom through a wall at the start of a sortie.
		var at:=Vector2(base.origin.x,base.origin.z)
		if not is_finite(_ride_y) or _ride_at.distance_squared_to(at)>4. or absf(mount.y-_ride_y)>1.4:
			_ride_y=mount.y
		elif dt>0.:
			_ride_y=lerpf(_ride_y,mount.y,1.-exp(-dt*9.))
		_ride_at=at
		var raw_mount:=_mount(base)
		mount.y=clampf(_ride_y,mount.y-.26,mount.y+.26)
		origin=_chase(mount,gaze,land,dt)
		mount=raw_mount
		desired_roll=clampf(-base.basis.x.y*.06,-.022,.022)
	roll=lerpf(roll,desired_roll,1.-exp(-dt*4.8))
	var speed_blend:=smoothstep(.5,13.,speed)
	var ride:float=shake_amount*speed_blend*(.000024 if optic else .00015)
	var sway:float=shake_amount*pressure*pressure*(.0023 if optic else .008)
	var kick:=shake_amount*recoil
	# Closed form of a critically damped spring. One bump returns to zero
	# without ringing at any render rate.
	var damp:=exp(-13.*dt)
	var slope:=_ride_delta+13.*_ride_angle
	_ride_angle=(_ride_angle+slope*dt)*damp
	_ride_delta=(_ride_delta-13.*slope*dt)*damp
	var dx:=sway*(sin(39.*phase)+.28*sin(57.*phase))+ride*.36*sin(7.1*phase)
	var dy:=sway*(cos(47.*phase)+.27*cos(29.*phase))+ride*sin(9.3*phase)
	dy-=shake_amount*_ride_angle*(.16 if optic else 1.)
	origin-=gaze*kick*(.24 if not optic else .014)
	origin+=Vector3.UP*sway*1.30*sin(24.*phase)
	if not optic:
		# Floor correction, recoil and vertical sway can move the eye off the
		# original segment. Check the final pose before publishing either ray.
		var hit:Dictionary=land.cast(mount,origin,2)
		if not hit.is_empty():
			var safe:=maxf(0.,mount.distance_to(hit.p)-CLEARANCE)
			origin=mount.move_toward(hit.p,safe)
			extension=minf(extension,safe)
			_recovering=true
			near_cover=extension<2.77
	ray_origin=origin
	var eye:=aim_dir(pan+dx,tilt+dy+kick*(.016 if not optic else .003))
	lens.global_transform=Transform3D(Basis.looking_at(eye,Vector3.UP).rotated(eye,roll*shake_amount),origin)
	lens.fov=FIELDS[scope]
	pressure=maxf(0.,pressure-2.56*dt)
	recoil*=exp(-dt*9.3)
	flash_t=maxf(0.,flash_t-dt)

func advance(dt:float,s:Dictionary,land,battle)->void:
	_camera_pose(dt,s,land)
	sight_cooldown-=dt
	if free or easing>0.:return
	if sight_cooldown<=0.:
		sight_cooldown=1./36.
		look_contact=battle.inspect(ray_origin,ray_origin+gaze*LENGTH,0)
		_inspected_gaze=gaze
		distance=float(look_contact.get("distance",LENGTH))
		vehicle_aim=look_contact.get("p",ray_origin+gaze*LENGTH)
		var corrected:Vector3=vehicle_aim
		if not range_auto:corrected=ray_origin+gaze*zero
		elif distance>875.:corrected=ray_origin+gaze*875.
		# A chase camera can be up to 14.8 m behind the turret. Smoke is an
		# occluder, never a physical aim point. With a very near obstacle the
		# contact can even be behind the gun. Keep the commanded bearing in
		# both cases, but still display the honest obstruction and trace.
		var forward:=aim_dir(pan,0.)
		var pivot:Vector3=s.pose.origin
		var too_close:bool=(corrected-pivot).dot(forward)<4.7
		var opaque:bool=range_auto and look_contact.get("kind","")=="smoke"
		if too_close or opaque:
			target_angles=Vector2(pan,tilt)
			has_solution=false
		else:
			var sol:Dictionary=battle.solution(corrected)
			target_angles=Vector2(sol.get("yaw",pan),sol.get("pitch",tilt))
			has_solution=sol.get("in_range",true)
			if not target_angles.is_finite() or absf(angle_difference(pan,target_angles.x))>PI*.48:
				target_angles=Vector2(pan,tilt)
				has_solution=false
		impact_pred=battle.trace(0,930.)
		predicted=impact_pred.get("p",s.muzzle+s.direction*200.)
	reticle_position=s.muzzle+s.direction*clampf(distance,8.,650.)
	drift=float(s.get("drift",0.))

func showroom(s:Dictionary,land,orbit:float,angle:float,dist:float,bias:float,dt:float)->void:
	director_view=true
	phase+=dt
	var base:Transform3D=s.pose
	var at:=base*Vector3(0,1.39,-.39)
	var direction:Vector3=aim_dir(orbit,-angle)
	var pos:=at-direction*dist
	pos.y=maxf(pos.y,land.height(Vector2(pos.x,pos.z))+.44)
	var right:Vector3=direction.cross(Vector3.UP).normalized()
	var shifted:=at-right*bias
	var view:=(shifted-pos).normalized()
	lens.fov=37.5
	lens.global_transform=Transform3D(Basis.looking_at(view,Vector3.UP),pos)

func aftermath(s:Dictionary,land,dt:float)->void:
	intro_timer+=dt
	var orbit:float=s.yaw+.63+.16*sin(intro_timer*.32)
	var at:= (s.pose as Transform3D)*Vector3(0,1.42,0)
	var dir:=aim_dir(orbit,-.38)
	var wanted:=at-dir*(11.+2.*smoothstep(0.,7.,intro_timer))
	var hit:Dictionary=land.cast(at,wanted,2)
	if not hit.is_empty():wanted=at-dir*maxf(.001,at.distance_to(hit.p)-.72)
	wanted.y=maxf(wanted.y,land.height(Vector2(wanted.x,wanted.z))+1.)
	var next:=Transform3D(Basis.looking_at((at-wanted).normalized(),Vector3.UP),wanted)
	# A clear orbit endpoint need not be reachable from the previous eye.
	# Draw in along the clear side of the tank until the direct path opens.
	var eye:=lens.global_position
	if not land.cast(eye,wanted,2).is_empty():
		next.origin=at if land.cast(eye,at,2).is_empty() else _mount(s.pose)
	var ratio:=1.-exp(-dt*2.8)
	lens.global_transform=lens.global_transform.interpolate_with(next,ratio)
	lens.fov=lerpf(lens.fov,46.,ratio)
