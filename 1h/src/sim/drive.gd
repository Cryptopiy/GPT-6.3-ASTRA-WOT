extends RefCounted
## One state per vehicle. Godot metres, radians, -Z forward and +Y up.
## Contact animation uses the actual distance travelled by each tread.
const Gun=preload("res://sim/gunnery.gd")
var speed := 0.0
var slip:=0.
var rounds:=[28,12]
var endless:=false
var ammo:=Gun.Round.AP
var changing:=false
var velocity:=Vector3.ZERO
var bank:=0.
var last_track_correction:=0.
var yaw := 0.0
var turn := 0.0
var turret := 0.0
var elevation := 0.0
var left_travel := 0.0
var right_travel := 0.0
var kick := 0.0
var bounce := 0.0
var throttle := 0.0
var accel := 0.0
var mass_factor := 1.
var max_forward := 14.8
var max_reverse := 6.8
var immobilized:=false
var jammed:=false
var traverse_locked:=false
var elevation_locked:=false
var loading_rate:=1.
var service_brake:=false
var driver_efficiency:=1.
var traverse_efficiency:=1.
var loading := 0.0
var reload_time := 3.9
var spin_speed := 0.83
var aim_speed := 0.47
var travelled := 0.0
var last_move := Vector3.ZERO

func reset(angle: float) -> void:
	yaw = angle
	turret = yaw
	elevation = 0.0
	speed = 0.0
	turn = 0.0
	left_travel = 0.0
	right_travel = 0.0
	kick = 0.0
	bounce = 0.0
	throttle = 0.0
	accel = 0.0
	immobilized=false
	jammed=false
	traverse_locked=false
	elevation_locked=false
	loading_rate=1.
	service_brake=false
	driver_efficiency=1.
	traverse_efficiency=1.
	loading = 0.0
	travelled = 0.0
	last_move = Vector3.ZERO

func update(dt:float,gas:float,steer:float,brake:bool,grip:float,slope:float,cross_grade:=0.) -> Vector3:
	loading=maxf(loading-dt*loading_rate,0.)
	if loading<=0:changing=false
	kick*=exp(-dt*8.5)
	var locked:=immobilized or service_brake
	brake=brake or locked
	var traction:=clampf(grip,.32,1.)
	gas=0. if brake else clampf(gas,-1.,1.)
	steer=0. if brake else clampf(steer,-1.,1.)
	throttle=move_toward(throttle,gas,dt*(3.65 if gas!=0. else 6.))
	var prev:=speed
	var prev_spin:=turn
	var prev_slide:=slip
	var top:float=max_forward if throttle>=0. else max_reverse
	var ratio:=minf(1.35,absf(speed)/top)
	var grade_force:float=-Gun.DROP*clampf(slope,-1.,1.)/sqrt(1.+slope*slope)
	var efficiency:=driver_efficiency/mass_factor
	var pull:=efficiency*4.92*throttle*(1.-.48*minf(1.,ratio))
	var friction:float=(.4+.83*(1.-traction)+.0048*speed*speed+absf(steer)*1.19)
	var braking:=minf(14.,Gun.DROP*1.33*traction/mass_factor)
	if brake:
		speed=move_toward(speed,0.,dt*braking)
	elif speed*gas<-.05:
		speed=move_toward(speed,0.,dt*(braking*.69))
	else:
		var rolling:=.0 if absf(gas)>.01 else 1.52*traction
		var force:=clampf(pull,-6.55*traction,6.55*traction)
		speed=move_toward(speed+(force+grade_force)*dt,0.,dt*(friction+rolling))
		var limit:=top*(.77+.23*traction)*driver_efficiency*(1.-.21*absf(steer))
		if absf(gas)>.01 and absf(speed)>limit:
			speed=move_toward(speed,signf(speed)*limit,dt*4.1)
		speed=clampf(speed,-max_reverse*1.12,max_forward*1.115)
	var spin_target:=steer*efficiency*(.98-.5*clampf(absf(speed)/max_forward,0.,1.))*sqrt(traction)
	turn=move_toward(turn,spin_target,dt*(3.18 if steer==0 else 2.28)*traction/mass_factor)
	var spin:=(turn+prev_spin)*.5
	var mid:=yaw+spin*dt*.5
	yaw=wrapf(yaw+spin*dt,-PI,PI)
	# Transverse velocity persists in the old direction as the chassis yaws.
	var sideways:=spin*speed-Gun.DROP*cross_grade
	slip=move_toward(slip+sideways*dt,0.,dt*6.5*traction*traction)
	slip=clampf(slip*exp(-dt*(7. if brake else 1.75)),-3.7,3.7)
	var ds:=(prev+speed)*dt*.5
	var lateral:=(prev_slide+slip)*dt*.5
	left_travel+=ds-spin*dt*1.306
	right_travel+=ds+spin*dt*1.306
	travelled+=absf(ds)
	var along:=Vector3(-sin(mid),0.,-cos(mid))/sqrt(1.+slope*slope)
	last_move=along*ds+Vector3(cos(mid),0.,-sin(mid))*lateral
	velocity=last_move/maxf(dt,.00001)
	velocity.y=slope*speed+slip*cross_grade
	accel=lerpf(accel,(speed-prev)/maxf(dt,.0001),1.-exp(-dt*7.9))
	bounce=lerpf(bounce,clampf(-accel*.0034,-.036,.036),1.-exp(-dt*8.))
	bank=lerpf(bank,clampf(-spin*speed*.006,-.052,.052),1.-exp(-dt*6.8))
	return last_move

func constrain(delta:Vector3,dt:float)->void:
	var want:=last_move.length_squared()
	if want<.0000001:return
	var k:=clampf(delta.dot(last_move)/want,0.,1.)
	if k<.995:
		var rejected:float=(1.-k)*last_move.dot(forward())
		left_travel-=rejected
		right_travel-=rejected
		travelled=maxf(0.,travelled-absf(rejected))
		speed*=k
		slip*=k
		velocity=delta/maxf(dt,.00001)
	last_move=delta

func switch_round(which:int)->bool:
	if which not in [0,1] or ammo==which or (not endless and rounds[which]<=0):return false
	ammo=which
	if loading<=0.:loading=reload_time*.71
	elif changing:loading=maxf(loading,reload_time*.71)
	changing=true
	return true

func reload_left()->float:
	return loading/maxf(.001,loading_rate)

func traverse(dt: float, to_yaw: float, to_pitch: float) -> void:
	var limit := 0. if traverse_locked else spin_speed * dt * traverse_efficiency
	turret = wrapf(turret + clampf(angle_difference(turret,to_yaw),-limit, limit), -PI, PI)
	if not elevation_locked:elevation = move_toward(elevation,clampf(to_pitch, -0.23, 0.45), dt*aim_speed*traverse_efficiency)

func forward() -> Vector3:
	return Vector3(-sin(yaw),0,-cos(yaw))

func barrel() -> Vector3:
	return Vector3(-sin(turret)*cos(elevation),sin(elevation),-cos(turret)*cos(elevation))

func ready() -> bool:
	return loading <= 0.0 and not jammed and (endless or rounds[ammo]>0)

func fire(modifier := 1.0) -> bool:
	if not ready():
		return false
	if not endless:rounds[ammo]-=1
	loading = reload_time * modifier
	changing=false
	kick = 1.0
	return true
