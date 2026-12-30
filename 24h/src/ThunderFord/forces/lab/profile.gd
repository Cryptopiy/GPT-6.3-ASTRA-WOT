extends SceneTree
const Battle = preload("res://forces/battle.gd")
const Valley = preload("res://valley/land.gd")
const Tactics = preload("res://forces/crew_ai.gd")
const Flight = preload("res://forces/trajectory.gd")

func measure(label: String, n: int, callback: Callable) -> void:
	var samples := PackedFloat32Array()
	for j in 9:
		var start := Time.get_ticks_usec()
		for i in n:
			callback.call()
		samples.append((Time.get_ticks_usec() - start) / float(n))
	samples.sort()
	print(label, " us p50=", roundi(samples[4]), " range ", roundi(samples[0]), " to ", roundi(samples[-1]))

func _initialize() -> void:
	var land := Valley.new()
	var b := Battle.new(land,2,0)
	var v := b.vehicles[0]
	var cmd := {"throttle":1.0,"steer":0.14, "yaw":0.3, "pitch":0.05}
	var fixed := v.muzzle
	var end := b.vehicles[2].turret.origin
	land.route(v.p,b.objective)
	measure("query height",400,func(): land.height(v.p))
	measure("whole route",20,func(): land.route(v.p,b.objective))
	measure("single cast",60,func(): land.cast(fixed,end,1))
	measure("player optics",40,func(): b.inspect(fixed,end))
	measure("player trace",40,func(): b.trace())
	measure("aim solution",100,func(): b.solution(end))
	measure("player scan",20,func():
		v.eye_at = 0.0
		Tactics.scan(b,v))
	measure("bot scan",15,func():
		for i in range(1,b.vehicles.size()):
			b.vehicles[i].eye_at = 0.0
			Tactics.scan(b,b.vehicles[i]))
	measure("all snapshots",100,func():
		b._samples_at = -1.0
		b.sample())
	measure("all mounts",80,func():
		for car in b.vehicles:
			car.aim(1.0/60.0,cmd))
	measure("all terrain fit",30,func():
		for car in b.vehicles:
			car.ground(land,true))
	measure("all drives",25,func():
		for car in b.vehicles:
			car.drive(land,1.0/60.0,cmd))
	b = Battle.new(land,2,0)
	measure("whole frame",90,func(): b.step(1.0/60.0,cmd))
	quit()
