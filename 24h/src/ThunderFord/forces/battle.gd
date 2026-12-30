extends RefCounted
## Entry point for a fresh, deterministic sortie. No nodes, input devices or file IO.

const Vehicle = preload("res://forces/vehicle.gd")
const Flight = preload("res://forces/trajectory.gd")
const Tactics = preload("res://forces/crew_ai.gd")
const Mission = preload("res://forces/mission.gd")

var land
var mode := 0
var model := 0
var difficulty := 1
var rng := RandomNumberGenerator.new()
var vehicles: Array[Vehicle] = []
var events: Array = []
var clouds: Array = []
var shells: Array = []
var clock := 0.0
var result := 0
var reason := ""
var goals := PackedVector2Array()
var names := PackedStringArray()
var objective := Vector2.ZERO
var stage := 0
var stage_at := 0.0
var alarm_at := -1.0
var radius := 0.0
var capture := 0.0
var contested := false
var remaining := -1.0
var shots := 0
var hits := 0
var kills := 0
var wave := 1
var waves := 1
var wave_at := 0.0
var order_at := Vector2.INF
var hold_time := 0.0
var _viewer: Vehicle
var _samples: Array = []
var _samples_at := -1.0


func _init(terrain, game_mode: int, player_model: int, level: int = 1, seed_id: int = 172) -> void:
	land = terrain
	mode = clampi(game_mode, 0, 3)
	model = clampi(player_model, 0, 1)
	difficulty = clampi(level, 0, 2)
	rng.seed = seed_id
	Mission.setup(self)
	_viewer = Vehicle.new(0, model, 0, Vector2.ZERO, 0.0, "player", 1)
	Tactics.scan(self, vehicles[0])


func solution(point: Vector3, velocity: Vector3 = Vector3.ZERO, id: int = 0) -> Dictionary:
	return Flight.solution(vehicles[id], point, velocity)


func trace(id: int = 0, limit: float = 950.0) -> Dictionary:
	return Flight.trace(self, vehicles[id], limit)


func inspect(a: Vector3, b: Vector3, ignore_id: int = 0) -> Dictionary:
	return Flight.inspect(self, a, b, ignore_id)


func obstacles() -> PackedVector2Array:
	# Only friendly vehicles and confirmed wrecks belong on the player's route.
	var result_points := PackedVector2Array()
	for v in vehicles:
		if v.id != 0 and v.active and (v.team == 0 or (not v.live and v.wreck_known)):
			v.append_footprint(result_points)
	return result_points


func pose_for_display(p: Vector2, yaw: float, turn: float, lift: float) -> Dictionary:
	_viewer.p = p
	_viewer.yaw = yaw
	_viewer.turn = turn
	_viewer.lift = lift
	_viewer.ground(land, true)
	_viewer.articulate()
	return _viewer.snapshot()


func order(p: Vector2) -> void:
	if mode == 3 or result != 0 or not vehicles[1].live:
		return
	order_at = land.resolve(p, 2.5) if p.is_finite() else Vector2.INF
	var ally := vehicles[1]
	ally.route.clear()
	ally.mind_at = 0.0
	ally.sidestep_until = 0.0
	ally.halt_until = 0.0
	ally.reverse_until = 0.0
	ally.blocked = 0.0


func sample() -> Array:
	if _samples_at != clock:
		_samples = []
		for v in vehicles:
			_samples.append(v.snapshot())
		_samples_at = clock
	return _samples


func status() -> Dictionary:
	var alive := 0
	for v in vehicles:
		if v.team != 0 and v.active and v.live:
			alive += 1
	return {
		"clock": clock, "result": result, "reason": reason, "objective": objective,
		"radius": radius, "progress": capture, "step": stage, "goals": goals,
		"contested": contested, "remaining": remaining, "shots": shots, "hits": hits,
		"kills": kills, "wave": wave, "waves": waves, "order": order_at,
		"alive": alive, "goal_name": names[stage], "hold_time": hold_time, "stage_at": stage_at
	}


func notice(message: String) -> void:
	events.append({"kind": "notice", "p": vehicles[0].pose.origin, "text": message})


func wreck(v: Vehicle, attacker: int, cause: String) -> void:
	if not v.live:
		return
	v.live = false
	v.wreck_known = v.team == 0 or v.seen
	v.reason = cause
	v.life_end = clock
	v.speed = 0.0
	v.angular = 0.0
	v.velocity = Vector3.ZERO
	v.blaze = 0.0
	v.fixing = false
	v.drive_mode = "Выбыл"
	v.seats_wait = 0.0
	v.stun = 0.0
	var loss:="sink" if v.flood >= Vehicle.FLOOD_TIME else "wreck"
	events.append({"kind": loss, "id": v.id, "p": v.pose.origin, "by": attacker, "reason": cause})
	for other in vehicles:
		if other.live:
			other.plan_at = minf(other.plan_at, clock + 0.09 * other.id)
			other.revision = -1
	if v.team == 1 and attacker == 0:
		kills += 1
	elif v.team == 0 and v.id != 0:
		order_at = Vector2.INF
		notice("Ведомый выбыл из боя")
	_samples_at = -1.0


func _smoke(v: Vehicle) -> void:
	if v.smoke <= 0 or v.smoke_wait > 0.0:
		return
	v.smoke -= 1
	v.smoke_wait = 17.5
	var axis := Vector3(v.direction.x, 0.0, v.direction.z).normalized()
	var center := v.turret.origin + 9.6 * axis
	center.y = land.height(Vector2(center.x, center.z)) + 2.0
	var wall: Dictionary = land.cast(v.turret.origin, center, 1)
	if not wall.is_empty():
		center = wall.p - axis * 0.4
	clouds.append({"p": center, "r": 1.55, "life": 17.0, "id": v.id})
	events.append({"kind": "smoke", "id": v.id, "p": center})
	for observer in vehicles:
		if observer.active:
			observer.eye_at = 0.0


func _pulses(v: Vehicle, cmd: Dictionary) -> void:
	if cmd.get("extinguish", false) and v.blaze > 0.0 and v.bottles > 0:
		v.blaze = 0.0
		v.bottles -= 1
		v.arson = -1
		if v.id == 0:
			notice("Огонь потушен")
	if cmd.get("repair", false) and not v.faults.is_empty():
		v.fixing = not v.fixing
	if cmd.get("smoke", false):
		_smoke(v)
	var ammo: int = cmd.get("ammo", v.ammo)
	if ammo != v.ammo and ammo in [0, 1] and v.stock[ammo] > 0:
		v.ammo = ammo
		v.cycle = v.reload_time()
		v.loading = v.cycle
	if v.id != 0:
		# AI decisions can outlast one physics tick. Consume button edges only once.
		cmd.erase("repair")
		cmd.erase("extinguish")
		cmd.erase("smoke")
		cmd.erase("ammo")


func _maintain(v: Vehicle, dt: float) -> void:
	var repairing := v.fixing
	if v.cooldown(dt) and v.id == 0:
		notice("Экипаж сменил места")
	if repairing and not v.fixing and v.id == 0:
		notice("Ремонт завершён")
	if v.blaze > 0.0:
		v.blaze = maxf(0.0, v.blaze - dt)
		if v.blaze <= 0.0:
			wreck(v, v.arson, "Машина сгорела")
	if v.role == "range_player":
		v.smoke = 3
		v.bottles = 2
		v.stock = [26, 10] if v.type == 0 else [21, 9]
	elif v.stock[v.ammo] == 0 and v.stock[1 - v.ammo] > 0:
		v.ammo = 1 - v.ammo
		v.loading = v.cycle


func _contacts() -> void:
	# Separating axes of horizontal hull footprints, including stationary wrecks.
	for i in vehicles.size():
		var a := vehicles[i]
		if not a.active:
			continue
		for j in range(i + 1, vehicles.size()):
			var b := vehicles[j]
			if not b.active or (not a.live and not b.live):
				continue
			var delta := b.p - a.p
			if delta.length_squared() > 50.0:
				continue
			var az := Vector2(-sin(a.yaw), -cos(a.yaw))
			var bz := Vector2(-sin(b.yaw), -cos(b.yaw))
			var ax := Vector2(-az.y, az.x)
			var bx := Vector2(-bz.y, bz.x)
			var depth := INF
			var normal := Vector2.ZERO
			for axis: Vector2 in [ax, az, bx, bz]:
				var ra := 1.58 * absf(ax.dot(axis)) + 3.03 * absf(az.dot(axis))
				var rb := 1.58 * absf(bx.dot(axis)) + 3.03 * absf(bz.dot(axis))
				var sep := delta.dot(axis)
				var overlap := ra + rb - absf(sep)
				if overlap < depth:
					depth = overlap
					normal = axis * (-1.0 if sep < 0.0 else 1.0)
			if depth <= 0.0:
				continue
			var wa := (1.0 if a.type == 0 else 0.72) if a.live else 0.0
			var wb := (1.0 if b.type == 0 else 0.72) if b.live else 0.0
			var impulse := normal * minf(depth + 0.001, 0.45) / (wa + wb)
			a.settle_after_contact(land, -impulse * wa)
			b.settle_after_contact(land, impulse * wb)
			if a.live:
				a.blocked_by = b.id
			if b.live:
				b.blocked_by = a.id


func _tick(dt: float, controls: Dictionary, edge: bool) -> void:
	clock += dt
	for k in range(clouds.size() - 1, -1, -1):
		var cloud: Dictionary = clouds[k]
		cloud.r = minf(11.9, cloud.r + dt * 7.8)
		cloud.life -= dt
		cloud.p += Vector3(0.37, 0.032, -0.17) * dt
		if cloud.life <= 0.0:
			clouds.remove_at(k)
	for v in vehicles:
		if v.team != 0 and v.age >= 0.0:
			v.age += dt
			if v.age > 0.25:
				v.seen = false
	for v in vehicles:
		if not v.active or not v.live:
			continue
		Tactics.scan(self, v)
		var cmd := controls if v.id == 0 else Tactics.decide(self, v)
		if v.id != 0 or edge:
			_pulses(v, cmd)
		_maintain(v, dt)
		if v.live:
			v.drive(land, dt, cmd)
	_contacts()
	var driver:=vehicles[0]
	if driver.active and driver.live:
		driver.water_step(land,dt)
		if driver.flood >= Vehicle.FLOOD_TIME - .000001:
			driver.flood = Vehicle.FLOOD_TIME
			wreck(driver,-1,"Машина затоплена")
		elif driver.contact_pulse>0.:
			events.append({"kind":"ram", "id":0, "p":driver.pose.origin,"force":driver.contact_pulse})
	for v in vehicles:
		if v.live and v.active:
			v.aim(dt, controls if v.id == 0 else v.decision)
	for v in vehicles:
		if not v.can_fire():
			continue
		var cmd := controls if v.id == 0 else v.decision
		if cmd.get("trigger", false) and (v.id == 0 or Tactics.safe_to_fire(self, v)):
			Flight.launch(self, v)
	Flight.advance(self, dt)
	Mission.update(self, dt)


func step(dt: float, cmd: Dictionary = {}) -> void:
	events.clear()
	if dt <= 0.0 or result != 0:
		return
	# The caller normally supplies 1/60 s. Subdivide larger deltas without replaying pulses.
	var parts := maxi(1, ceili(dt * 60.0 - 0.0001))
	for sub in parts:
		_tick(dt / parts, cmd, sub == 0)
		if result != 0:
			break
