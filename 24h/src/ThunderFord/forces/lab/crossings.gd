extends "res://forces/lab/exercise.gd"
## Reuse the game's existing ordinary-input drivers, including their sight and
## order checks. Record on one build, then replay those exact inputs on another.
const Escort = preload("res://forces/lab/escort.gd")
const Flat = preload("res://forces/lab/flat.gd")
const Vehicle = preload("res://forces/vehicle.gd")
const Observer = preload("res://director/observer.gd")
const Flight = preload("res://forces/trajectory.gd")
const DT := 1.0 / 60.0
const DRIVERS := ["field", "basic", "casual", "tactical", "hull"]

# x = distinct obstructions, y = entries with a moving wing, z = exposed
# physics ticks, w = actual friendly hits. Consecutive ticks count only once.
class Exposure:
	var counts := Vector4i.ZERO
	var blocked := false
	# All same-team hit events as in exercise.gd, including wrecks.
	# Do not add an enemy ricochet or a self-hit to either ally direction.
	var hits := Vector4i.ZERO
	var streak := 0
	var longest := 0
	var prior_direction := Vector3.ZERO
	var brake_ticks := 0
	var stalled_ticks := 0
	var longest_stall := 0
	var pin := Vector2.INF
	var assigned := 0
	var entered := 0
	var parked := 0
	var given_at := 0.0
	var max_entry := 0.0
	var inside := false
	var stopped := false

	func input_state(game: Game, cmd: Dictionary) -> void:
		# Reissuing the same coordinates does not create a new journey.
		if pin != game.order_at:
			pin = game.order_at
			given_at = game.clock
			inside = false
			stopped = false
			if pin.is_finite():
				assigned += 1
		var v := game.vehicles[0]
		var stationary := absf(v.speed) < 0.4
		if stationary and game.contested and cmd.brake:
			brake_ticks += 1
		# A driver holding the brake in a contested objective isn't stuck.
		var trying: bool = not cmd.brake and absf(cmd.throttle) > 0.16 and not v.fixing and not v.immobilized() and v.crew[0] >= 0
		stalled_ticks = stalled_ticks + 1 if stationary and trying else 0
		longest_stall = maxi(longest_stall, stalled_ticks)

	func before(game: Game, verbose: bool = false) -> void:
		var player := game.vehicles[0]
		var wing := game.vehicles[1]
		var danger := false
		if player.can_fire() and wing.active and wing.live and wing.p.distance_to(player.p) < 54.0:
			# Includes hinge-to-muzzle overlap, the wing's barrel and the
			# first 40 m of flight. Does not assume a hull-centre crossing.
			var hit := game.trace(0, 40.0)
			danger = hit.victim == 1
			if danger:
				counts.z += 1
				if not blocked:
					counts.x += 1
					if absf(wing.speed) > 0.4:
						counts.y += 1
					if verbose:
						var motion := "moving" if absf(wing.speed) > 0.4 else ("pivot" if absf(wing.angular) > 0.06 else "still")
						var slewing := prior_direction != Vector3.ZERO and prior_direction.angle_to(player.direction) > 0.001
						print("CROSS t=%.3f d=%.2f speed=%.2f" % [game.clock, hit.distance, wing.speed],
							" wing=", motion, " state=", wing.drive_mode, " player_speed=", snappedf(player.speed,0.1),
							" slewing=", slewing, " order=", game.order_at)
		if verbose and blocked and not danger:
			print("CLEAR t=%.3f duration=%.3f" % [game.clock, streak / 60.0])
		streak = streak + 1 if danger else 0
		longest = maxi(longest, streak)
		prior_direction = player.direction
		blocked = danger

	func after(game: Game) -> void:
		var wing := game.vehicles[1]
		if pin.is_finite() and wing.live and wing.p.distance_to(pin) < 8.0:
			if not inside:
				entered += 1
				inside = true
				max_entry = maxf(max_entry, game.clock - given_at)
			if (not stopped and wing.drive_mode == "На позиции" and wing.decision.get("brake", false)
					and absf(wing.speed) < 0.40 and absf(wing.angular) < 0.06):
				stopped = true
				parked += 1
		for e in game.events:
			if e.kind != "hit" or e.id < 0 or e.victim < 0:
				continue
			if game.vehicles[e.id].team != game.vehicles[e.victim].team:
				continue
			if e.id == e.victim:
				hits.z += 1
				continue
			if e.id == 0 and e.victim == 1:
				hits.x += 1
			elif e.id == 1 and e.victim == 0:
				hits.y += 1
			else:
				hits.w += 1
				continue
			if not e.damage.frame.live:
				continue
			counts.w += 1
			print("ALLY_HIT t=%.3f %d→%d d=%.2f " % [game.clock, e.id, e.victim, e.distance], e.damage.result, " ", e.damage.parts)


# Observe the first pair at the exact point in the physics step at which
# the solver sees it. The inherited solver and tick run unmodified. The
# post-step gap alone cannot tell a near miss from a resolved contact.
class ReplayGame extends Game:
	var contact_ticks := 0
	var live_ticks := 0
	var disabled_ticks := 0
	var contact_run := 0
	var contact_peak := 0
	var contacts := 0
	var log_touches := false
	var first_touch := -1.0
	var min_distance_sq := INF

	func _contacts() -> void:
		var p := vehicles[0]
		var wing := vehicles[1]
		var touching := false
		if p.active and wing.active and (p.live or wing.live):
			var distance := p.p.distance_squared_to(wing.p)
			min_distance_sq = minf(min_distance_sq, distance)
			touching = distance <= 50.0 and Escort._gap(p, wing) < 0.0
		if touching:
			if contact_run == 0:
				contacts += 1
				if log_touches:
					print("TOUCH t=%.3f speeds=%.2f/%.2f " % [clock, p.speed, wing.speed],
						wing.drive_mode, " faults=", wing.faults, " fixing=", wing.fixing, " live=", wing.live)
			contact_run += 1
			contact_peak = maxi(contact_peak, contact_run)
			contact_ticks += 1
			if p.live and wing.live:
				live_ticks += 1
				if wing.immobilized() or wing.fixing or wing.crew[0] < 0:
					disabled_ticks += 1
			if first_touch < 0.0:
				first_touch = clock
		else:
			contact_run = 0
		super._contacts()


var exposure := Exposure.new()
var errors := 0
var outcome := 0
var recording := false
var tape := []
var total_before := Vector4i.ZERO
var total_after := Vector4i.ZERO
var paired_frames := 0
var shortened := 0
var tape_hits := Vector4i.ZERO
var replay_hits := Vector4i.ZERO
var runs := 0
var end_state := ""
var legacy_rows := false


func _check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		printerr("FAIL ", label)


func _controls(game: Game, cars: Array, status: Dictionary) -> Dictionary:
	exposure.before(game, journal)
	var previous := game.vehicles[1].mind_at
	var cmd := super._controls(game, cars, status)
	exposure.input_state(game, cmd)
	if recording:
		# Battle.order also resets the decision clock when a pin is reissued
		# at exactly the same coordinates. Reproduce that edge as well.
		var ordered: bool = status.order != game.order_at or (previous > 0.0 and game.vehicles[1].mind_at == 0.0)
		tape.append([cmd, game.order_at if ordered else null])
	return cmd


func _events(game: Game) -> void:
	super._events(game)
	outcome = game.result
	exposure.after(game)
	if recording:
		tape.back().append_array([exposure.counts, exposure.hits, _state_hash(game)])
	if outcome != 0 or game.clock >= int(args.get("seconds", "360")) - DT * 0.5:
		end_state = _finish(game, exposure)


func _state_hash(game: Game) -> int:
	# The driver is unchanged. Also check pose and outcome on self-replay.
	return hash([game.vehicles[0].p, game.vehicles[1].p, game.vehicles[1].live,
		game.stage, game.capture, game.shots, game.result, game.reason])


func _finish(game: Game, probe: Exposure) -> String:
	var p := game.vehicles[0]
	var wing := game.vehicles[1]
	var state := "FINAL p=%s wing=%s live=%s state=%s order=%s gap=%.2f goal=%.2f contested=%s capture=%.3f brake_s=%.3f drive_still_max_s=%.3f" % [
		p.p, wing.p, wing.live, wing.drive_mode, game.order_at,
		wing.p.distance_to(game.order_at) if game.order_at.is_finite() else -1.0,
		p.p.distance_to(game.objective), game.contested, game.capture, probe.brake_ticks * DT, probe.longest_stall * DT]
	return state + " orders=%d entered=%d parked=%d max_entry_s=%.3f" % [
		probe.assigned, probe.entered, probe.parked, probe.max_entry]


func _sortie(field: Valley, mode: int, model: int, level: int, seed_id: int) -> void:
	field.reset()
	exposure = Exposure.new()
	outcome = 0
	end_state = ""
	tape.clear()
	run(field, mode, model, level, seed_id)
	_check(not end_state.is_empty(), "missing final state")
	_check(friendly_hit == exposure.hits.x + exposure.hits.y + exposure.hits.z + exposure.hits.w, "same-team hit accounting")
	print("EXPOSURE ", exposure.counts, " timeout=", outcome == 0, " peak_s=", snappedf(exposure.longest * DT,0.001), " hits=", exposure.hits)
	print(end_state)


func _compare(field: Valley, model: int, level: int, seed_id: int, mode: int = 0) -> void:
	var scene := "test" if field is Escort.TestRiver else "valley"
	var key := "tf3b_%s_%s_%d_%d_%d_%d" % [scene, profile, mode, model, level, seed_id]
	var path := "user://" + key + ".bin"
	if recording:
		_sortie(field, mode, model, level, seed_id)
		var out := FileAccess.open(path, FileAccess.WRITE)
		if out == null:
			_check(false, "cannot write " + path)
			return
		out.store_var(tape)
		_check(out.get_error() == OK, "save " + path)
		out.close()
		print("RECORD ", key, " frames=", tape.size(), " hash=", hash(tape))
		return
	# Original Windows tapes were assault-only, with three columns. Keep
	# them read-only. New tapes have a mode in the key and two extra columns.
	var old := "tf3_%s_%s_%d_%d_%d" % [scene, profile, model, level, seed_id]
	var legacy := mode == 0 and not FileAccess.file_exists(path) and FileAccess.file_exists("user://" + old + ".bin")
	if legacy:
		key = old
		path = "user://" + old + ".bin"
		legacy_rows = true
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_check(false, "record baseline first: " + path)
		return
	var rows: Variant = file.get_var(false)
	file.close()
	if not rows is Array or rows.is_empty():
		_check(false, "empty tape " + path)
		return
	field.reset()
	var game := ReplayGame.new(field, mode, model, level, seed_id)
	game.log_touches = journal
	var probe := Exposure.new()
	var used := 0
	for row in rows:
		if not (row is Array and row.size() == (3 if legacy else 5) and row[0] is Dictionary
				and row[0].has_all(["brake", "throttle"])
				and (row[1] == null or row[1] is Vector2) and row[2] is Vector4i
				and (legacy or (row[3] is Vector4i and row[4] is int))):
			_check(false, "bad tape frame %d in %s" % [used, path])
			return
		probe.before(game, journal)
		if row[1] != null:
			game.order(row[1])
			if journal:
				print("ORDER t=%.3f p=%s wing=%s pin=%s" % [game.clock, game.vehicles[0].p, game.vehicles[1].p, game.order_at])
		probe.input_state(game, row[0])
		game.step(DT, row[0])
		probe.after(game)
		used += 1
		if args.has("verify") and (row[2] != probe.counts or (not legacy and (row[3] != probe.hits or row[4] != _state_hash(game)))):
			_check(false, "baseline differs on frame %d of %s" % [used, key])
			return
		if game.result != 0:
			break
	# Compare only the common prefix. Reaching the end of a recording
	# with result=0 is neither a mission result nor evidence of a deadlock.
	var before: Vector4i = rows[used - 1][2]
	paired_frames += used
	if used < rows.size():
		shortened += 1
		_check(not args.has("verify"), "baseline ended early " + key)
	if not legacy:
		tape_hits += rows[used - 1][3]
	replay_hits += probe.hits
	total_before += before
	total_after += probe.counts
	print("REPLAY ", key, " frames=", used, "/", rows.size(), " hash=", hash(rows),
		" before=", before, " after=", probe.counts, " result=", game.result, " ", game.reason)
	print("PAIR hits_before=", "n/a" if legacy else str(rows[used-1][3]), " hits_after=", probe.hits,
		" peak_s=", snappedf(probe.longest * DT,0.001), " contact_ticks=", game.contact_ticks,
		" live_ticks=", game.live_ticks, " first_touch=", snappedf(game.first_touch,0.001),
		" contacts=", game.contacts, " longest_contact_s=", snappedf(game.contact_peak * DT,0.001),
		" disabled_ticks=", game.disabled_ticks,
		" min_distance=", snappedf(sqrt(game.min_distance_sq),0.01), " tape_end_only=", game.result == 0)
	print(_finish(game, probe))
	if args.has("mobility"):
		_mobility(game, rows[used - 1][0], args.mobility)


# A separate continuation, after the last frame and after freezing every
# replay metric. It neither modifies the tape nor credits a replay win.
func _mobility(game: Game, last: Dictionary, choice: String) -> void:
	var v := game.vehicles[0]
	if game.result != 0 or not game.contested or not last.get("brake", false) or absf(v.speed) > 0.4:
		_check(false, "mobility needs an unfinished tape ending stopped on the brake in a contested circle")
		return
	var start := v.p
	var began := game.clock
	var inputs := {"straight":[120,0.0], "short":[120,0.70], "left":[180,0.85], "right":[150,-0.75]}
	var leg: Array = inputs[choice]
	for i in int(leg[0]):
		game.step(DT, {"throttle":0.75, "steer":leg[1]})
		if game.result != 0:
			break
	var distance := start.distance_to(v.p)
	# If requested, resume the stock controls after the manual turn.
	if choice != "straight":
		for i in 60 * 60:
			if game.result != 0:
				break
			var cmd := super._controls(game, game.sample(), game.status())
			game.step(DT, cmd)
	print("BRANCH separate=", choice, " initial_shift=", snappedf(distance,0.01),
		" elapsed=", snappedf(game.clock-began,0.01), " result=", game.result, " ", game.reason)


# Fixed inputs, independent of contacts, aim or damage. A short, repeatable
# stress case for the opening of the assault, separate from campaign wins.
func _assault(field: Valley) -> void:
	var total := Vector4i.ZERO
	var arrivals := 0
	var hits := Vector4i.ZERO
	for model in [0, 1]:
		for offset in [-22, -12, -8, 0, 8]:
			field.reset()
			var game := Game.new(field, 0, model, 1, 172)
			var probe := Exposure.new()
			var pin := game.vehicles[0].p + Vector2(offset, -32)
			game.order(pin)
			var gap := INF
			for frame in 33 * 60:
				if frame == 18 * 60:
					gap = game.vehicles[1].p.distance_to(pin)
					if gap < 8.0 and game.vehicles[1].live:
						arrivals += 1
					game.order(Vector2.INF)
				var cmd := {
					"yaw": 0.0, "pitch": 0.01, "throttle": 0.65, "brake": frame < 18 * 60,
					"trigger": frame == 209 or frame == 590 or frame == 975
				}
				probe.before(game, journal)
				game.step(DT, cmd)
				probe.after(game)
				if game.result != 0:
					break
			total += probe.counts
			hits += probe.hits
			print("ASSAULT model=", model, " offset=", offset, " t=", snappedf(game.clock,0.01),
				" shots=", game.shots, " gap=", gap, " exposure=", probe.counts, " ", game.reason)
	print("ASSAULT seed=172 arrivals=", arrivals, "/10 exposure=", total, " hits=", hits)
	_check(arrivals == 10 and total.x == 0 and total.w == 0, "assault opening")


# Isolated geometry tests only. Campaign and tape runs keep every original
# spawn, opponent, stock, random draw, damage rule and mission condition.
func _pair(offset: Vector2, model: int, facing: float = 0.0) -> Game:
	var b := Game.new(Flat.new(), 0, model)
	b.vehicles.clear()
	var start := Vector2(0, 180)
	b.vehicles.append(Vehicle.new(0, model, 0, start, 0.0, "player", 1))
	b.vehicles.append(Vehicle.new(1, 0, 0, start + offset, facing, "wing", 1))
	for v in b.vehicles:
		v.ground(b.land, true)
		v.articulate()
	return b


func _settled(v: Vehicle) -> bool:
	return absf(v.speed) < 0.40 and absf(v.angular) < 0.06 and v.decision.get("brake", false)


func _dispatch(offset: Vector2, pin: Vector2, model: int, turn: float = 0.0, wall: bool = false) -> void:
	var b := _pair(offset, model)
	var p := b.vehicles[0]
	var wing := b.vehicles[1]
	var target := p.p + pin
	if wall:
		b.land.wall = p.p.y - 9.0
	var label := "model=%d pin=%s turn=%.2f" % [model, pin, turn]
	p.aim(10.0, {"yaw": turn})
	b.order(target)
	var probe := Exposure.new()
	for recall in [false, true]:
		if recall:
			b.order(Vector2.INF)
		var stopped := 0
		var nearest := INF
		for i in 25 * 60:
			probe.before(b, journal)
			b.step(DT, {"brake": true})
			probe.after(b)
			var gap := wing.p - p.p
			nearest = minf(nearest, gap.length())
			var reached := gap.y > 0.0 and gap.length() < 23.0 if recall else wing.p.distance_to(target) < 8.0
			var state := "Прикрываю" if recall else "На позиции"
			if reached and _settled(wing) and wing.drive_mode == state:
				stopped += 1
			else:
				stopped = 0
			if stopped >= 90:
				break
		var action := "recall " if recall else "order "
		print("TEST ", action, label, " gap=", wing.p - p.p, " min=", snappedf(nearest, 0.1), " rest=", stopped, " exposure=", probe.counts)
		_check(stopped >= 90, action + "settle " + label)
		_check(nearest > 5.0, action + "clearance " + label)
		_check(b.order_at == (Vector2.INF if recall else target), action + "pin " + label)
		if wall and not recall:
			_check(wing.p.y > target.y + 4.0, "blocked shoulder")
	_check(probe.counts.x == 0, "avoidable crossing " + label)


func _stop(model: int) -> void:
	var b := _pair(Vector2(12,13), model)
	var player := b.vehicles[0]
	var wing := b.vehicles[1]
	var probe := Exposure.new()
	var closest := INF
	for frame in 18 * 60:
		probe.before(b)
		b.step(DT, {"throttle": 1.0, "brake": frame >= 7 * 60})
		closest = minf(closest, player.p.distance_to(wing.p))
	var gap := wing.p - player.p
	print("TEST brake model=", model, " gap=", gap, " min=", snappedf(closest, 0.1), " exposure=", probe.counts)
	_check(gap.y > 0.0 and gap.length() < 23.0 and closest > 6.0 and _settled(wing) and probe.counts.x == 0, "follow and stop")


func _redirect(model: int) -> void:
	var b := _pair(Vector2(12,13), model)
	var p := b.vehicles[0]
	var w := b.vehicles[1]
	var probe := Exposure.new()
	var pin := p.p + Vector2(-18,-95)
	b.order(p.p + Vector2(20,-78))
	var rest := 0
	var gap := INF
	for frame in 56 * 60:
		if frame == 5 * 60:
			_check(absf(w.speed) > 1.0, "new pin while moving")
			b.order(pin)
		if frame == 36 * 60:
			gap = w.p.distance_to(pin)
			_check(gap < 8.0 and b.order_at == pin and rest >= 90 and w.drive_mode == "На позиции", "redirect")
			b.order(Vector2.INF)
			rest = 0
		probe.before(b)
		b.step(DT, {"throttle": 0.7, "brake": frame >= 9 * 60})
		rest = rest + 1 if _settled(w) else 0
	var delta := w.p - p.p
	print("TEST redirect model=", model, " gap=", gap, " recall=", delta, " rest=", rest, " exposure=", probe.counts)
	_check(not b.order_at.is_finite() and rest >= 90 and w.drive_mode == "Прикрываю", "redirect recall")
	_check(delta.y > 0.0 and delta.length() < 23.0 and probe.counts.x == 0, "moving leader")


func _barrel() -> void:
	# An intentional, already overlapping shot must remain possible.
	var b := _pair(Vector2(3.8,-7.9), 0, PI * 0.5)
	var p := b.vehicles[0]
	var probe := Exposure.new()
	var tr := b.trace(0, 40.0)
	_check(tr.victim == 1 and absf(tr.distance - 3.0) < 0.25, "barrel trace")
	_check(b.inspect(p.gun.origin, p.muzzle + p.direction * 40.0).victim == 1, "ally on barrel axis")
	# Read the actual inputs to the sight. A camera miss in this close
	# setup is diagnostic only: the UI can evolve independently.
	var camera := Camera3D.new()
	root.add_child(camera)
	var rig := Observer.new(camera)
	var snapshot := p.snapshot()
	for scope in [0, 1, 2]:
		rig.reset(snapshot)
		rig.scope = scope
		rig.advance(DT, snapshot, b.land, b)
		print("SIGHT scope=", scope, " look=", rig.look_contact.victim, " impact=", rig.impact_pred.victim, " d=", snappedf(rig.impact_pred.distance,0.01))
		_check(rig.impact_pred.victim == 1, "ally prediction")
	camera.free()
	probe.before(b)
	b.step(DT, {"trigger": true})
	probe.after(b)
	_check(probe.hits == Vector4i(1,0,0,0), "player to wing")
	_check(b.shots == 1 and probe.counts == Vector4i(1,0,1,1) and b.vehicles[1].faults.has("gun"), "friendly damage preserved")


# Exercise the opposite direction independently of the crew's decision
# to fire. This isolated fixture launches a single round with the game's
# actual flight and damage code. No player commands or battle AI are changed.
func _reverse_hit() -> void:
	var game := _pair(Vector2(0,12), 0)
	var probe := Exposure.new()
	_check(game.trace(1,40.0).victim == 0, "wing to player trace")
	Flight.launch(game, game.vehicles[1])
	for i in 12:
		game.step(DT, {"brake": true})
		probe.after(game)
		if game.shells.is_empty():
			break
	_check(game.shots == 0 and probe.hits == Vector4i(0,1,0,0) and probe.counts.w == 1, "wing to player")


func _hidden() -> void:
	var field := Flat.new()
	field.wall = 100.0
	var b := Game.new(field, 0, 0)
	b.order(Vector2(-10, 210))
	b.step(10.0, {"throttle": 0.5})
	for enemy in b.vehicles:
		if enemy.team == 1:
			_check(enemy.contacts.is_empty() and enemy.target == -1 and enemy.memory_at < 0.0, "unseen allies have no target record")


func _checks() -> void:
	_dispatch(Vector2(12,13), Vector2(-12,-32), 0)
	_dispatch(Vector2(-12,13), Vector2(12,-32), 1)
	_dispatch(Vector2(12,13), Vector2(0,-32), 0)
	_dispatch(Vector2(13,-12), Vector2(-25,12), 1, PI * 0.5)
	_dispatch(Vector2(15,-2), Vector2(-32,0), 0, PI * 0.5, true)
	_dispatch(Vector2(9,-28), Vector2.ZERO, 0, PI * 0.5)
	_dispatch(Vector2(2,12), Vector2.ZERO, 1, PI)
	_dispatch(Vector2(-14,-14), Vector2(0,-18), 0)
	_dispatch(Vector2(12,13), Vector2(-4,-3), 0)
	_dispatch(Vector2(12,13), Vector2.ZERO, 1)
	for model in [0, 1]:
		_stop(model)
		_redirect(model)
	_barrel()
	_reverse_hit()
	_hidden()


func _initialize() -> void:
	call_deferred("_run_tests")


# A single integer, comma-separated IDs or a closed range such as 170..233.
func _seeds(spec: String) -> PackedInt64Array:
	var ids := PackedInt64Array()
	for token in spec.split(","):
		var bounds := token.split("..")
		if bounds.size() > 2 or not bounds[0].is_valid_int() or not bounds[-1].is_valid_int():
			return PackedInt64Array()
		if int(bounds[0]) > int(bounds[-1]):
			return PackedInt64Array()
		for id in range(int(bounds[0]), int(bounds[-1]) + 1):
			ids.append(id)
	return ids


func _run_tests() -> void:
	var options := OS.get_cmdline_user_args()
	var action := ""
	for arg in options:
		if arg in ["checks", "campaign", "assault", "record", "replay"]:
			if not action.is_empty():
				printerr("Select just one of checks, assault, campaign, record, replay")
				quit(2)
				return
			action = arg
		elif arg not in ["--qa", "synthetic", "valley", "journal", "detail", "all", "verify"] and arg.get_slice("=", 0) not in ["mode","model","seed","level","seconds","driver","mobility"]:
			printerr("Unknown option ", arg)
			quit(2)
			return
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	journal = args.has("journal")
	detail = args.has("detail")
	recording = action == "record"
	var replay := action == "replay"
	var compare := recording or replay
	var level := int(args.get("level", "1"))
	var seeds := _seeds(args.get("seed", "172"))
	var seconds := String(args.get("seconds", "360"))
	if seeds.is_empty() or args.get("level", "1") not in ["0","1","2"] or not seconds.is_valid_int() or int(seconds) < 1:
		printerr("Use integer seeds, level=0..2, seconds>=1")
		quit(2)
		return
	if args.has("verify") and not replay:
		printerr("Use verify only when replaying the original build.")
		quit(2)
		return
	if args.has("mobility"):
		if not replay or args.mobility not in ["straight","left","right","short"] or seeds.size() != 1 or "," in args.get("driver","") or "," in args.get("model","") or "," in args.get("mode",""):
			printerr("For a single replay only: mobility=straight, short, left or right")
			quit(2)
			return
	print("EXPOSURE = (episodes, moving entries, ticks, live ally hits), hits = (0→1, 1→0, self, other team)")
	if action.is_empty() or action == "checks":
		_checks()
		if action == "checks":
			print("CROSSINGS failures=", errors)
			quit(1 if errors else 0)
			return
	var field := Escort.test_field(options)
	if field == null:
		quit(2)
		return
	if action.is_empty() or action == "assault":
		_assault(field)
		if action == "assault":
			print("CROSSINGS failures=", errors)
			quit(1 if errors else 0)
			return
	var models := String(args.get("model", "0" if compare else "0,1")).split(",")
	var modes := String(args.get("mode", "0" if compare else "0,1,2"))
	for mode in modes.split(","):
		var defaults := "tactical" if compare else ("field,basic,tactical,hull,casual" if mode == "1" else "field,basic,tactical,casual")
		for model in models:
			var wins := 0
			var attempts := 0
			for driver in String(args.get("driver", defaults)).split(","):
				if driver not in DRIVERS or model not in ["0","1"] or mode not in ["0","1","2"]:
					printerr("Unknown driver, model or mode")
					quit(2)
					return
				profile = driver
				for id in seeds:
					runs += 1
					if compare:
						_compare(field, int(model), level, id, int(mode))
					else:
						_sortie(field, int(mode), int(model), level, id)
						attempts += 1
						if outcome == 1:
							wins += 1
			if not compare:
				print("CAMPAIGN mode=", mode, " model=", model, " wins=", wins, "/", attempts)
				_check(wins > 0, "no win for mode=" + mode + " model=" + model)
	_check(runs > 0, "no sorties")
	if replay:
		_check(paired_frames > 0, "no paired frames")
		print("COMMON before=", total_before, " after=", total_after, " frames=", paired_frames,
			" shortened=", shortened, " hits_before=", "n/a" if legacy_rows else str(tape_hits), " hits_after=", replay_hits)
	print("SORTIES runs=", runs)
	print("CROSSINGS failures=", errors)
	quit(1 if errors else 0)
