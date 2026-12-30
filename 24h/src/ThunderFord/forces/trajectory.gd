extends RefCounted
## Fictional projectile motion in game units. Linear drag is integrated in time,
## and every traveled segment is swept against the same scenery and vehicles.

const Vehicle = preload("res://forces/vehicle.gd")
const Impact = preload("res://forces/impact.gd")
const DRAG := 0.077
const FALL := Vector3(0.0, -15.45, 0.0)
const MAX_TIME := 7.4
const MAX_RANGE := 1080.0


static func speed(v: Vehicle) -> float:
	return (219.0 if v.type == 0 else 238.0) if v.ammo == 0 else (157.0 if v.type == 0 else 169.0)


static func _duration(t: float) -> float:
	return (1.0 - exp(-DRAG * t)) / DRAG


static func solution(v: Vehicle, point: Vector3, velocity: Vector3) -> Dictionary:
	# Recompute the moving hinge as the barrel swings, which matters at very short range.
	var launch := speed(v)
	var inherited := v.velocity * 0.82
	var tip := v.gun_length()
	var base := v.pose * Vehicle.PIVOT
	var hinge := v.gun.origin
	var t := maxf(0.0, (point.distance_to(hinge) - tip) / launch)
	var dir := v.direction
	var local := Vector3.FORWARD
	var residual := INF
	for i in 9:
		var s := _duration(t)
		var q := point + velocity * t - hinge - inherited * s - FALL * ((t - s) / DRAG)
		if q.length_squared() < 0.000001:
			break
		dir = q.normalized()
		local = v.pose.basis.transposed() * dir
		var turn := atan2(-local.x, -local.z)
		var mount := base + v.pose.basis * (Basis(Vector3.UP, turn) * Vehicle.HINGE)
		var distance_error := q.length() - tip - launch * s
		residual = absf(distance_error) + mount.distance_to(hinge)
		hinge = mount
		if residual < 0.0002 or i == 8:
			break
		# Correct the flight time with the derivative of the same motion used by
		# advance(). A range-only iteration converges slowly on uphill moving shots.
		var drag_scale := 1.0 - DRAG * s
		var closing := launch * drag_scale - dir.dot(velocity - inherited * drag_scale - FALL * s)
		if closing < 0.05:
			break
		t = clampf(t + distance_error / closing, 0.0, MAX_TIME + 1.0)
	var rel := asin(clampf(local.y, -1.0, 1.0))
	# A barrel already overlapping a very close target hits on the hinge-to-tip sweep.
	var solved := residual < 0.035 or (t == 0.0 and hinge.distance_to(point) <= tip)
	var possible := solved and rel >= Vehicle.LOWER and rel <= Vehicle.UPPER and hinge.distance_to(point) > 0.10 and t < MAX_TIME and base.distance_to(point + velocity*t) < MAX_RANGE
	return {
		"yaw": atan2(-dir.x, -dir.z), "pitch": asin(clampf(dir.y, -1.0, 1.0)),
		"flight": t, "in_range": possible, "dir": dir, "lead": point + velocity * t
	}


static func cloud_entry(clouds: Array, a: Vector3, b: Vector3) -> float:
	if clouds.is_empty():
		return INF
	var ray := b - a
	var span := ray.length()
	if span < 0.001:
		return INF
	var axis := ray / span
	var entry := INF
	for cloud in clouds:
		var shift: Vector3 = cloud.p - a
		var along := shift.dot(axis)
		var r: float = cloud.r * clampf(cloud.life * 0.5, 0.0, 1.0)
		var disc := r * r - shift.length_squared() + along * along
		if disc < 0.0:
			continue
		var half := sqrt(disc)
		var left := maxf(0.0, along - half)
		var right := minf(span, along + half)
		if right - left > 0.90:
			entry = minf(entry, left)
	return entry


static func first(battle, a: Vector3, b: Vector3, ignore: int, mode: int, visible_only: bool, skip: int = -1) -> Dictionary:
	var found: Dictionary = battle.land.cast(a, b, mode)
	var best := a.distance_squared_to(b) + 0.0001
	if not found.is_empty():
		best = a.distance_squared_to(found.p)
		found["victim"] = -1
	if visible_only and not battle.clouds.is_empty():
		var fog := cloud_entry(battle.clouds, a, b)
		if fog * fog < best:
			best = fog * fog
			var dir := a.direction_to(b)
			found = {"p": a + dir * fog, "n": -dir, "victim": -1, "kind": "smoke"}
	for v: Vehicle in battle.vehicles:
		if not v.active or v.id == ignore or v.id == skip:
			continue
		if visible_only and v.team != 0 and not v.seen:
			continue
		var hit := Impact.contact(v, a, b)
		if not hit.is_empty():
			var d2 := a.distance_squared_to(hit.p)
			if d2 < best:
				best = d2
				found = hit
	return found


static func _readout(hit: Dictionary, start: Vector3, finish: Vector3, time: float) -> Dictionary:
	var p: Vector3 = hit.get("p", finish)
	return {
		"p": p, "n": hit.get("n", Vector3.ZERO), "kind": hit.get("kind", ""),
		"victim": hit.get("victim", -1), "distance": start.distance_to(p), "flight": time
	}


static func inspect(battle, a: Vector3, b: Vector3, ignore: int) -> Dictionary:
	return _readout(first(battle, a, b, ignore, 1, true), a, b, 0.0)


static func trace(battle, v: Vehicle, limit: float) -> Dictionary:
	var start := v.muzzle
	var hit := first(battle, v.gun.origin, start, v.id, 0, true)
	if not hit.is_empty():
		return _readout(hit, start, start, 0.0)
	var pos := start
	var vel := v.direction * speed(v) + v.velocity * 0.82
	var elapsed := 0.0
	var travel := 0.0
	var cap := clampf(limit, 0.01, MAX_RANGE)
	while elapsed < MAX_TIME and travel < cap - 0.0001:
		var dt := minf(0.092, MAX_TIME - elapsed)
		var s := _duration(dt)
		var delta := vel * s + FALL * ((dt - s) / DRAG)
		var k := minf(1.0, (cap - travel) / maxf(0.0001, delta.length()))
		var dest := pos + delta * k
		hit = first(battle, pos, dest, v.id, 0, true)
		if not hit.is_empty():
			return _readout(hit, start, dest, elapsed + dt * pos.distance_to(hit.p) / maxf(0.001, delta.length()))
		elapsed += dt * k
		travel += delta.length() * k
		pos = dest
		vel += (FALL - vel * DRAG) * s
	return _readout({}, start, pos, elapsed)


static func launch(battle, v: Vehicle) -> void:
	var rng: RandomNumberGenerator = battle.rng
	var jitter := Vector3(clampf(rng.randfn(), -2.2, 2.2) * v.drift, clampf(rng.randfn(), -2.2, 2.2) * v.drift, -1.0)
	var dir := (v.gun.basis * jitter).normalized()
	var shell := {
		"id": v.id, "team": v.team, "ammo": v.ammo, "p": v.muzzle, "origin": v.muzzle,
		"v": dir * speed(v) + v.velocity * 0.82, "launch": speed(v),
		"charge": 1.14 if v.type == 0 else 1.39, "time": 0.0, "bounces": 0,
		"skip": -1, "penetrations": 0, "counted": false, "last_prop": -2
	}
	battle.events.append({"kind": "fire", "id": v.id, "p": v.muzzle, "dir": dir, "ammo": v.ammo})
	if v.id == 0:
		battle.shots += 1
	if v.role != "range_player":
		v.stock[v.ammo] -= 1
	v.shot_count += 1
	v.last_shot = battle.clock
	v.cycle = v.reload_time()
	if v.stock[v.ammo] <= 0 and v.stock[1 - v.ammo] > 0:
		v.ammo = 1 - v.ammo
		if v.id == 0:
			battle.notice("Смена снаряда · предыдущий тип израсходован")
	v.loading = v.cycle
	var barrel := first(battle, v.gun.origin, v.muzzle, v.id, 0, false)
	v.recoil()
	if barrel.is_empty() or _strike(battle, shell, barrel):
		battle.shells.append(shell)


static func _report(battle, shell: Dictionary, p: Vector3, n: Vector3, mat: String, victim: int, damage: Dictionary, ricochet: bool) -> void:
	battle.events.append({
		"kind": "hit", "p": p, "id": shell.id, "victim": victim, "n": n,
		"mat": mat, "ammo": shell.ammo, "dir": shell.v.normalized(),
		"damage": damage, "ricochet": ricochet, "distance": p.distance_to(shell.origin)
	})
	if victim < 0:
		return
	var vehicle: Vehicle = battle.vehicles[victim]
	if not vehicle.live:
		return
	if shell.id == 0 and vehicle.team != 0 and not shell.counted:
		battle.hits += 1
		shell.counted = true
	if damage.loss != "":
		battle.wreck(vehicle, shell.id, damage.loss)
	elif victim == 0 and damage.fire:
		battle.notice("Пожар! Задействуйте огнетушитель" if vehicle.bottles > 0 else "Пожар! Огнетушители израсходованы")


static func _burst(battle, shell: Dictionary, p: Vector3, n: Vector3, skip: int) -> void:
	var epicenter := p + n * 0.08
	for v: Vehicle in battle.vehicles:
		if not v.active or not v.live or v.id == skip:
			continue
		var center := v.pose * Vector3(0.0, 1.0, 0.0)
		if center.distance_squared_to(p) > 38.0:
			continue
		var edge := Impact.contact(v, epicenter, center)
		if edge.is_empty():
			continue
		var distance := p.distance_to(edge.p)
		if distance > 3.8 or not battle.land.cast(epicenter, edge.p, 1).is_empty():
			continue
		var power := clampf(1.05 - distance * 0.23, 0.10, 1.0)
		var damage := Impact.blast(v, edge.p, power, shell.id, battle.clock)
		if not damage.parts.is_empty():
			_report(battle, shell, edge.p, edge.n, "metal", v.id, damage, false)


static func _strike(battle, shell: Dictionary, hit: Dictionary) -> bool:
	var victim: int = hit.get("victim", -1)
	var ricochet := false
	var damage := {}
	var dir: Vector3 = shell.v.normalized()
	var p: Vector3 = hit.p
	var n: Vector3 = hit.n
	if victim >= 0:
		damage = Impact.hit_vehicle(battle.vehicles[victim], hit, shell, battle.rng, battle.clock)
		ricochet = damage.ricochet
	else:
		if hit.id >= 0 and hit.id == shell.last_prop:
			return false
		battle.land.impact(hit, 1.0 if shell.ammo == 0 else 3.0, dir)
		var hard: bool = hit.kind == "stone" or hit.kind == "metal"
		ricochet = shell.ammo == 0 and hard and -dir.dot(n) < 0.23
	_report(battle, shell, p, n, hit.kind, victim, damage, ricochet)
	if shell.ammo == 1:
		_burst(battle, shell, p, n, victim)
		return false
	if ricochet and shell.bounces < 1:
		shell.bounces += 1
		shell.v = shell.v.bounce(n) * 0.59
		shell.p = p + n * 0.046
		shell.skip = victim
		return true
	if victim < 0 and hit.kind in ["leaf", "glass", "wood"] and hit.id != shell.last_prop and shell.penetrations < 3:
		shell.v *= 0.81 if hit.kind == "wood" else 0.965
		shell.penetrations += 1
		shell.last_prop = hit.id
		shell.p = p + dir * 0.035
		return true
	return false


static func advance(battle, dt: float) -> void:
	var shells: Array = battle.shells
	var s := _duration(dt)
	for idx in range(shells.size() - 1, -1, -1):
		var shell: Dictionary = shells[idx]
		var pos: Vector3 = shell.p
		var vel: Vector3 = shell.v
		var finish := pos + vel * s + FALL * ((dt - s) / DRAG)
		shell.time += dt
		var ignore: int = shell.id if shell.bounces == 0 else -1
		var hit := first(battle, pos, finish, ignore, 0, false, shell.skip)
		shell.v += (FALL - vel * DRAG) * s
		shell.p = finish
		if not hit.is_empty():
			if not _strike(battle, shell, hit):
				shells.remove_at(idx)
		elif shell.time > MAX_TIME or finish.distance_squared_to(shell.origin) > MAX_RANGE * MAX_RANGE:
			shells.remove_at(idx)
