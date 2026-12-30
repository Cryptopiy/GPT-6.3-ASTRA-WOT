extends RefCounted
## Ordered objectives and reinforcement schedules. Each spawn and resupply is
## explicit so replaying a seed never depends on viewport or graphical quality.

const Vehicle = preload("res://forces/vehicle.gd")
const BRIDGE := Vector2(0, -56)
const VILLAGE := Vector2(0, -215)
const ORCHARD := Vector2(-330, -225)
const ELEVATOR := Vector2(330, -215)
const RANGE := Vector2(350, 300)
const WAVE_TIMES := [0.0, 43.0, 88.0]


static func _open(battle, point: Vector2, exclude: int = -1) -> bool:
	if not battle.land.is_free(point, 3.55):
		return false
	for other: Vehicle in battle.vehicles:
		if other.id != exclude and other.p.distance_squared_to(point) < 64.0:
			return false
	return true


static func _place(battle, p: Vector2, exclude: int = -1) -> Vector2:
	if _open(battle, p, exclude):
		return p
	for distance in range(4, 56, 4):
		for side in 16:
			var point := p + Vector2.RIGHT.rotated(side * TAU / 16.0) * distance
			if _open(battle, point, exclude):
				return point
	return battle.land.resolve(p, 3.0)


static func _add(battle, model: int, faction: int, p: Vector2, yaw: float, role: String, group: int = 1) -> Vehicle:
	var v := Vehicle.new(battle.vehicles.size(), model, faction, _place(battle, p), yaw, role, group)
	v.ground(battle.land, true)
	v.articulate()
	v.guard_until = 5.0 if faction == 0 else 8.25
	if role == "dummy":
		v.bottles = 0
		v.smoke = 0
	elif faction == 1:
		v.bottles = 1 + v.type
		v.smoke = 1 + v.type
	if role == "assault" and group > 1:
		v.active = false
		v.live = false
	if faction == 1 and role != "dummy" and ((v.id + group) % 4 == 0 or (battle.difficulty == 0 and v.id % 2 == 0)):
		v.ammo = 1
	battle.vehicles.append(v)
	return v


static func setup(battle) -> void:
	var ally_model := 0
	match battle.mode:
		0:
			battle.goals = PackedVector2Array([BRIDGE])
			battle.names = PackedStringArray(["Северный съезд"])
			battle.radius = 26.0
			battle.hold_time = 9.0
			_add(battle, battle.model, 0, Vector2(0, 260), 0.0, "player")
			_add(battle, ally_model, 0, Vector2(12, 273), 0.02, "wing")
			_add(battle, 0, 1, Vector2(5, -36), PI, "screen")
			_add(battle, 0, 1, Vector2(103, -102), 2.77, "guard")
			_add(battle, 1, 1, Vector2(-128, -168), -2.52, "reserve")
		1:
			battle.goals = PackedVector2Array([VILLAGE])
			battle.names = PackedStringArray(["Каменный Двор"])
			battle.radius = 40.0
			battle.hold_time = 22.0
			battle.remaining = 150.0
			battle.waves = 3
			_add(battle, battle.model, 0, VILLAGE, PI, "player")
			_add(battle, ally_model, 0, VILLAGE + Vector2(-17, 8), 2.96, "wing")
			_add(battle, 0, 1, Vector2(0, 60), 0.0, "assault", 1)
			_add(battle, 0, 1, Vector2(179, -86), 0.80, "assault", 1)
			_add(battle, 0, 1, Vector2(-302, -216), -PI * 0.5, "assault", 2)
			_add(battle, 1, 1, Vector2(-237, -76), -0.98, "assault", 2)
			_add(battle, 1, 1, Vector2(0, 90), 0.0, "assault", 3)
			_add(battle, 0, 1, Vector2(340, -201), PI * 0.5, "assault", 3)
			if battle.difficulty == 2:
				_add(battle, 0, 1, Vector2(-321, -279), -1.80, "assault", 3)
		2:
			battle.goals = PackedVector2Array([ORCHARD, VILLAGE, ELEVATOR])
			battle.names = PackedStringArray(["Сады", "Каменный Двор", "Элеватор"])
			battle.radius = 30.0
			battle.hold_time = 8.0
			_add(battle, battle.model, 0, Vector2(-318, 260), -0.02, "player")
			_add(battle, ally_model, 0, Vector2(-330, 272), -0.06, "wing").lane = -1.0
			_add(battle, 0, 1, Vector2(-345, -76), PI, "screen", 1)
			_add(battle, 0, 1, ORCHARD + Vector2(-21, 8), -2.75, "guard", 1)
			_add(battle, 0, 1, VILLAGE + Vector2(-73, 0), PI * 0.5, "screen", 2)
			_add(battle, 1, 1, VILLAGE + Vector2(35, -56), 2.26, "reserve", 2)
			_add(battle, 0, 1, ELEVATOR + Vector2(-83, 33), 1.10, "screen", 3)
			_add(battle, 1, 1, ELEVATOR + Vector2(26, -32), 1.98, "reserve", 3)
		3:
			battle.goals = PackedVector2Array([RANGE])
			battle.names = PackedStringArray(["Полигон"])
			battle.radius = 0.0
			_add(battle, battle.model, 0, RANGE, 0.0, "range_player")
			_add(battle, 0, 1, Vector2(350, 130), PI, "dummy")
			_add(battle, 1, 1, Vector2(290, 86), -2.18, "dummy")
			_add(battle, 0, 1, Vector2(413, 95), PI * 0.5, "dummy")
			_add(battle, 0, 1, Vector2(313, 235), -PI * 0.5, "dummy").lane = 1.0
			_add(battle, 1, 1, Vector2(391, 184), -PI * 0.5, "dummy").lane = -1.0
	battle.objective = battle.goals[0]


static func _refresh_targets(battle) -> void:
	for i in battle.vehicles.size():
		var old: Vehicle = battle.vehicles[i]
		if old.live or battle.clock - old.life_end < (9.0 if i != 0 else 3.0):
			continue
		var fresh := Vehicle.new(i, old.type, old.team, _place(battle, old.spawn, i), old.initial_yaw, old.role, 1)
		fresh.ground(battle.land, true)
		fresh.articulate()
		if i > 0:
			fresh.smoke = 0
			fresh.bottles = 0
		battle.vehicles[i] = fresh


static func _resupply(battle) -> void:
	for v: Vehicle in battle.vehicles:
		if v.team != 0 or not v.live:
			continue
		v.crew = [0, 1, 2, 3]
		v.faults.clear()
		v.supply()
		v.blaze = 0.0
		v.fixing = false
		v.seats_wait = 0.0
		v.stun = 0.0
		v.loading = 0.0
		v.resupply_at = battle.clock


static func _wave_site(battle, v: Vehicle) -> Vector2:
	# A forward patrol may have occupied the original entry point. Keep the
	# same approach road but move the column back, preferably behind cover.
	var nearby := false
	for car: Vehicle in battle.vehicles:
		if car.team == 0 and car.live and car.p.distance_squared_to(v.spawn) < 145.0 * 145.0:
			nearby = true
			break
	if not nearby:
		return _place(battle, v.spawn, v.id)
	var outward: Vector2 = battle.objective.direction_to(v.spawn)
	var side := Vector2(-outward.y, outward.x)
	var fallback := Vector2.INF
	for distance: int in [82, 134, 179, 219]:
		for offset: int in [0, 29, -29]:
			var pos := v.spawn + outward * distance + side * offset
			if not _open(battle, pos, v.id):
				continue
			var top := Vector3(pos.x, battle.land.height(pos) + 3.05, pos.y)
			var clear := true
			var hidden := true
			for friend: Vehicle in battle.vehicles:
				if friend.team != 0 or not friend.live:
					continue
				if friend.p.distance_squared_to(pos) < 105.0 * 105.0:
					clear = false
					break
				if battle.land.cast(friend.turret.origin + Vector3.UP * 1.10, top, 1).is_empty():
					hidden = false
			if clear:
				if hidden:
					return pos
				fallback = pos
	return fallback if fallback.is_finite() else _place(battle, v.spawn + outward * 160.0, v.id)


static func _defend(battle, dt: float, defenders: int, attackers: int, active: int) -> void:
	battle.remaining = maxf(0.0, battle.remaining - dt)
	battle.contested = defenders > 0 and attackers > 0
	if attackers > 0 and defenders == 0:
		battle.capture = minf(1.0, battle.capture + dt / battle.hold_time)
	elif attackers == 0:
		battle.capture = maxf(0.0, battle.capture - dt / 12.0)
	if battle.capture >= 1.0:
		battle.result = 2
		battle.reason = "Противник занял площадь"
		return
	if battle.remaining <= 0.0 or (battle.wave == battle.waves and active == 0):
		battle.result = 1
		battle.reason = "Каменный Двор удержан"
		return
	if battle.wave == battle.waves:
		return
	if battle.clock >= WAVE_TIMES[battle.wave] or (active == 0 and battle.clock - battle.wave_at > 18.0):
		battle.wave += 1
		battle.wave_at = battle.clock
		for v: Vehicle in battle.vehicles:
			if v.team == 1 and v.wave == battle.wave:
				v.p = _wave_site(battle, v)
				v.ground(battle.land, true)
				v.articulate()
				v.active = true
				v.live = true
				v.guard_until = battle.clock + 3.8
		if battle.wave == 2:
			battle.notice("Атака с запада")
		else:
			battle.notice("Последняя атака · мост, запад и восток" if battle.difficulty == 2 else "Последняя атака · мост и восточная дорога")


static func update(battle, dt: float) -> void:
	if battle.mode == 3:
		_refresh_targets(battle)
		return
	var player: Vehicle = battle.vehicles[0]
	if not player.live:
		battle.result = 2
		battle.reason = player.reason
		return
	var defenders := 0
	var attackers := 0
	var active := 0
	for v: Vehicle in battle.vehicles:
		if not v.active or not v.live:
			continue
		active += v.team
		if v.p.distance_squared_to(battle.objective) <= battle.radius * battle.radius:
			defenders += 1 - v.team
			attackers += v.team
	if battle.mode == 1:
		_defend(battle, dt, defenders, attackers, active)
		return
	var within: bool = player.p.distance_to(battle.objective) <= battle.radius
	battle.contested = within and attackers > 0
	if within and attackers == 0:
		battle.capture = minf(1.0, battle.capture + dt / battle.hold_time)
	elif not within:
		battle.capture = maxf(0.0, battle.capture - dt / 5.0)
	if battle.capture < 1.0:
		return
	if battle.stage + 1 >= battle.goals.size():
		battle.result = 1
		battle.reason = "Переправа взята" if battle.mode == 0 else "Элеватор занят · рейд завершён"
	else:
		var captured: String = battle.names[battle.stage]
		battle.stage += 1
		battle.stage_at = battle.clock
		battle.alarm_at = -1.0
		battle.objective = battle.goals[battle.stage]
		battle.capture = 0.0
		battle.contested = false
		_resupply(battle)
		battle.notice("%s · экипаж и запасы пополнены" % captured)
