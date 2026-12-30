extends SceneTree
## End-to-end mission runs using only the command dictionary consumed by advance().
## godot --headless --path . -s res://tests/driver.gd [-- --trace]
const Mission = preload("res://sim/mission.gd")
const Gun = preload("res://sim/gunnery.gd")
const Field = preload("res://sim/field.gd")
const HZ := 60
const DT := 1.0 / HZ
const LIMIT_SECONDS := 80
var verbose := "--trace" in OS.get_cmdline_user_args()

func _init() -> void:
	var success := 0
	var field := Field.new()
	for mode in [Mission.Mode.ADVANCE, Mission.Mode.GUARD, Mission.Mode.RANGE]:
		if run_mission(Mission.new(mode, field)):
			success += 1
	print("DRIVER %d/3" % success)
	quit(0 if success == 3 else 1)

func run_mission(game: Mission) -> bool:
	var player := game.player
	var cmd := {}
	var waves := 0
	var wins := 0
	for tick in LIMIT_SECONDS * HZ:
		# Sample steering and sight at 10 Hz, let the drivetrain and turret
		# move at the game's actual physics rate between samples.
		if tick % 6 == 0:
			cmd = drive(game)
			aim(game, cmd)
			cmd.extinguish = game.player.gear.fire_left > 0.
			cmd.service = not game.player.gear.service and (game.player.drive.jammed or game.player.drive.immobilized) and tick%60==0
		game.advance(DT, cmd)
		for event in game.events:
			if event.type == "wave":
				waves += 1
			if event.type == "end" and event.won:
				wins += 1
			if verbose and event.type == "impact" and (event.who == 0 or event.victim == 0):
				print("%5.1fs #%d -> #%d zone=%d parts=%s" % [
					game.clock, event.who, event.victim, event.zone, str(event.get("report",{}).get("affected",[]))])
		game.events.clear()
		if verbose and tick % (HZ * 10) == 0:
			print("  ", snappedf(game.clock, 0.1), "s ", player.position, " crew=", player.gear.count(),
				" remaining=", game.enemy_count(), " progress=", snappedf(game.progress, 0.01))
		if game.state != Mission.Result.PLAY:
			break
	var passed := game.state == Mission.Result.WON and wins == 1 and player.live() \
		and game.difficulty == 1 and game.kills > 0 and game.hits <= game.shots
	match game.mode:
		Mission.Mode.ADVANCE:
			passed = passed and waves == 1 and game.inside and not game.enemy_inside and game.progress == 1.0
		Mission.Mode.GUARD:
			passed = passed and waves == 1 and not game.enemy_inside
		Mission.Mode.RANGE:
			passed = passed and waves == 0 and game.kills == game.target_count() and game.progress == 1.0
	print("%s %s | %.2fs crew=%d hits=%d/%d kills=%d/%d breaches=%d | %s" % [
		"PASS" if passed else "FAIL", Mission.LABELS[game.mode], game.clock, player.gear.count(),
		game.hits, game.shots, game.kills, game.target_count(), game.breaches, game.reason])
	if not passed:
		for unit in game.units:
			if unit.live():
				print("  #%d crew=%d pos=%s" % [unit.id, unit.gear.count(), unit.position])
	return passed

func drive(game: Mission) -> Dictionary:
	if game.mode == Mission.Mode.GUARD:
		# Angle the hull west and screen the western approach during wave two.
		return {"steer": 1 if game.clock < 1.1 else 0, "smoke": game.stage == 1 and game.grenades == 3}
	var p := game.player
	var goal := Vector2(-5, 4)
	if game.mode == Mission.Mode.RANGE:
		# The last target is behind a farmhouse. Climb the western ridge.
		goal = Vector2(-5, 57) if game.kills < 4 else Vector2(-50, 65)
	var delta := goal - Field.flat(p.position)
	if delta.length() < 2.0 + p.drive.speed * p.drive.speed / 28.0:
		# Cover the second half of capture once the first flank is cleared.
		var screen := game.mode == Mission.Mode.ADVANCE and game.progress >= 0.5 and game.grenades == 3
		return {"brake": true, "smoke": screen}
	var turn := angle_difference(p.drive.yaw, atan2(-delta.x, -delta.y))
	# Release the key slightly before alignment to account for turning inertia.
	turn -= p.drive.turn * absf(p.drive.turn) / 6.4
	return {"gas": 1 if absf(turn) < 0.3 else 0, "steer": signf(turn) if absf(turn) > 0.018 else 0}

func aim(game: Mission, cmd: Dictionary) -> void:
	var p := game.player
	var eye := p.bore.origin
	var best := INF
	for enemy in game.units:
		if enemy.team == p.team or not enemy.live() or enemy.reveal <= 0:
			continue
		var center := enemy.position + Vector3.UP * 1.28
		var distance := eye.distance_to(center)
		var lead := enemy.drive.forward() * enemy.drive.speed * distance / Gun.SHELL_SPEED
		var offset := center + lead - eye
		var solution := Gun.solve(offset,p.drive.velocity,p.drive.ammo)
		var yaw:float = solution.yaw
		var pitch:float = solution.pitch
		var error := absf(angle_difference(p.drive.turret, yaw))
		var score := distance + error * 40.0
		if score >= best or game._sweep(eye, center, p.id).get("target", -1) != enemy.id:
			continue
		if not game.clouds.is_empty() and not game._visible(eye, center):
			continue
		best = score
		cmd.yaw = yaw
		cmd.pitch = pitch
		cmd.fire = error < 0.025 and absf(p.drive.elevation - pitch) < 0.01
