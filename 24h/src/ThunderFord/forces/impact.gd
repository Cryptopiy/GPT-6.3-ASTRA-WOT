extends RefCounted
## Geometric hit volumes in the three visible frames of reference. Coefficients
## below are dimensionless game rules shared by both sides and all difficulties.

const Vehicle = preload("res://forces/vehicle.gd")
const NONE := Vector4(0.0, 0.0, 0.0, 2.0)
const LOWER := [
	Vector4(0, -1, 0, -0.41), Vector4(0, 1, 0, 1.245),
	Vector4(-1, 0, 0, 0.985), Vector4(1, 0, 0, 0.985)
]
const ROOF := [Vector4(0, -1, 0, -1.245), Vector4(0, 1, 0, 1.72)]
const SLOPE_M := [
	Vector4(0, -0.8992, -1, 2.1713), Vector4(0, 1.2556, -1, 4.4447),
	Vector4(0, -0.6822, 1, 2.2803), Vector4(0, 0.7068, 1, 3.7457)
]
const SLOPE_H := [
	Vector4(0, -0.9748, -1, 2.1403), Vector4(0, 0.9161, -1, 4.0407),
	Vector4(0, -0.7395, 1, 2.2568), Vector4(0, 0.5734, 1, 3.5763)
]
const BOTTOM := [LOWER + SLOPE_M, LOWER + SLOPE_H]
const DECK := [
	ROOF + SLOPE_M + [Vector4(-1, 0.4632, 0, 2.0266), Vector4(1, 0.4632, 0, 2.0266)],
	ROOF + SLOPE_H + [Vector4(-1, 0.2905, 0, 1.8667), Vector4(1, 0.2905, 0, 1.8667)]
]
const TURRET := [[
	Vector4(0,-1,0,-0.08), Vector4(0,1,0,1.08),
	Vector4(-1,0,0,1.24), Vector4(1,0,0,1.24),
	Vector4(-1,0.3944,0,1.386), Vector4(1,0.3944,0,1.386),
	Vector4(0,0,-1,1.04), Vector4(0,0,1,1.42),
	Vector4(0,0.197,-1,1.113), Vector4(0,0.451,1,1.587),
	Vector4(-1,0.33,-0.83,1.82), Vector4(1,0.33,-0.83,1.82),
	Vector4(-1,0.48,0.91,2.04), Vector4(1,0.48,0.91,2.04)
], [
	Vector4(0,-1,0,-0.08), Vector4(0,1,0,1.19),
	Vector4(-1,0,0,1.35), Vector4(1,0,0,1.35),
	Vector4(-1,0.183,0,1.418), Vector4(1,0.183,0,1.418),
	Vector4(0,0,-1,1.09), Vector4(0,0,1,1.54),
	Vector4(0,0.159,-1,1.149), Vector4(0,0.22,1,1.621),
	Vector4(-1,0.188,-0.83,1.94), Vector4(1,0.188,-0.83,1.94),
	Vector4(-1,0.247,0.91,2.16), Vector4(1,0.247,0.91,2.16)
]]
const RADII := {
	"gear": Vector3(0.85, 0.35, 0.46), "motor": Vector3(0.70, 0.55, 0.91),
	"fuel": Vector3(0.25, 0.54, 0.84), "rack": Vector3(0.32, 0.50, 0.85),
	"ring": Vector3(0.96, 0.155, 0.98), "breech": Vector3(0.33, 0.31, 0.55),
	"crew0": Vector3(0.29, 0.45, 0.32), "crew1": Vector3(0.27, 0.47, 0.34),
	"crew2": Vector3(0.29, 0.49, 0.36), "crew3": Vector3(0.29, 0.46, 0.33)
}
const REPAIR := {
	"left": 6.1, "right": 6.1, "motor": 8.6, "gear": 7.2, "gun": 8.1,
	"ring": 6.8, "breech": 7.7, "rack": 5.0, "fuel": 4.4
}
const NAMES := {
	"left": "левая гусеница", "right": "правая гусеница", "motor": "двигатель",
	"gear": "трансмиссия", "gun": "ствол", "ring": "погон башни",
	"breech": "казённик", "rack": "боеукладка", "fuel": "топливный бак",
	"crew0": "механик", "crew1": "наводчик", "crew2": "заряжающий", "crew3": "командир"
}


static func _poly(start: Vector3, ray: Vector3, planes: Array) -> Vector4:
	# Clip a finite segment against each plane, retaining the entry face normal.
	var near_t := 0.0
	var far_t := 1.0
	var normal := Vector3.ZERO
	for plane: Vector4 in planes:
		var n := Vector3(plane.x, plane.y, plane.z)
		var num := plane.w - start.dot(n)
		var den := ray.dot(n)
		if absf(den) < 0.000001:
			if num < 0.0:
				return NONE
			continue
		var t := num / den
		if den < 0.0:
			if t > near_t:
				near_t = t
				normal = n
		else:
			far_t = minf(far_t, t)
		if far_t < near_t:
			return NONE
	if normal == Vector3.ZERO:
		normal = -ray
	normal = normal.normalized()
	return Vector4(normal.x, normal.y, normal.z, near_t)


static func _box(start: Vector3, ray: Vector3, center: Vector3, extent: Vector3) -> Vector4:
	var near_t := 0.0
	var far_t := 1.0
	var n := Vector3.ZERO
	var off := start - center
	for axis in 3:
		var d := ray[axis]
		var s := off[axis]
		if absf(d) < 0.000001:
			if absf(s) > extent[axis]:
				return NONE
			continue
		var a := (-extent[axis] - s) / d
		var b := (extent[axis] - s) / d
		var entry := minf(a, b)
		if near_t < entry:
			near_t = entry
			n = Vector3.ZERO
			n[axis] = -signf(d)
		far_t = minf(far_t, maxf(a, b))
		if far_t < near_t:
			return NONE
	if n == Vector3.ZERO:
		n = -ray.normalized()
	return Vector4(n.x, n.y, n.z, near_t)


static func contact(v: Vehicle, a: Vector3, b: Vector3) -> Dictionary:
	var travel := b - a
	var span := travel.length_squared()
	if span < 0.0000001:
		return {}
	var rel := v.pose.origin + Vector3.UP * 1.35 - a
	var closest := rel - travel * clampf(rel.dot(travel) / span, 0.0, 1.0)
	if closest.length_squared() > 37.0:
		return {}
	var chosen := NONE
	var piece := 0
	var part := ""
	var frame := v.pose
	if closest.length_squared() < 14.7:
		var inv := v.pose.basis.transposed()
		var st := inv * (a - v.pose.origin)
		var ray := inv * travel
		chosen = _poly(st, ray, BOTTOM[v.type])
		var upper := _poly(st, ray, DECK[v.type])
		if upper.w < chosen.w:
			chosen = upper
		var shoe := Vector3(0.30 + v.type * 0.027, 0.565, 2.99)
		for flank in [-1.0, 1.0]:
			var shoe_hit := _box(st, ray, Vector3(1.265 * flank, 0.62, 0.0), shoe)
			if shoe_hit.w < chosen.w:
				chosen = shoe_hit
				part = "left" if flank < 0.0 else "right"
		inv = v.turret.basis.transposed()
		st = inv * (a - v.turret.origin)
		ray = inv * travel
		var turret_hit := _poly(st, ray, TURRET[v.type])
		var bearing := _box(st, ray, Vector3(0.0, 0.05, 0.0), Vector3(0.91, 0.05, 0.91))
		if bearing.w < turret_hit.w:
			turret_hit = bearing
		if turret_hit.w < chosen.w:
			chosen = turret_hit
			part = ""
			piece = 1
			frame = v.turret
	var length := v.gun_length()
	var gun_inv := v.gun.basis.transposed()
	var radius := 0.099 + v.type * 0.018
	var gun_start := gun_inv * (a - v.gun.origin)
	var gun_ray := gun_inv * travel
	var shield := _box(gun_start, gun_ray, Vector3(0.0, 0.0, -0.075), Vector3(0.493 + 0.093 * v.type, 0.344 + 0.047 * v.type, 0.185))
	var collar := _box(gun_start, gun_ray, Vector3(0.0, 0.0, -0.39), Vector3(0.185, 0.185, 0.136 + 0.019 * v.type))
	if collar.w < shield.w:
		shield = collar
	if shield.w < chosen.w:
		chosen = shield
		piece = 2
		part = ""
		frame = v.gun
	var muzzle_hit := _box(gun_start, gun_ray, Vector3(0.0, 0.0, -length * 0.5), Vector3(radius, radius, length * 0.5))
	if muzzle_hit.w < chosen.w:
		chosen = muzzle_hit
		piece = 2
		part = "gun"
		frame = v.gun
	if chosen.w > 1.0:
		return {}
	var p := a + travel * chosen.w
	var local_n := Vector3(chosen.x, chosen.y, chosen.z)
	return {
		"p": p, "n": frame.basis * local_n, "victim": v.id, "kind": "metal",
		"piece": piece, "part": part, "local_n": local_n,
		"local_p": frame.basis.transposed() * (p - frame.origin)
	}


static func _frame(v: Vehicle, p: Vector3) -> Dictionary:
	var entry := v.pose.basis.transposed() * (p - v.pose.origin)
	return {
		"result": "", "through": false, "parts": [], "entry": entry, "end": entry,
		"spots": [], "frame": v.snapshot().duplicate(true),
		"loss": "", "ricochet": false, "fire": false
	}


static func _scar(v: Vehicle, hit: Dictionary, through: bool) -> void:
	if v.scars.size() >= 22:
		v.scars.pop_front()
	v.scars.append({"p": hit.local_p, "n": hit.local_n, "piece": hit.piece, "through": through})


static func _disable(v: Vehicle, part: String, report: Dictionary, spot: Vector3, factor: float = 1.0) -> void:
	if report.parts.has(part):
		return
	if part.begins_with("crew"):
		var index := int(part.right(1))
		if v.crew[index] < 0:
			return
		v.crew[index] = -1
		if index < 2 or (index == 2 and v.crew[3] >= 0):
			v.seats_wait = maxf(v.seats_wait, 3.35 if index < 2 else 2.1)
		if v.crew.count(-1) >= 3:
			report.loss = "Экипаж выбыл из строя"
	else:
		v.faults[part] = maxf(v.faults.get(part, 0.0), float(REPAIR[part]) * factor)
	report.parts.append(part)
	report.spots.append(spot)


static func _ignite(v: Vehicle, report: Dictionary, shooter: int, seconds: float) -> void:
	if v.blaze > 0.0:
		v.blaze = maxf(1.0, v.blaze - 2.2)
	else:
		v.blaze = seconds
	v.arson = shooter
	report.fire = true


static func _notify(v: Vehicle, shooter: int, when: float, direction: Vector3, strain: float) -> void:
	v.last_hit = when
	v.stress = maxf(v.stress, strain)
	v.stun = maxf(v.stun, 0.92 * strain)
	v.impact_yaw = atan2(direction.x, direction.z)
	if shooter != v.id and v.live and v.role != "dummy":
		v.panic_until = when + 3.0
		v.repair_after = when + 0.6


static func _volume_point(start: Vector3, ray: Vector3, center: Vector3, radii: Vector3) -> float:
	# Closest point in ellipsoid space. Values outside the segment are clamped.
	var along := ray / radii
	var delta := (center - start) / radii
	var t := clampf(delta.dot(along) / maxf(0.00001, along.length_squared()), 0.0, 1.0)
	if (delta - along * t).length_squared() > 1.0:
		return -1.0
	return t


static func _interior(v: Vehicle, d: Dictionary, ray: Vector3, shooter: int, rng: RandomNumberGenerator) -> void:
	var entry: Vector3 = d.entry
	var exit := contact(v, v.pose * (entry + ray), v.pose * entry)
	if not exit.is_empty():
		var clipped: Vector3 = v.pose.basis.transposed() * (exit.p - v.pose.origin) - entry
		if clipped.length_squared() < ray.length_squared():
			ray = clipped
			d.end = entry + ray
	# The inner cone widens toward the back. Direct crossings and peripheral
	# fragments are distinct, and only occupied seats can be affected.
	var contacts := []
	for key: String in RADII:
		var center: Vector3 = v.parts[key]
		var size: Vector3 = RADII[key]
		var t := _volume_point(entry, ray, center, size)
		var direct := t >= 0.0
		if not direct:
			var distance := clampf((center - entry).dot(ray.normalized()), 0.0, ray.length())
			var fragments := 0.12 + minf(0.39, distance * 0.102)
			t = _volume_point(entry, ray, center, size + Vector3.ONE * fragments)
			if t < 0.0 or rng.randf() > 0.49:
				continue
		contacts.append([t, key, direct])
	contacts.sort_custom(func(a, b): return a[0] < b[0])
	var fuel := false
	var engine := false
	var direct_heat := false
	var losses := 0
	for item in contacts:
		var key: String = item[1]
		var direct: bool = item[2]
		if key.begins_with("crew"):
			if losses >= 2 or v.crew[int(key.right(1))] < 0:
				continue
			losses += 1
		var spot := entry + ray * float(item[0])
		_disable(v, key, d, spot, 1.0 if direct else 0.70)
		match key:
			"fuel":
				fuel = true
				direct_heat = direct_heat or direct
			"motor":
				engine = true
				direct_heat = direct_heat or direct
			"rack":
				var filled: int = v.stock[0] + v.stock[1]
				var exposure := 0.025 + 0.105 * absf(ray.normalized().x) + 0.085 * maxf(0.0, -ray.normalized().z)
				if d.frame.faults.has("rack"):
					exposure += 0.42
				if d.frame.blaze > 0.0:
					exposure += 0.35
				if direct and filled > 3 and rng.randf() < exposure:
					d.loss = "Подрыв боеукладки"
				elif filled > 0 and (direct or rng.randf() < 0.36):
					v.stock[0] = maxi(0, v.stock[0] - 2)
					v.stock[1] = maxi(0, v.stock[1] - 1)
					_ignite(v, d, shooter, 9.5)
	if fuel or engine:
		var ignition := 0.82 if fuel else 0.53
		if not direct_heat:
			ignition *= 0.42
		if (fuel and engine and direct_heat) or rng.randf() < ignition:
			_ignite(v, d, shooter, 11.0)
	if v.crew[0] >= 0 and v.crew[1] >= 0 and v.crew[2] < 0 and v.crew[3] < 0:
		v.seats_wait = 0.0
	if d.parts.is_empty():
		# An empty compartment absorbs the hit. A ringing hull briefly spoils aim.
		v.stun = maxf(v.stun, 1.40)


static func _label(d: Dictionary, prefix: String) -> void:
	if not d.loss.is_empty():
		d.result = d.loss
	elif d.fire:
		d.result = "Пробитие · пожар"
	elif not d.parts.is_empty():
		d.result = prefix + " · " + String(NAMES[d.parts[0]])
	else:
		d.result = prefix


static func _external(v: Vehicle, d: Dictionary, explicit: String, power: float) -> void:
	var entry: Vector3 = d.entry
	if explicit != "":
		_disable(v, explicit, d, entry, power)
	var flank := "left" if entry.x < 0.0 else "right"
	var edge := Vector3(-1.265 if entry.x < 0.0 else 1.265, 0.7, clampf(entry.z, -2.64, 2.64))
	if entry.distance_to(edge) < 1.25 * power:
		_disable(v, flank, d, edge, power)
	for key in ["gun", "ring"]:
		var pos: Vector3 = v.parts[key]
		if pos.distance_to(entry) < 1.38 * power:
			_disable(v, key, d, pos, power)


static func blast(v: Vehicle, p: Vector3, power: float, shooter: int, when: float) -> Dictionary:
	var d := _frame(v, p)
	_notify(v, shooter, when, (v.pose.origin - p).normalized(), power)
	_external(v, d, "", power)
	_label(d, "Близкий разрыв")
	return d


static func hit_vehicle(v: Vehicle, hit: Dictionary, shell: Dictionary, rng: RandomNumberGenerator, when: float) -> Dictionary:
	var d := _frame(v, hit.p)
	var dir: Vector3 = shell.v.normalized()
	var cosine := clampf(-dir.dot(hit.n), 0.0, 1.0)
	var part: String = hit.part
	if not v.live:
		d.result = "Остов машины"
		return d
	if shell.ammo == 1:
		_notify(v, shell.id, when, dir, 1.8)
		_external(v, d, part, 1.08)
		if hit.local_n.y > 0.90 or (hit.local_n.z > 0.75 and hit.p.y < v.pose.origin.y + 1.55):
			d.through = true
			var burst := v.pose.basis.transposed() * dir * 1.75
			d.end = d.entry + burst
			_interior(v, d, burst, shell.id, rng)
		_scar(v, hit, d.through)
		_label(d, "Разрыв")
		return d
	var energy: float = shell.v.length() / shell.launch * shell.charge
	var front := clampf(-float(hit.local_n.z), 0.0, 1.0)
	var face := 0.36 + 0.105 * v.type + front * (0.29 + 0.095 * v.type)
	if hit.piece == 1:
		face += 0.11
	elif hit.piece == 2 and part == "":
		face += 0.20
	if absf(hit.local_n.y) > 0.92:
		face = 0.245
	if part != "":
		_disable(v, part, d, d.entry)
		face = 0.43
	var excess := energy * cosine - face * rng.randf_range(0.93, 1.06)
	var bounce := cosine < 0.34 or (cosine < 0.61 and excess < -0.11)
	if part == "gun" or (part != "" and absf(hit.local_n.z) > 0.72):
		_notify(v, shell.id, when, dir, 0.35)
		_scar(v, hit, true)
		_label(d, "Повреждение")
		return d
	if bounce or excess < 0.0:
		d.ricochet = bounce
		_notify(v, shell.id, when, dir, 0.26)
		_scar(v, hit, false)
		_label(d, "Рикошет" if bounce else "Броня выдержала")
		return d
	d.through = true
	var depth := clampf(2.75 + excess * 5.75, 2.65, 6.30)
	var local_ray := v.pose.basis.transposed() * dir * depth
	d.end = d.entry + local_ray
	_notify(v, shell.id, when, dir, 1.0)
	_scar(v, hit, true)
	_interior(v, d, local_ray, shell.id, rng)
	_label(d, "Пробитие")
	return d
