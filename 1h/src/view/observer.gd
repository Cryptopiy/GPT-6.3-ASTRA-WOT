extends RefCounted
const Gun=preload("res://sim/gunnery.gd")
const Field=preload("res://sim/field.gd")
var yaw:=0.0
var pitch:=-.033
var zoom:=0
var distance:=10.85
var aim_point:=Vector3.ZERO
var true_point:=Vector3.ZERO
var aim_pitch:=0.0
var aim_yaw:=0.0
var target:=-1
var measured:=false
var metre:=0.
var impulse:=0.0
var movement:=0.
var clock:=0.
var sensitivity:=1.0
var actual_height:=0.
var last_pos:=Vector3.ZERO
var first:=true
var free_look:=false
var saved:=Vector2.ZERO
var steady_yaw:=0.0
var steady_pitch:=0.0
var elevation_change:=0.0
var hit_wall:=false
var menu_clock:=0.0
var menu_pos:=Vector3.ZERO
var menu_look:=Vector3.ZERO
var view:Camera3D
var drive_fov:=55.0

func _init(cam:Camera3D)->void:
	view=cam
	view.far=1450.
	view.near=.087

func reset(game)->void:
	var player=game.player
	zoom=0
	yaw=player.drive.yaw
	pitch=-.033
	free_look=false
	target=-1
	first=true
	movement=0
	clock=0
	impulse=0
	true_point=player.pivot
	aim_point=player.pivot+player.drive.forward()*110
	actual_height=player.position.y
	advance(0.0167,game)

func menu(dt:float,game)->void:
	menu_clock+=dt
	var p:Vector3=game.player.position
	var angle:=-.925+sin(menu_clock*.056)*.111
	var r:=13.29+sin(menu_clock*.073)*.45
	var v:=p+Vector3(sin(angle)*r,2.689+sin(menu_clock*.097)*.369,-cos(angle)*r)
	var axis:=(p-v).normalized().cross(Vector3.UP).normalized()
	view.position=v
	view.fov=31.5
	view.look_at(p+Vector3(0,1.68,-.48)-axis*1.998,Vector3.UP)

func look(delta:Vector2)->void:
	var speed:float=[.00216,.00071,.00029][zoom]
	yaw=wrapf(yaw-delta.x*speed*sensitivity,-PI,PI)
	pitch=clampf(pitch-delta.y*speed*sensitivity,-.60 if zoom==0 else -.295,.508)

func set_free(on:bool)->void:
	if on==free_look or zoom!=0:return
	free_look=on
	if on:
		saved=Vector2(yaw,pitch)
		steady_yaw=aim_yaw
		steady_pitch=aim_pitch
	else:
		yaw=saved.x
		pitch=saved.y

func scope(value:int,game)->void:
	value=clampi(value,0,2)
	if zoom==value:return
	set_free(false)
	var t=game.player
	if value>0 and zoom==0:
		var dir:Vector3=aim_point-t.bore.origin
		yaw=Gun.heading(dir)
		pitch=atan2(dir.y,Vector2(dir.x,dir.z).length())
	elif value==0:
		var dir:Vector3=aim_point-(t.position+Vector3.UP*5.02)
		pitch=atan2(dir.y,Vector2(dir.x,dir.z).length()+distance)
	zoom=value
	first=true

func wheel(inc:int,game)->void:
	if zoom>0:
		scope(zoom+inc,game)
	else:
		distance=clampf(distance-inc*.81,8.45,14.35)

func shake(v:float)->void:
	impulse=clampf(maxf(impulse,v),0,1)

func advance(dt:float,game)->void:
	var t=game.player
	clock+=dt
	impulse*=exp(-dt*6.7)
	movement=lerpf(movement,absf(t.drive.speed)*.065,1.-exp(-dt*3.6))
	var direction:=Vector3(-sin(yaw)*cos(pitch),sin(pitch),-cos(yaw)*cos(pitch))
	var eye:Vector3
	var vertical:=0.0
	if zoom==0:
		var anchor:Vector3=t.position+Vector3(0,2.36,0)
		var behind:=Vector3(sin(yaw),0,cos(yaw))
		actual_height=lerpf(actual_height,t.position.y,1.-exp(-dt*10.))
		if first:actual_height=t.position.y
		eye=t.position+behind*distance*cos(pitch)
		eye.y=actual_height+4.71-clampf(sin(pitch)*distance,-4.2,2.714)
		eye.y=maxf(eye.y,game.field.surface(eye.x,eye.z)+1.81)
		var hit:Dictionary=game.field.trace(anchor,eye)
		if not hit.is_empty():eye=anchor.lerp(hit.point,.89)
		eye.y+=.042*movement*sin(clock*11.4)
		view.fov=drive_fov+movement*1.9
		vertical=atan(tan(deg_to_rad(view.fov*.5))*.247)
	else:
		eye=t.bore.origin
		view.fov=16.4 if zoom==1 else 7.85
	var shake_amount:=.0115*impulse+(.00045 if zoom==2 else (.00086 if zoom else .00143))*movement
	var recoil:float=t.drive.kick*.021
	view.position=eye+Vector3.UP*(.091*impulse)
	view.rotation=Vector3(pitch-vertical+recoil+sin(clock*64.)*shake_amount,yaw+cos(clock*57.)*shake_amount,shake_amount*.32*sin(clock*36.))
	var far_point:=eye+direction*(764. if zoom>0 else 528.)
	var info:Dictionary=game._sweep(eye,far_point,0)
	measured=info.has("point")
	aim_point=info.get("point",far_point)
	target=info.get("target",-1)
	var origin:Vector3=t.bore.origin
	var aim_vec:=aim_point-origin
	if aim_vec.dot(direction)<1.65:
		measured=false
		aim_vec=direction*115
		aim_point=origin+aim_vec
		target=-1
	metre=aim_vec.length()
	var solved:=Gun.solve(aim_vec,t.drive.velocity,t.drive.ammo)
	aim_yaw=solved.yaw
	aim_pitch=solved.pitch
	if free_look:
		aim_yaw=steady_yaw
		aim_pitch=steady_pitch
	var flying:float=solved.time
	var ray:Vector3=t.drive.barrel()
	var forward:Vector3=ray*float(Gun.VELOCITIES[t.drive.ammo])+t.drive.velocity
	true_point=Gun.arc(origin,forward,flying,t.drive.ammo)
	hit_wall=false
	if zoom==0 and metre>6.:
		var n:Dictionary=game.field.trace(origin,origin+ray*minf(metre-.4,32.0),true)
		if not n.is_empty():
			hit_wall=true
			true_point=n.point
	first=false


func aftermath(dt:float,game)->void:
	menu_clock+=dt
	var t=game.player
	var angle:float=t.drive.yaw-.83+sin(menu_clock*.135)*.226
	if not t.live() and game.last_hurt.has("from"):
		var inbound:Vector3=game.last_hurt.from-t.position
		angle=atan2(inbound.x,inbound.z)+.38+sin(menu_clock*.142)*.17
	var pivot:Vector3=t.position+Vector3.UP*1.67
	var target:=pivot+Vector3(sin(angle)*12.4,2.18,cos(angle)*12.4)
	target.y=maxf(target.y,game.field.surface(target.x,target.z)+1.62)
	var trace:Dictionary=game.field.trace(pivot,target)
	if not trace.is_empty():target=pivot.lerp(trace.point,.85)
	var side:Vector3=(pivot-target).normalized().cross(Vector3.UP).normalized()
	view.position=target
	view.fov=37.5
	view.look_at(pivot-side*minf(2.16,target.distance_to(pivot)*.154),Vector3.UP)
