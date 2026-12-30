extends SceneTree
const Land=preload("res://valley/land.gd")
const Fight=preload("res://forces/battle.gd")
const Sight=preload("res://director/observer.gd")
const Body=preload("res://forces/vehicle.gd")
const S=preload("res://valley/scenery.gd")
const DT=1.0/60.0
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var world=Land.new()
	var camera=Camera3D.new()
	root.add_child(camera)
	for model in 2:
		var b=Fight.new(world,3,model)
		var me=b.vehicles[0]
		var r=Sight.new(camera)
		r.shake_amount=0.
		r.reset(me.snapshot())
		var state=me.snapshot()
		var worst:=0.
		var lift:=0.
		var affected:=0
		var count:=0
		for arm in [6.45,10.58,14.8]:
			r.arm=arm;r.reset(state)
			for tilt in [-.54,-.16,-.037,.18]:
				r.tilt=tilt
				for j in 24:
					r.pan=-PI+TAU*j/24.
					r._camera_pose(DT,state,world)
					b.clouds=[{"p":r.ray_origin,"r":11.9,"id":0,"life":15.}]
					r.sight_cooldown=0
					r.advance(DT,state,world,b)
					var e=absf(angle_difference(r.pan,r.target_angles.x))
					if e>PI*.5:affected+=1
					worst=maxf(worst,e)
					lift=maxf(lift,r.target_angles.y)
					count+=1
		print("CLOUD model=",model," flipped=",affected,"/",count," maxYawDeg=",rad_to_deg(worst)," maxPitchDeg=",rad_to_deg(lift))
		b.clouds=[]
		r.reset(state)
		r.shake_amount=.65
		r.tilt=-.037
		r.pan=0.
		r.arm=10.58
		me.p=Vector2(-2.,344.)
		me.yaw=0.
		me.ground(world,true)
		me.articulate()
		var prev:=0.
		var prev_prev:=0.
		var z:=0.
		var last:=0.
		var max_jerk:=0.
		var max_step:=0.
		var pitch_rms:=0.
		var offset_rms:=0.
		for j in 510:
			var snap=me.snapshot()
			r._camera_pose(DT,snap,world)
			me.drive(world,DT,{"throttle":1.})
			var el:float=-camera.global_transform.basis.z.y
			var y:float=camera.global_position.y
			if j>=150:
				pitch_rms+=pow(el-sin(r.tilt),2.)
				max_step=maxf(max_step,absf(el-last))
				max_jerk=maxf(max_jerk,absf(y-2.*prev+prev_prev))
				offset_rms+=pow(y-2.*prev+prev_prev,2.)
			prev_prev=prev;prev=y;last=el
		print("CAM model=",model," drive=",me.p," pitch_rms_mrad=",1000.*sqrt(pitch_rms/360.)," max_step_mrad=",1000.*max_step," vertical_rms_mm=",1000.*sqrt(offset_rms/360.)," max_jump_mm=",1000.*max_jerk)
		for kind in [S.FENCE,S.WALL,S.LOGS]:
			for q in world.props:
				if q.kind!=kind:continue
				var origin:Vector2=q.p+q.v*(q.size.y+4.4)
				if not world.is_free(origin,3.24):continue
				var v=Body.new(0,model,0,origin,atan2(q.v.x,q.v.y),"range_player",0)
				v.speed=10.
				v.ground(world,true)
				var largest:=0.
				for i in 42:
					var before=v.speed
					v.drive(world,DT,{"throttle":1.})
					largest=maxf(largest,before-v.speed)
				print("CONTACT ",model," kind=",kind," id=",q.id," down=",q.down," loss=",largest," travel=",origin.distance_to(v.p))
				world.reset()
				break
		var v=Body.new(0,model,0,Vector2(40,38),0.,"range_player",0)
		v.ground(world,true)
		var deep:=0.
		for i in 480:
			v.drive(world,DT,{"throttle":1.})
			deep=maxf(deep,-world.height(v.p))
		print("RIVER ",model," depth=",deep," p=",v.p," speed=",v.speed)
		world.reset()
	camera.queue_free()
	quit()
