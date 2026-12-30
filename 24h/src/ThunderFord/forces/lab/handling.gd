extends SceneTree
const Vehicle = preload("res://forces/vehicle.gd")
const Valley = preload("res://valley/land.gd")

func _initialize() -> void:
	var field := Valley.new()
	var failures := 0
	for model in [0,1]:
		for x in [0.0,-345.0,350.0]:
			field.reset()
			var start := Vector2(x, 260.0 if x == 0.0 else 95.0)
			var v := Vehicle.new(0,model,0,start,0.0,"player",1)
			v.ground(field,true)
			v.articulate()
			var max_step := 0.0
			var max_clearance := 0.0
			var max_spring := 0.0
			var max_air := 0.0
			var max_sink := 0.0
			var max_speed := 0.0
			var wet_force := 0.0
			var wet_time := 0.0
			var elapsed := 0.0
			var command := {"throttle":1.0,"steer":0.0,"yaw":0.0,"pitch":0.012}
			for tick in 3600:
				var prior := v.pose.origin
				v.drive(field, 1.0/60.0, command)
				v.aim(1.0/60.0, command)
				elapsed += 1.0/60.0
				max_speed = maxf(max_speed,v.speed)
				max_step = maxf(max_step,prior.distance_to(v.pose.origin))
				max_clearance = maxf(max_clearance, absf(v.pose.origin.y - field.height(v.p)))
				if field.wet(v.p):
					wet_force += v.speed/60.0
					wet_time += 1.0/60.0
				for i in v.springs.size():
					max_spring = maxf(max_spring,absf(v.springs[i]))
					var n := v.springs.size()/2
					var contact := v.pose * Vector3(-1.265 if i<n else 1.265,v.springs[i],4.2*(i%n)/float(n-1)-2.1)
					var difference := contact.y - field.height(Vector2(contact.x,contact.z))
					max_air = maxf(max_air,difference)
					max_sink = minf(max_sink,difference)
				if v.p.y < -85.0:
					break
			var ok := v.p.y < -85.0 and max_step < 0.4 and max_spring < 0.221 and max_air < 0.16 and max_sink > -0.16
			if not ok:
				failures += 1
			print("GEAR ",model," x=", x, " ok=",ok," time=",snappedf(elapsed,0.1)," step=",snappedf(max_step,0.001)," speed=",snappedf(max_speed,0.1)," water=",snappedf(wet_force/maxf(wet_time,0.01),0.1)," max_spring=",snappedf(max_spring,0.001)," air=",snappedf(max_air,0.001)," sink=",snappedf(max_sink,0.001)," center=",snappedf(max_clearance,0.001))
	quit(failures)
