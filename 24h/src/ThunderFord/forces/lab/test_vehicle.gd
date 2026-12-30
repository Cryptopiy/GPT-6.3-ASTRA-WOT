extends SceneTree

const Vehicle = preload("res://forces/vehicle.gd")
const Flat = preload("res://forces/lab/flat.gd")

func _initialize() -> void:
	var terrain := Flat.new()
	terrain.rise = Vector2(0.09, -0.06)
	for model in [0, 1]:
		var v := Vehicle.new(0, model, 0, Vector2.ZERO, 0.0, "player", 1)
		v.ground(terrain, true)
		v.articulate()
		for i in 250:
			var cmd := {"throttle": 1.0, "steer": 0.25, "yaw": -0.25, "pitch": -0.035}
			v.drive(terrain, 1.0/60.0, cmd)
			v.aim(1.0/60.0, cmd)
		print("model ", model, ", position ", v.p, " velocity ", v.velocity, " lift ", v.lift, " direction ", v.direction, " belts ", v.belts)
		if v.springs.size() != 10 + 2 * model or v.direction.x < 0.2 or v.belts.y <= v.belts.x or v.p.y >= -10.0:
			quit(1)
			return
	quit()
