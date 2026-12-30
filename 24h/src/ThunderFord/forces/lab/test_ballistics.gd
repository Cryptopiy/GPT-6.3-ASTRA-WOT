extends SceneTree
const Vehicle = preload("res://forces/vehicle.gd")
const Flight = preload("res://forces/trajectory.gd")
const Flat = preload("res://forces/lab/flat.gd")

var vehicles := []
var land := Flat.new()
var rng := RandomNumberGenerator.new()
var clouds := []
var events := []
var shells := []
var shots := 0
var clock := 0.0
var hits := 0

func _initialize() -> void:
	rng.seed = 25
	var misses := 0
	for model in [0,1]:
		for shell in [0,1]:
			for d in [15.0, 125.0, 325.0, 540.0]:
				vehicles = [Vehicle.new(0, model, 0, Vector2.ZERO, -0.55, "player", 1), Vehicle.new(1, 0, 1, Vector2(3.0, -d), PI, "guard", 1)]
				for v in vehicles:
					v.seen = true
					v.ground(land, true)
					v.articulate()
				var shooter: Vehicle = vehicles[0]
				var victim: Vehicle = vehicles[1]
				shooter.ammo = shell
				var target := victim.pose * Vector3(0.4, 1.14, 0.35)
				var aim := Flight.solution(shooter, target, Vector3.ZERO)
				for i in 300:
					shooter.aim(1.0/60.0, aim)
				shooter.drift = 0.0
				var preview := Flight.trace(self, shooter, 900.0)
				events.clear()
				Flight.launch(self, shooter)
				for i in 800:
					Flight.advance(self, 1.0/60.0)
					if shells.is_empty():
						break
				var event: Dictionary = events.back()
				var delta: float = preview.p.distance_to(event.p)
				print("type ", model, " shell ", shell, " d=", d, " err=", snapped(delta, 0.001), " ", preview.victim, " ", event.damage.get("result", event.mat), " ", event.damage.get("parts", []))
				if event.victim != 1 or preview.victim != 1 or not aim.in_range or delta > 0.10:
					misses += 1
	print("errors ", misses)
	quit(misses)

func wreck(v: Vehicle, _shooter: int, reason: String) -> void:
	v.live = false
	v.reason = reason

func notice(_text: String) -> void:
	pass
