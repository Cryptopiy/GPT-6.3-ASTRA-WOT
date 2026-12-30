extends SceneTree
## Compare the lead solution to actual substepped shells on moving platforms,
## with dispersion disabled only in this geometry check.
const Vehicle = preload("res://forces/vehicle.gd")
const Flight = preload("res://forces/trajectory.gd")
const Flat = preload("res://forces/lab/flat.gd")
var vehicles := []
var land := Flat.new()
var rng := RandomNumberGenerator.new()
var events := []
var shells := []
var clouds := []
var clock := 0.0
var shots := 0
var hits := 0

func _initialize() -> void:
	var failures := 0
	var skipped := 0
	var error := 0.0
	var worst := ""
	for model: int in [0, 1]:
		for ammo: int in [0, 1]:
			for near: float in [16.0,58.0,173.0,335.0,505.0,721.0,930.0]:
				for slope in [Vector2(0.08,-0.07), Vector2(-0.13,0.09), Vector2.ZERO]:
					land.rise = slope
					for approach: float in [-1.0,0.0,1.0]:
						var v := Vehicle.new(0,model,0,Vector2.ZERO,0.3,"player",1)
						v.ground(land, true)
						v.aim(0.01, {})
						v.ammo = ammo
						var local := Vector2(9.0, -7.2) * approach
						v.velocity = Vector3(local.x, land.rise.dot(local), local.y)
						vehicles = [v]
						var moving := Vector2(-10.0, 6.0) * approach
						var velocity := Vector3(moving.x, land.rise.dot(moving), moving.y)
						var offset := Vector2(near*0.39, -near*0.92)
						var point := Vector3(offset.x, land.height(offset)+1.45, offset.y)
						var sol := Flight.solution(v,point,velocity)
						if not sol.in_range:
							skipped += 1
							continue
						v.aim(12.0, sol)
						v.drift = 0.0
						shells.clear()
						events.clear()
						Flight.launch(self,v)
						var remaining: float = sol.flight
						while remaining > 0.0000001 and not shells.is_empty():
							var dt := minf(remaining,1.0/60.0)
							Flight.advance(self,dt)
							remaining -= dt
						var actual: Vector3 = shells[0].p if not shells.is_empty() else events[-1].p
						var miss := actual.distance_to(point + velocity*sol.flight)
						if error < miss:
							error = miss
							worst = " model=%s ammo=%s range=%s slope=%s motion=%s" % [model,ammo,near,slope,approach]
						if miss > 0.08:
							failures += 1
	print("LEAD shots=", shots, " outside_arc=", skipped, " failures=", failures, " worst=", snappedf(error,0.0001), worst)
	quit(failures)

func notice(_message: String) -> void:
	pass
