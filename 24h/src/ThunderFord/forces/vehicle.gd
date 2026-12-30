extends RefCounted
## Simulation-only running gear and crew. The same state drives the mesh and hit tests.

const PIVOT := Vector3(0.0, 1.72, -0.30)
const HINGE := Vector3(0.0, 0.57, -1.07)
const HALF_GAUGE := 1.265
const LOWER := -0.166
const UPPER := 0.425
const RECOIL := [0.31, 0.41]
const TUBES := [3.50, 4.07]

var id := 0
var type := 0
var team := 0
var active := true
var live := true
var seen := false
var wreck_known := false
var age := -1.0
var last_seen := Vector2.INF
var reason := ""
var spawn := Vector2.ZERO
var initial_yaw := 0.0
var role := ""
var wave := 1
var life_end := -1.0

var p := Vector2.ZERO
var pose := Transform3D.IDENTITY
var turret := Transform3D.IDENTITY
var gun := Transform3D.IDENTITY
var muzzle := Vector3.ZERO
var direction := Vector3.FORWARD
var yaw := 0.0
var turn := 0.0
var lift := 0.0
var kick := 0.0
var velocity := Vector3.ZERO
var speed := 0.0
var angular := 0.0
var drift := 0.0
var depth := 0.0
var flood := 0.0
var flooded := false
var contact_pulse := 0.0
var _wader := false
var _real_land := false
var _land_checked := false
const FLOOD_TIME := 10.0
var belts := Vector2.ZERO
var springs := PackedFloat32Array()
var parts := {}
var scars: Array = []
var crew := [0, 1, 2, 3]
var faults := {}
var blaze := 0.0
var arson := -1
var bottles := 2
var stun := 0.0
var seats_wait := 0.0
var fixing := false
var smoke := 3
var smoke_wait := 0.0
var ammo := 0
var stock := [26, 10]
var loading := 0.0
var cycle := 0.0
var last_shot := -60.0
var last_hit := -60.0
var shot_count := 0
var guard_until := 0.0
var panic_until := 0.0
var impact_yaw := 0.0
var stress := 0.0
var resupply_at := -1.0
var display := {}

# Navigation and short-lived knowledge. A forgotten target is never consulted by the driver.
var goal := Vector2.INF
var route := PackedVector2Array()
var route_idx := 0
var revision := -1
var plan_at := 0.0
var blocked := 0.0
var reverse_until := 0.0
var reverse_steer := 0.0
var blocked_by := -1
var drive_mode := ""
var lane := 1.0
var eye_at := 0.0
var mind_at := 0.0
var contacts := {}
var target := -1
var first_contact := -1.0
var memory_at := -60.0
var memory := Vector3.ZERO
var observation_post := Vector2.ZERO
var estimate := Vector3.ZERO
var bias := Vector3.ZERO
var adjusted := 0
var decision := {}
var fire_until := 0.0
var repair_after := 0.0
var halt_until := 0.0
var sidestep := Vector2.INF
var sidestep_until := 0.0
var last_move_check := -1
var patience := 0.0
var notified := false

# Local suspension state, updated only when the support footprint changes.
var _slopes := Vector2.ZERO
var _plane_y := 0.0
var _last_p := Vector2.INF
var _last_yaw := 0.0
var _heights := PackedFloat32Array()
var _heave := 0.0
var _sway := 0.0
var _surge := 0.0
var _side_speed := 0.0
var _yaw_setpoint := 0.0
var _pitch_setpoint := 0.0
var _motion := 0.0

func _init(index: int, model: int, faction: int, start: Vector2, facing: float, duty: String, group: int) -> void:
	id = index
	type = model
	team = faction
	spawn = start
	initial_yaw = facing
	p = start
	yaw = facing
	_yaw_setpoint = yaw
	role = duty
	wave = group
	seen = team == 0
	eye_at = fmod(0.046 * id, 0.14)
	mind_at = 0.013 * id
	lane = -1.0 if id % 2 == 0 else 1.0
	springs.resize(10 + 2 * type)
	_heights.resize(springs.size())
	parts = {
		"left": Vector3(-HALF_GAUGE, 0.65, 0.0),
		"right": Vector3(HALF_GAUGE, 0.65, 0.0),
		"gear": Vector3(0.0, 0.73, -2.28),
		"motor": Vector3(0.0, 1.02, 2.01),
		"fuel": Vector3(0.865, 1.05, 1.97),
		"rack": Vector3(0.61, 1.02, 0.03),
		"ring": Vector3(0.0, 1.64, -0.30),
		"crew0": Vector3(-0.43, 1.10, -1.86)
	}
	supply()


func supply() -> void:
	bottles = 2
	smoke = 3
	smoke_wait = 0.0
	stock = [26, 10] if type == 0 else [21, 9]
	cycle = reload_time()


func reload_time() -> float:
	var result := 4.75 if type == 0 else 6.25
	if role == "range_player":
		result *= 0.68
	if crew[2] < 0:
		result *= 1.58
	elif crew[2] != 2:
		result *= 1.13
	if faults.has("rack"):
		result *= 1.25
	return result


func gun_length() -> float:
	return TUBES[type] - RECOIL[type] * kick


func append_footprint(points: PackedVector2Array) -> void:
	# Three overlapping clearance circles follow the long axis of the hull.
	var end := Vector2(-sin(yaw), -cos(yaw)) * 1.72
	points.append(p)
	points.append(p + end)
	points.append(p - end)


func repair_left() -> float:
	if faults.is_empty():
		return 0.0
	var remaining := 0.0
	var prior := 0.0
	var work := faults.values()
	work.sort()
	for i in work.size():
		var cost := 1.0 + 0.15 * (work.size() - i - 1) + 0.23 * crew.count(-1)
		remaining += (float(work[i]) - prior) * cost
		prior = work[i]
	return remaining


func repair_speed() -> float:
	return 1.0 / (1.0 + 0.15 * maxi(0, faults.size() - 1) + 0.23 * crew.count(-1))


func immobilized() -> bool:
	return faults.has("motor") or faults.has("gear") or faults.has("left") or faults.has("right")


func can_fire() -> bool:
	return live and active and not (depth > 0.05 and muzzle.y < 0.0) and not fixing and stun <= 0.0 and crew[1] >= 0 and not faults.has("gun") and not faults.has("breech") and loading <= 0.0 and stock[ammo] > 0


func cooldown(dt: float) -> bool:
	# True reports an actual seat change, so the mission can announce it once.
	kick = move_toward(kick, 0.0, dt * (2.7 if type else 3.3))
	stress = move_toward(stress, 0.0, dt * 0.48)
	stun = maxf(0.0, stun - dt)
	smoke_wait = maxf(0.0, smoke_wait - dt)
	var expected := reload_time()
	if expected != cycle:
		loading = loading * expected / cycle
		cycle = expected
	if crew[2] != -1 or (crew[0] != -1 and crew[1] != -1):
		if not fixing and not faults.has("breech"):
			loading = maxf(0.0, loading - dt)
	if fixing and absf(speed) < 0.24 and blaze <= 0.0:
		var amount := dt * repair_speed()
		for part in faults.keys():
			faults[part] -= amount
			if faults[part] <= 0.0001:
				faults.erase(part)
		if faults.is_empty():
			fixing = false
	if seats_wait <= 0.0:
		return false
	seats_wait -= dt
	if seats_wait > 0.0:
		return false
	seats_wait = 0.0
	var changed := false
	for required in [0, 1, 2]:
		if crew[required] != -1:
			continue
		for substitute in range(3, required, -1):
			if crew[substitute] >= 0:
				crew[required] = crew[substitute]
				crew[substitute] = -1
				changed = true
				break
	expected = reload_time()
	loading = loading * expected / cycle
	cycle = expected
	return changed


func _support(land) -> void:
	var forward := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(-forward.y, forward.x)
	var count := springs.size() / 2
	var h_sum := 0.0
	var left_right := 0.0
	var fore_aft := 0.0
	var z_square := 0.0
	for i in springs.size():
		var wheel_x := -HALF_GAUGE if i < count else HALF_GAUGE
		var wheel_z := 4.2 * (i % count) / float(count - 1) - 2.1
		var h: float = land.height(p + right * wheel_x - forward * wheel_z)
		_heights[i] = h
		h_sum += h
		left_right += h if i >= count else -h
		fore_aft += h * wheel_z
		z_square += wheel_z * wheel_z
	_plane_y = h_sum / springs.size()
	_slopes = Vector2(left_right / (HALF_GAUGE * springs.size()), fore_aft / z_square).limit_length(0.65)
	_last_p = p
	_last_yaw = yaw


func ground(land, immediate: bool = false) -> void:
	if immediate or _last_p.distance_squared_to(p) > (0.0025 if not id else 0.16) or absf(yaw - _last_yaw) > 0.024:
		_support(land)
	var flat := Basis(Vector3.UP, yaw)
	var dx := _slopes.x + _sway
	var dz := _slopes.y - _surge
	var right := Vector3(1.0, dx, 0.0).normalized()
	var normal := Vector3(-dx, 1.0, -dz).normalized()
	var displacement := p - _last_p
	var off := flat.inverse() * Vector3(displacement.x, 0.0, displacement.y)
	var h := _plane_y + off.x * _slopes.x + off.z * _slopes.y + _heave
	pose = Transform3D(flat * Basis(right, normal, right.cross(normal)), Vector3(p.x, h, p.y))
	var count := springs.size() / 2
	for i in springs.size():
		var x := -HALF_GAUGE if i < count else HALF_GAUGE
		var z := 4.2 * (i % count) / float(count - 1) - 2.1
		springs[i] = clampf(_heights[i] - (_plane_y + x * dx + z * dz + _heave), -0.22, 0.22)


func _resolve_land(land, candidate: Vector2, forward: Vector2) -> Vector2:
	# Three support circles keep the ends of the hull out of walls even during a pivot.
	var end := forward * 1.62
	if _wader:
		var allowed: Vector2 = land.resolve_hull(candidate, 1.61)
		allowed = land.resolve_hull(allowed + end, 1.57) - end
		return land.resolve_hull(allowed - end, 1.57) + end
	var center: Vector2 = land.resolve(candidate, 1.61)
	center = land.resolve(center + end, 1.57) - end
	center = land.resolve(center - end, 1.57) + end
	return center


func water_step(land, dt:float) -> void:
	# Water accumulation continues at rest. Hysteresis stops the warning
	# flickering when a track rides over the edge of the gravel shelf.
	if not _wader:return
	depth = land.depth_at(p)
	var limit := 1.42 if type == 0 else 1.54
	if depth > limit:
		flooded = true
	elif depth < limit - .12:
		flooded = false
	if flooded:
		flood = minf(FLOOD_TIME, flood + dt)
	else:
		flood = maxf(0., flood - dt * (3. if depth < .55 else 1.6))
	if depth > 1.18 and blaze > 0.:
		blaze = 0.
		arson = -1


func drive(land, dt: float, cmd: Dictionary) -> void:
	if not _land_checked:
		_real_land = land.has_method("drive_surface") and land.drive_surface()
		_wader = id == 0 and _real_land
		_land_checked = true
	contact_pulse = 0.0
	if _wader:depth = land.depth_at(p)
	var gas := clampf(cmd.get("throttle", 0.0), -1.0, 1.0)
	var steer := clampf(cmd.get("steer", 0.0), -1.0, 1.0)
	var stop: bool = fixing or cmd.get("brake", false)
	var stalled: bool = crew[0] == -1 or immobilized()
	if stop or stalled:
		gas = 0.0
		steer = 0.0
	if not gas and not steer and absf(speed) < 0.001 and absf(angular) < 0.001 and absf(_side_speed) < 0.001:
		speed = 0.0
		angular = 0.0
		velocity = Vector3.ZERO
		if absf(_surge) + absf(_sway) + absf(_heave) > 0.0001:
			_surge *= exp(-6.5 * dt)
			_sway *= exp(-6.5 * dt)
			_heave *= exp(-8.0 * dt)
			ground(land)
		return
	var grip: float = clampf(land.traction(p), 0.36, 1.1)
	var immersion := smoothstep(.18,1.83,depth)
	if immersion > 0.:
		# Tracks still bite into the river bed. Preserve enough reverse
		# traction to climb back out while the warning is active.
		grip = maxf(grip,.56 if type == 0 else .60)
	var prior_speed := speed
	var top := 13.6 if type == 0 else 10.8
	if gas < 0.0:
		top = 5.5 if type == 0 else 4.6
	var uphill := -pose.basis.z.y * signf(gas)
	var reach := (0.55 + 0.45 * grip) * clampf(1.0 - uphill * 2.45, 0.35, 1.10)
	if faults.has("fuel"):
		reach *= 0.62
	if immersion > 0.:
		reach *= lerpf(1., .23 if gas >= 0. else .48, immersion)
		if absf(gas)>.01:reach = maxf(reach,.14 if gas > 0. else .26)
	var requested := gas * reach * top * (1.0 - 0.32 * absf(steer))
	var effort := 4.55 if type == 0 else 3.38
	if gas * speed < 0.0 or absf(requested) < absf(speed):
		effort = 6.0
	if absf(gas) < 0.01:
		effort = 1.50 + 0.13 * absf(speed)
	if stop or stalled:
		effort = 8.8
	elif crew[0] != 0:
		effort *= 0.86
	speed = move_toward(speed, requested, dt * effort * grip)
	if immersion > 0. and absf(speed)>absf(requested):
		speed = move_toward(speed, requested, dt * immersion * (.9 + .051 * speed * speed))
	var turn_rate := (0.91 if type == 0 else 0.71) / (1.0 + absf(speed) * 0.064)
	var desired_turn := steer * turn_rate * sqrt(grip)
	# A single bound track drags that side into the skid until the hull stops.
	var bound_left := faults.has("left")
	var bound_right := faults.has("right")
	if bound_left != bound_right:
		desired_turn = clampf(speed * (0.046 if bound_left else -0.046), -0.46, 0.46)
	angular = move_toward(angular, desired_turn, dt * (2.15 if steer else 3.05) * grip)
	yaw = wrapf(yaw + angular * dt, -PI, PI)
	_side_speed = move_toward(_side_speed + angular * speed * dt, 0.0, 5.1 * grip * dt)
	_side_speed = clampf(_side_speed, -1.9, 1.9)
	var forward := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(-forward.y, forward.x)
	var requested_position := p + (forward * speed + right * _side_speed) * dt
	if _real_land and (absf(speed) > .04 or absf(angular) > .06 or absf(gas) > .1):
		var motion := (forward * speed + right * _side_speed).normalized()
		if absf(speed) < .08 and absf(gas) > .1:motion = forward * signf(gas)
		var impact:Vector2 = land.hull_contact(requested_position, forward, motion, absf(speed), type==1, dt, gas*speed >= 0. and absf(gas)>.1)
		if impact.y > 0.:
			contact_pulse = impact.y
			speed *= 1. - impact.x
			_side_speed *= 1. - impact.x
			_surge = clampf(_surge - signf(speed) * impact.y * .031,-.05,.05)
			_heave -= impact.y * .046
			requested_position = p + (forward * speed + right * _side_speed) * dt
	var dest := _resolve_land(land, requested_position, forward)
	var actual := (dest - p) / dt
	var correction := dest - requested_position
	if correction.length_squared() > 0.0000002:
		var push := correction.normalized()
		speed *= clampf(1.0 - maxf(0.0, -push.dot(forward) * signf(speed)) * 0.58, 0.30, 1.0)
		_side_speed *= 0.6
		actual = actual.limit_length(maxf(0.75, absf(prior_speed)))
	belts += Vector2(0.0 if bound_left else speed - angular * HALF_GAUGE, 0.0 if bound_right else speed + angular * HALF_GAUGE) * dt
	var accel := clampf((speed - prior_speed) / dt, -9.0, 9.0)
	_surge = lerpf(_surge, accel * 0.0031 + kick * 0.022, 1.0 - exp(-7.5 * dt))
	_sway = lerpf(_sway, -speed * angular * 0.0048, 1.0 - exp(-7.5 * dt))
	_heave = lerpf(_heave, -kick * 0.027, 1.0 - exp(-10.0 * dt))
	var prior_y := pose.origin.y
	p = dest
	ground(land)
	velocity = Vector3(actual.x, clampf((pose.origin.y - prior_y) / dt, -1.7, 1.7), actual.y)
	if not _real_land and (absf(speed) > 0.18 or absf(angular) > 0.06):
		land.rush(p, forward * (-1.0 if speed < 0.0 else 1.0), absf(speed), type == 1)


func settle_after_contact(land, offset: Vector2) -> void:
	if offset.length_squared() < 0.00000001:
		return
	var f := Vector2(-sin(yaw), -cos(yaw))
	var projection := minf(0.0, f.dot(offset.normalized()) * signf(speed))
	speed *= 1.0 + projection * 0.54
	p = _resolve_land(land, p + offset, f)
	velocity *= 1.0 + projection * 0.54
	ground(land)


func aim(dt: float, cmd: Dictionary) -> void:
	_yaw_setpoint = cmd.get("yaw", _yaw_setpoint)
	_pitch_setpoint = cmd.get("pitch", _pitch_setpoint)
	var cp := cos(_pitch_setpoint)
	var intended := Vector3(-sin(_yaw_setpoint) * cp, sin(_pitch_setpoint), -cos(_yaw_setpoint) * cp)
	var local := pose.basis.transposed() * intended
	var yaw_error := wrapf(atan2(-local.x, -local.z) - turn, -PI, PI)
	var wanted_lift := clampf(asin(clampf(local.y, -1.0, 1.0)), LOWER, UPPER)
	var scale := 1.0 if crew[1] >= 0 and stun <= 0.0 else 0.0
	if crew[1] != 1:
		scale *= 0.84
	var traverse := (0.67 if type == 0 else 0.51) * scale
	if faults.has("ring"):
		traverse = 0.0
	var step := clampf(yaw_error, -traverse * dt, traverse * dt)
	turn = wrapf(turn + step, -PI, PI)
	lift = move_toward(lift, wanted_lift, dt * scale * (0.335 if not type else 0.266))
	_motion = move_toward(_motion, absf(step) / dt, dt * 1.80)
	drift = (0.00070 if type == 0 else 0.00060) + absf(speed) * 0.00022 + absf(angular) * 0.0025 + _motion * 0.0014 + stress * 0.0020
	if crew[1] != 1:
		drift *= 1.18
	articulate()


func articulate() -> void:
	var swivel := Transform3D(Basis(Vector3.UP, turn), PIVOT)
	var elevation := Transform3D(Basis(Vector3.RIGHT, lift), HINGE)
	turret = pose * swivel
	gun = turret * elevation
	direction = -gun.basis.z
	muzzle = gun.origin + direction * gun_length()
	parts["breech"] = swivel * (elevation * Vector3(0.0, 0.0, 0.61))
	parts["gun"] = swivel * (elevation * Vector3(0.0, 0.0, -1.16))
	parts["crew1"] = swivel * Vector3(-0.46, 0.27, -0.39)
	parts["crew2"] = swivel * Vector3(0.53, 0.13, 0.10)
	parts["crew3"] = swivel * Vector3(-0.37, 0.44, 0.65)


func recoil() -> void:
	kick = 1.0
	_surge = minf(0.036, _surge + (0.021 if type == 0 else 0.031))
	_heave -= 0.025
	muzzle = gun.origin + direction * gun_length()


func snapshot() -> Dictionary:
	display = {
		"id": id, "team": team, "type": type, "pose": pose, "yaw": yaw,
		"turn": turn, "lift": lift, "kick": kick, "velocity": velocity,
		"depth": depth, "flood": flood, "flooded": flooded, "contact_pulse": contact_pulse,
		"speed": speed, "belts": belts, "springs": springs, "live": live,
		"active": active, "seen": seen, "last_seen": last_seen, "age": age,
		"crew": crew, "faults": faults, "blaze": blaze, "scars": scars,
		"muzzle": muzzle, "direction": direction, "ammo": ammo, "stock": stock,
		"loading": loading, "cycle": cycle, "bottles": bottles, "smoke": smoke,
		"smoke_wait": smoke_wait, "fixing": fixing, "reason": reason,
		"repair_left": repair_left(), "stun": stun, "seats_wait": seats_wait,
		"drift": drift, "parts": parts, "ready": can_fire(), "role": role,
		"drive_mode": drive_mode, "p": p, "turret": turret, "gun": gun
	}
	return display
