extends RefCounted
## Local observation, short memory, route following and decisions. AI sends the
## same driver, gun and repair commands as the player's input layer.

const Vehicle = preload("res://forces/vehicle.gd")
const Flight = preload("res://forces/trajectory.gd")
const Impact = preload("res://forces/impact.gd")

# Local space for the moving hull plus its projecting barrel. Only the wing
# consults its own leader, never the player's target or input commands.
const WING_CLEAR := 5.25
# Half the hull diagonal (3.42 m), plus a margin while stationary.
const PARK_CLEAR := 3.65
const WING_REACH := 44.0


static func _blocked(battle, observer: Vehicle, target: Vehicle, a: Vector3, b: Vector3) -> bool:
	if Flight.cloud_entry(battle.clouds, a, b) < INF or not battle.land.cast(a, b, 1).is_empty():
		return true
	for v: Vehicle in battle.vehicles:
		if v != observer and v != target and v.active and not Impact.contact(v, a, b).is_empty():
			return true
	return false


static func _view(battle, observer: Vehicle, target: Vehicle) -> Vector3:
	var delta := target.p - observer.p
	var distance := delta.length()
	var facing := Vector2(-sin(observer.yaw + observer.turn), -cos(observer.yaw + observer.turn))
	var cone := facing.dot(delta.normalized())
	var reach := 165.0 + 320.0 * clampf(cone + 0.27, 0.0, 1.0)
	if observer.crew[3] < 0:
		reach *= 0.66
	if observer.id == 0 or battle.mode == 3:
		reach += 135.0
	if battle.clock - target.last_shot < 2.9:
		reach += 135.0
	if absf(target.speed) > 3.0:
		reach += 35.0
	if distance > reach:
		return Vector3.INF
	var eye := observer.turret * Vector3(-0.32, 1.005, -0.19)
	var center := target.pose * Vector3(0.0, 1.34, -0.24)
	if not _blocked(battle, observer, target, eye, center):
		return center
	var top := target.turret * Vector3(0.0, 0.55, 0.0)
	if not _blocked(battle, observer, target, eye, top):
		return top
	return Vector3.INF


static func scan(battle, v: Vehicle) -> void:
	if not v.active or not v.live or v.eye_at > battle.clock or v.role == "dummy":
		return
	v.eye_at = battle.clock + (0.105 if v.id == 0 else 0.195) + 0.007 * (v.id % 4)
	var next: Dictionary = {}
	var preferred := -1
	var cost := INF
	for other: Vehicle in battle.vehicles:
		if other.team == v.team or not other.active or (not other.live and v.team == 1):
			continue
		var point := _view(battle, v, other)
		if not point.is_finite():
			continue
		if v.team == 0:
			other.seen = true
			other.last_seen = other.p
			other.age = 0.0
			if not other.live:
				other.wreck_known = true
		if not other.live:
			continue
		next[other.id] = point
		var score := v.p.distance_to(other.p)
		if other.id == v.target:
			score *= 0.62
		if battle.clock - other.last_shot < 3.5:
			score *= 0.84
		if score < cost:
			cost = score
			preferred = other.id
	v.contacts = next
	# A sector can call its reserve. Radio reports give no target coordinates.
	if v.team == 1 and v.wave == battle.stage + 1 and battle.alarm_at < 0.0 and (preferred != -1 or v.last_hit > 0.0):
		battle.alarm_at = battle.clock
	if v.id == 0:
		return
	if preferred != -1:
		if v.target != preferred or battle.clock - v.memory_at > 3.0:
			v.first_contact = battle.clock
			v.adjusted = -1
		v.target = preferred
		v.memory_at = battle.clock
		v.memory = next[preferred]
		v.observation_post = v.p
		v.estimate = battle.vehicles[preferred].velocity
	elif battle.clock - v.memory_at > 7.5:
		v.target = -1


static func _clear_segment(land, a: Vector2, b: Vector2, radius: float) -> bool:
	var steps := maxi(1, ceili(a.distance_to(b) / 2.35))
	for i in range(1, steps + 1):
		if not land.is_free(a.lerp(b, float(i) / steps), radius):
			return false
	return true


static func _replan(battle, v: Vehicle, goal: Vector2) -> void:
	var avoid := PackedVector2Array()
	for other: Vehicle in battle.vehicles:
		if other == v or not other.active:
			continue
		var known := other.team == v.team or (v.team == 0 and other.wreck_known)
		if (not other.live and known) or other.id == v.blocked_by:
			other.append_footprint(avoid)
	v.goal = goal
	v.route_idx = 0
	v.route = battle.land.route(v.p, goal, avoid)
	if v.route.is_empty():
		v.route = PackedVector2Array([goal])
	v.revision = battle.land.rev
	v.plan_at = battle.clock + 1.2 + 0.12 * (v.id % 5)
	v.blocked_by = -1


static func _corner(battle, v: Vehicle) -> Vector2:
	var last := v.route.size() - 1
	var reach := 3.2 + absf(v.speed) * 0.39
	while v.route_idx < last:
		var point := v.route[v.route_idx]
		var d := v.p.distance_to(point)
		var next := v.route[v.route_idx + 1]
		if d > reach:
			# A parallel detour may already have passed a corner. Do not
			# drive back to the old waypoint if the next leg is clear.
			if v.role != "wing" or d > 14.0 or (v.p - point).dot(next - point) <= 0.0:
				break
			if not _room(battle, v, v.p, next):
				break
		# At a known wreck the next leg can cut the corner while the
		# current waypoint still has several metres of clearance.
		if v.role == "wing" and d > 1.6:
			var tight := false
			for other: Vehicle in battle.vehicles:
				if not other.active or other.live or (other.team != v.team and not other.wreck_known):
					continue
				if other.p.distance_squared_to(point) > 6.6 * 6.6:
					continue
				var near := Geometry2D.get_closest_point_to_segment(other.p, v.p, next)
				if near.distance_squared_to(other.p) < 4.6 * 4.6:
					tight = true
					break
			if tight:
				break
		if d > 2.3 and not _clear_segment(battle.land, v.p, v.p.move_toward(next, 8.0), 2.08):
			break
		v.route_idx += 1
	return v.route[v.route_idx]


# If we already have lateral clearance at a wreck, avoid slowing to
# a crawl in the path of a player coming up from behind.
static func _closing(leader: Vehicle, v: Vehicle) -> bool:
	var move := Vector2(leader.velocity.x, leader.velocity.z)
	if move.length_squared() < 4.0 or move.dot(v.p - leader.p) <= 0.0:
		return false
	if move.length_squared() <= v.speed * v.speed:
		return false
	var near := Geometry2D.get_closest_point_to_segment(v.p, leader.p, leader.p + move * 2.4)
	return near.distance_squared_to(v.p) < 7.0 * 7.0


static func _separate(battle, v: Vehicle, aim: Vector2, cmd: Dictionary) -> Vector2:
	var heading := Vector2(-sin(v.yaw), -cos(v.yaw))
	var right := Vector2(-heading.y, heading.x)
	var clearance := 10.0 + absf(v.speed) * 1.06
	var obstacle: Vehicle
	var closest := INF
	var offset := 0.0
	for other: Vehicle in battle.vehicles:
		if other == v or not other.active:
			continue
		var delta := other.p - v.p
		var distance := delta.length()
		if distance > clearance or distance >= closest:
			continue
		var ahead := heading.dot(delta)
		var lateral := right.dot(delta)
		var wreck := v.role == "wing" and not other.live and (other.team == v.team or other.wreck_known)
		if wreck and ahead > 0.0 and absf(lateral) < 8.5:
			var clear := absf(lateral) >= 4.9 and _closing(battle.vehicles[0], v)
			cmd.throttle = minf(cmd.throttle, 0.90 if clear else 0.48)
		# Judge the leader against the planned leg, independent of the yaw
		# part-way through a pivot. Otherwise the two shoulders alternate.
		if v.role == "wing" and other.id == 0:
			var nearest := Geometry2D.get_closest_point_to_segment(other.p, v.p, aim)
			if nearest.distance_to(other.p) >= minf(6.35, distance - 0.35):
				continue
		elif ahead < 0.3 or absf(lateral) > 4.25:
			continue
		# The planner already went around a known wreck. Keep its lane
		# instead of steering through the wreck if the other side is water.
		if wreck and v.blocked_by != other.id:
			var passing := Geometry2D.get_closest_point_to_segment(other.p, v.p, aim)
			if passing.distance_to(other.p) > 3.85:
				continue
		closest = distance
		offset = lateral
		obstacle = other
	if obstacle == null:
		return aim
	if obstacle.live and obstacle.team == v.team and absf(obstacle.speed) > 1.9 and heading.dot(Vector2(obstacle.velocity.x, obstacle.velocity.z)) > 1.0:
		if closest < 8.3:
			cmd.brake = true
		elif v.speed > absf(obstacle.speed):
			cmd.throttle = 0.16
		return aim
	var sign_side := -signf(offset) if absf(offset) > 0.36 else 1.0
	if v.role == "wing" and obstacle.id == 0:
		# Use the requested leg, not the current yaw, to pick a way round.
		var radial := obstacle.p.direction_to(v.p)
		var tangent := Vector2(-radial.y, radial.x)
		var turn := tangent.dot(aim - obstacle.p)
		sign_side = -1.0 if turn < -0.2 else 1.0
		for direction: float in [sign_side, -sign_side]:
			var post := obstacle.p + radial * 7.2 + tangent * (8.0 * direction)
			var start := post if _gun_path(obstacle, v.p, v.p) else v.p
			if not _gun_path(obstacle, start, post) and _room(battle, v, v.p, post):
				cmd.throttle = minf(cmd.throttle, 0.48)
				return post
	var away := obstacle.p + right * 6.9 * sign_side
	if not _clear_segment(battle.land, v.p, away, 2.23):
		away = obstacle.p - right * 6.9 * sign_side
		if v.role == "wing" and not _clear_segment(battle.land, v.p, away, 2.23):
			return aim
	if closest < 7.2:
		cmd.throttle = minf(cmd.throttle, 0.22)
		v.blocked_by = obstacle.id
	return away


static func _gun_path(leader: Vehicle, a: Vector2, b: Vector2, parking: bool = false,
		reach: float = WING_REACH, width: float = WING_CLEAR) -> bool:
	# Avoid parking on the line even during a reload. For a passing
	# manoeuvre only reserve it when there's little time left to brake.
	if not leader.can_fire():
		if leader.loading <= 0.0 or (not parking and leader.loading >= 1.7):
			return false
		if not leader.live or not leader.active or leader.fixing or leader.crew[1] < 0 or leader.stock[leader.ammo] <= 0:
			return false
		if leader.faults.has("breech") or leader.faults.has("gun"):
			return false
	var start := Vector2(leader.gun.origin.x, leader.gun.origin.z)
	var end := Vector2(leader.muzzle.x, leader.muzzle.z) + Vector2(leader.direction.x, leader.direction.z) * reach
	if a == b:
		return a.distance_to(Geometry2D.get_closest_point_to_segment(a, start, end)) < width
	var pair := Geometry2D.get_closest_points_between_segments(a, b, start, end)
	return pair[0].distance_to(pair[1]) < width


static func _room(battle, v: Vehicle, start: Vector2, end: Vector2, radius: float = 2.45) -> bool:
	if not _clear_segment(battle.land, start, end, radius):
		return false
	for other: Vehicle in battle.vehicles:
		if other == v or not other.active:
			continue
		if other.team != v.team and not other.wreck_known and not v.contacts.has(other.id):
			continue
		var closest := Geometry2D.get_closest_point_to_segment(other.p, start, end)
		if end.distance_squared_to(other.p) <= 6.6 * 6.6:
			return false
		if other.id != 0 and closest.distance_squared_to(other.p) < 5.8 * 5.8:
			return false
	return true


# On a long, nearly parallel approach, avoid merging onto the line
# ahead of a player about to finish loading. Keep the same side and
# retain the actual order, including the last few metres to the pin.
static func _long_approach(battle, v: Vehicle, leader: Vehicle, point: Vector2) -> Vector2:
	if not battle.order_at.is_finite() or leader.loading > 2.6:
		return point
	var axis := Vector2(leader.direction.x, leader.direction.z).normalized()
	var side := Vector2(-axis.y, axis.x)
	var here := v.p - leader.p
	var x := here.dot(side)
	var ahead := here.dot(axis)
	if ahead < 52.0 or ahead > 110.0 or absf(x) > 7.0:
		return point
	var leg := point - v.p
	var forward := leg.dot(axis)
	if forward < 8.0 or absf(leg.dot(side)) > forward * 0.36:
		return point
	var hand := -1.0 if x < 0.0 else 1.0
	if hand * side.dot(point - leader.p) > 6.0:
		return point
	if not _gun_path(leader, v.p, v.p + leg.limit_length(16.0), true, 112.0):
		return point
	if not battle.land.cast(leader.gun.origin, v.pose.origin + Vector3.UP * 1.5, 1).is_empty():
		return point
	var approach := v.p + axis * minf(forward, 16.0) + side * (hand * 6.0 - x)
	return approach if _room(battle, v, v.p, approach, 3.05) else point


static func _wing_corner(battle, v: Vehicle, point: Vector2, cmd: Dictionary) -> Vector2:
	var leader: Vehicle = battle.vehicles[0]
	if v.p.distance_squared_to(leader.p) > 52.0 * 52.0:
		point = _long_approach(battle, v, leader, point)
	var look := point
	if battle.order_at.is_finite() and (battle.order_at.distance_to(leader.p) > 50.0 or leader.speed > 1.9):
		look = v.p.move_toward(point, 3.5 + absf(v.speed) * 0.85)
	var approach := 55.0 + maxf(v.speed, 0.0) * 1.5
	if v.p.distance_squared_to(leader.p) > approach * approach or not _gun_path(leader, v.p, look):
		return point
	var axis := Vector2(leader.direction.x, leader.direction.z).normalized()
	var side := Vector2(-axis.y, axis.x)
	var origin := Vector2(leader.gun.origin.x, leader.gun.origin.z)
	var here := v.p - origin
	var there := point - origin
	var x := here.dot(side)
	var across := there.dot(side)
	var along := here.dot(axis)
	var flank := signf(x) if absf(x) > 0.6 else (signf(across) if absf(across) > 0.6 else 1.0)
	# A side sweep can catch a moving hull too late to stop short.
	# If already astride the ray, finish clearing it in the direction
	# of travel. A pivot or a brake here would prolong the obstruction.
	if along > 8.0 and absf(x) < 2.4 and absf(leader.speed) < 0.5:
		var crossing := side.dot(Vector2(v.velocity.x, v.velocity.z))
		if absf(crossing) > 1.0 and across * signf(crossing) > WING_CLEAR:
			return point
	# An offset post on this shoulder can have a tighter margin than
	# a moving hull. Finish that last leg without turning back across it.
	if (along > 7.0 and across * flank >= 4.5 and absf(x) > 3.8 and point == v.goal
			and battle.order_at.is_finite() and point != battle.order_at and point.distance_to(battle.order_at) < 7.35):
		return point
	# Change sides behind the leader. If still abreast, fall back on our
	# present side first. For a route along the ray, take the clear shoulder.
	var back := across * flank < -WING_CLEAR or there.dot(axis) < -5.0
	var depth := minf(along + 20.0, there.dot(axis))
	if along < -7.0 and absf(x) < 6.8:
		back = true
	# If our destination lies beyond the protected segment, finish
	# passing on this shoulder rather than making a U-turn beside the player.
	if along > -4.0 and battle.order_at.is_finite() and axis.dot(battle.order_at - origin) > WING_REACH:
		if along > WING_REACH + 4.0:
			return point
		back = false
		depth = minf(along + 22.0, WING_REACH + 10.0)
	elif back:
		depth = -12.0
		if along < -7.0 and absf(across) > 0.6:
			flank = signf(across)
	elif across * flank >= WING_CLEAR and absf(x) < WING_CLEAR:
		return point
	if back and along > 3.0 and absf(x) < 6.0:
		# Already near the line: get clear before turning past the hull.
		depth = along - 3.0
	for width: float in [9.0, 6.0, 5.0]:
		var corner := origin + axis * depth + side * (flank * width)
		if corner.distance_to(v.p) < 3.5:
			continue
		var near := Geometry2D.get_closest_point_to_segment(leader.p, v.p, corner)
		if near.distance_to(leader.p) < minf(6.35, v.p.distance_to(leader.p) - 0.35):
			continue
		if not _room(battle, v, v.p, corner):
			continue
		cmd.throttle = minf(cmd.throttle, clampf(v.p.distance_to(corner) / 21.0, 0.28, 1.0))
		return corner
	# No free shoulder, e.g. between wrecks. Keep the navigable route.
	return point


# The hull can be parked diagonally across a straight stretch of road.
# Prefer the grid axis only when the terrain actually bounds both sides
# of the same open strip. This works in either direction and on either axis.
static func _deck_axis(land, pos: Vector2, heading: Vector2) -> Vector2:
	var axis := Vector2(signf(heading.x), 0) if absf(heading.x) > absf(heading.y) else Vector2(0, signf(heading.y))
	if axis.dot(heading) < 0.88:
		return Vector2.ZERO
	var side := Vector2(-axis.y, axis.x) * 9.0
	for d: float in [0.0, -14.0, 14.0]:
		var center := pos + axis * d
		if land.is_free(center, 2.45) and not land.is_free(center + side, 2.45) and not land.is_free(center - side, 2.45):
			return axis
	return Vector2.ZERO


# Pass a stationary player using a continuous strip, not a succession of
# point probes. A reachable shoulder can run parallel to a narrow deck.
static func _pass_point(battle, v: Vehicle, dest: Vector2) -> Vector2:
	var leader: Vehicle = battle.vehicles[0]
	if absf(leader.speed) > 0.5 or absf(leader.angular) > 0.1:
		return Vector2.INF
	var relative := v.p - leader.p
	if relative.length_squared() > 96.0 * 96.0:
		return Vector2.INF
	var front := Vector2(-sin(leader.yaw), -cos(leader.yaw))
	var side := Vector2(-front.y, front.x)
	var target: Vector2 = battle.order_at if battle.order_at.is_finite() else dest
	var road := target - leader.p
	var reach := road.dot(front)
	var gun := Vector2(leader.direction.x, leader.direction.z)
	var diagonal := gun.dot(front) < 0.97 or absf(road.dot(side)) > maxf(6.0, absf(reach) * 0.2)
	if diagonal:
		front = _deck_axis(battle.land, leader.p, front)
		if gun.dot(front) < 0.96:
			return Vector2.INF
		side = Vector2(-front.y, front.x)
		reach = road.dot(front)
		if absf(road.dot(side)) > maxf(7.0, absf(reach) * 0.75):
			return Vector2.INF
	if absf(reach) < 8.0:
		return Vector2.INF
	var axis := front * signf(reach)
	var along := relative.dot(axis)
	var x := relative.dot(side)
	if along < (-92.0 if diagonal and reach < 0.0 else -60.0) or along > 7.5 or absf(x) > (18.0 if diagonal else 11.0):
		return Vector2.INF
	# Once past the leader and back on a planned route, a sweep of the
	# turret must not pull us back into a parallel lane for a few ticks.
	if along > 0.0 and not v.route.is_empty():
		return Vector2.INF
	var post := side.dot(dest - leader.p)
	var flank := signf(x) if absf(x) > 0.5 else (1.0 if post >= 0.0 else -1.0)
	# If only the far shoulder has room at the pin, cross behind
	# the parked player while there is still space to turn.
	if along < -7.0 and reach > 0.0 and reach < WING_REACH and absf(post) >= 4.0 and dest != target:
		flank = signf(post)
	if diagonal and along < -7.0 and reach > 0.0:
		if reach <= WING_REACH:
			flank = signf(post) if absf(post) > 1.0 else flank
		elif absf(gun.dot(side)) > 0.04:
			flank = -signf(gun.dot(side))
	if diagonal and reach < 0.0 and along < -WING_REACH and absf(gun.dot(side)) > 0.04:
		flank = -signf(gun.dot(side))
	var start := clampf(along, -45.0, -8.0)
	var end := minf(absf(reach), 32.0)
	for hand: float in [flank, -flank]:
		for width: float in [8.0, 7.0, 6.0, 5.25, 4.6]:
			var lane := leader.p + side * hand * width
			if not _room(battle, v, lane + axis * start, lane + axis * end, 2.45 if diagonal and width < 5.0 else 3.05):
				continue
			if along > -6.0 and x * hand < -1.5:
				continue
			var progress := minf(end, along + 18.0)
			if x * hand < minf(4.6, width - 0.7) and along < -3.0:
				progress = minf(-7.2, progress)
			elif diagonal and absf(progress) < 7.2:
				progress = 7.2
			if diagonal and reach < 0.0 and along < -10.0 and x * hand > 3.5:
				# Align the hull before the narrowest part. A long look
				# ahead here lets a turning vehicle coast into the player.
				var approach := leader.p + side * hand * (width + 1.1) + axis * minf(-8.0, along + 15.0)
				if _room(battle, v, v.p, approach):
					return approach
			var next := lane + axis * progress
			# If already parallel just outside the strip, allow a small
			# inward correction without switching to the opposite lane.
			var inward := x * hand - width
			var aligned := diagonal and inward > 0.0 and inward < 0.9
			if _room(battle, v, v.p, next, 2.1 if aligned else 2.45):
				return next
	# A blocked corridor is a reason to wait behind the player, never
	# to push into the hull. Retry on each decision and retain the order.
	if along < -4.0 and along > -19.0 and absf(x) < 6.0:
		for offset: float in [-8.0, -5.4, 5.4, 8.0]:
			var lane := leader.p + side * offset
			if _room(battle, v, lane - axis * 7.5, lane + axis * 7.5):
				return Vector2.INF
		return v.p
	return Vector2.INF


# For a short return on our current track we can clear the player's
# route sooner in reverse than by turning across it. Check the entire leg.
static func _short_reverse(battle, v: Vehicle, dest: Vector2, cmd: Dictionary) -> bool:
	if not dest.is_finite() or not battle.order_at.is_finite() or dest.distance_squared_to(v.p) > 18.0 * 18.0:
		return false
	var leader: Vehicle = battle.vehicles[0]
	if leader.p.distance_squared_to(v.p) > 30.0 * 30.0:
		return false
	# Beside a stopped leader, back into the order radius without a
	# half turn. Keep the nose pointing forward whenever there is room.
	var park: bool = dest != battle.order_at
	if park:
		var forward := Vector2(-sin(leader.yaw), -cos(leader.yaw))
		if (absf(leader.speed) > 0.5 or absf(leader.angular) > 0.1
				or forward.dot(dest - leader.p) > 0.0 or dest.distance_to(battle.order_at) >= 7.35):
			return false
	elif absf(leader.speed) < 1.5 and v.speed >= 0.0:
		return false
	var rear := Vector2(sin(v.yaw), cos(v.yaw))
	var delta := dest - v.p
	if rear.dot(delta.normalized()) < 0.92 or _gun_path(leader, v.p, dest):
		return false
	var nearest := Geometry2D.get_closest_point_to_segment(leader.p, v.p, dest)
	if nearest.distance_to(leader.p) < 7.0 or not _room(battle, v, v.p, dest, 3.05):
		return false
	v.goal = dest
	v.route.clear()
	v.route_idx = 0
	cmd.throttle = -clampf(delta.length() / 5.0, 0.3, 1.0)
	cmd.brake = delta.length() < (0.5 if park else 1.5)
	cmd.steer = clampf(-2.0 * rear.angle_to(delta) - 0.30 * v.angular, -0.7, 0.7)
	return true


static func _drive(battle, v: Vehicle, dest: Vector2, stop_radius: float, cmd: Dictionary) -> void:
	if v.reverse_until > battle.clock:
		cmd.throttle = -0.84
		cmd.steer = v.reverse_steer
		return
	if v.role == "wing" and _short_reverse(battle, v, dest, cmd):
		return
	if not dest.is_finite() or dest.distance_to(v.p) < stop_radius:
		cmd.brake = true
		v.blocked = 0.0
		return
	var point := _pass_point(battle, v, dest) if v.role == "wing" else Vector2.INF
	var passing := point.is_finite()
	if passing:
		v.route.clear()
		v.route_idx = 0
		v.goal = dest
		if point == v.p:
			cmd.brake = true
			v.blocked = 0.0
			v.drive_mode = "Жду прохода"
			return
	else:
		var tolerance := 8.0
		if v.role == "wing" and battle.order_at.is_finite() and dest.distance_to(battle.order_at) < 8.0:
			tolerance = 1.0
		var needs_plan: bool = v.route.is_empty() or v.revision != battle.land.rev or v.goal.distance_to(dest) > tolerance
		if v.route.is_empty() or (needs_plan and v.plan_at <= battle.clock):
			_replan(battle, v, dest)
		point = _corner(battle, v)
		if v.role == "wing" and v.route_idx == v.route.size() - 1 and point != dest and v.p.distance_to(dest) < 18.0 and _room(battle, v, v.p, dest):
			point = dest
		if point.distance_to(v.p) < minf(2.8, stop_radius) and v.route_idx == v.route.size() - 1:
			if v.goal.distance_to(dest) > 2.0 or point.distance_to(dest) > 8.0:
				point = dest
			else:
				cmd.brake = true
				return
	var dist := v.p.distance_to(dest)
	cmd.throttle = clampf((dist - stop_radius + 3.0) / 18.0, 0.25, 1.0)
	if passing:
		cmd.throttle = minf(cmd.throttle, clampf(v.p.distance_to(point) / 24.0, 0.24, 0.66))
	else:
		if v.role == "wing":
			point = _wing_corner(battle, v, point, cmd)
		point = _separate(battle, v, point, cmd)
	var to := point - v.p
	var angle := wrapf(atan2(-to.x, -to.y) - v.yaw, -PI, PI)
	cmd.steer = clampf(2.0 * angle - 0.30 * v.angular, -1.0, 1.0)
	if (passing and absf(angle) > 0.8) or (v.role == "wing" and v.p.distance_to(battle.vehicles[0].p) < 10.0 and absf(angle) > 0.55):
		cmd.throttle = 0.0
		cmd.brake = v.speed > 1.6
	elif absf(angle) > 1.13:
		cmd.throttle = 0.0
		# Near a bank, an in-place pivot can sweep the rear support
		# circle off the deck. Roll into the open side during the turn.
		if v.role == "wing" and absf(v.speed) < 2.0 and not passing:
			var nose := Vector2(-sin(v.yaw), -cos(v.yaw))
			var inside := nose.rotated(-signf(angle) * PI * 0.5)
			if not battle.land.is_free(v.p - inside * 1.62, 1.57):
				var sweep := v.p + nose * 2.2 + inside * 1.6
				if _room(battle, v, v.p, sweep) and not _gun_path(battle.vehicles[0], v.p, sweep):
					cmd.throttle = 0.2
	elif absf(angle) > 0.50:
		cmd.throttle = minf(cmd.throttle, 0.41)
	if v.role == "wing" and v.speed > 2.0:
		var grip := clampf(battle.land.traction(v.p), 0.36, 1.1)
		var braking := v.speed * v.speed / (17.6 * grip) + v.speed * 0.13
		if dist < braking + stop_radius * 0.75 or (absf(angle) > 1.05 and battle.order_at.is_finite()):
			cmd.brake = true
	if v.route_idx < v.route.size() - 1:
		var next := v.route[v.route_idx + 1]
		var corner := to.normalized().dot((next - point).normalized())
		if corner < 0.75 and to.length() < 12.0:
			cmd.throttle = minf(cmd.throttle, 0.38)
	# Recovery backs away under power, finds a free shoulder and requests a new route.
	if not cmd.brake and cmd.throttle > 0.16 and absf(v.speed) < 0.78 and not v.immobilized() and v.crew[0] >= 0:
		v.blocked += 0.123
	else:
		v.blocked = maxf(0.0, v.blocked - 0.10)
	if v.blocked > 1.7:
		var forward := Vector2(-sin(v.yaw), -cos(v.yaw))
		var right := Vector2(-forward.y, forward.x)
		var probe := v.p - forward * 4.3 + right * 2.8 * v.lane
		v.reverse_steer = v.lane * (0.64 if battle.land.is_free(probe, 2.15) else -0.64)
		v.reverse_until = battle.clock + 2.05
		v.lane *= -1.0
		v.blocked = 0.0
		v.route.clear()


static func _wing_goal(battle, v: Vehicle) -> Vector2:
	var leader: Vehicle = battle.vehicles[0]
	if battle.order_at.is_finite():
		var pin: Vector2 = battle.order_at
		v.drive_mode = "Выполняю приказ"
		var distance := pin.distance_to(leader.p)
		var occupied := distance < 6.8
		var guarded := _gun_path(leader, pin, pin, true)
		var arrived := v.p.distance_to(pin) < (8.0 if occupied or guarded else 7.0) and absf(v.speed) < 0.40
		# A stopped, aligned hull can let the player drive through a
		# narrower gap than a pivoting one. Keep the order and hold still
		# until the player has passed instead of swinging the nose across.
		var forward := Vector2(-sin(leader.yaw), -cos(leader.yaw))
		if arrived and (occupied or _closing(leader, v)) and leader.speed > 1.9 and absf(leader.angular) < 0.06:
			var lane := Vector2(-forward.y, forward.x)
			var own := Vector2(-sin(v.yaw), -cos(v.yaw))
			var gun := Vector2(leader.direction.x, leader.direction.z)
			var width := 1.58 + 1.58 * absf(own.dot(forward)) + 3.03 * absf(own.dot(lane))
			if (gun.dot(forward) > 0.99 and absf(gun.dot(lane)) < 0.035 and absf(v.angular) < 0.06
					and absf(lane.dot(v.p - leader.p)) > width + 0.65):
				v.drive_mode = "На позиции"
				return v.p
		# When a repair finishes in contact, first regain clearance.
		# A pin under the leader can be served from either shoulder.
		if occupied and v.p.distance_to(leader.p) < 6.6:
			arrived = false
		# Near a pin the leader can catch us while our hull is slowing.
		# Use the near edge of the order on our current side of its path.
		if not occupied and v.p.distance_to(pin) < 10.0 and _closing(leader, v):
			var travel := Vector2(leader.velocity.x, leader.velocity.z).normalized()
			var side := Vector2(-travel.y, travel.x)
			var offset := side.dot(pin - leader.p)
			var here := side.dot(v.p - leader.p)
			if travel.dot(pin - leader.p) > 0.0 and absf(offset) < 5.8 and absf(here) > 0.5:
				var post := pin + side * (signf(here) * 6.0 - offset)
				if post.distance_to(pin) < 7.35 and not _gun_path(leader, post, post, true) and _room(battle, v, v.p, post):
					return post
		# A nearby order abreast of a stopped player has room on its
		# rear edge. Use that margin before the player sweeps to the side.
		var at := forward.dot(pin - leader.p)
		# Even if braking comes up short, leave room for the whole
		# stationary footprint when the turret sweeps to either side.
		var tolerance := 0.7
		var setback := PARK_CLEAR + tolerance
		if (absf(leader.speed) < 0.5 and absf(leader.angular) < 0.1
				and at > -setback and at < WING_CLEAR and distance > 10.0 and distance < 30.0):
			var rear := pin - forward * minf(6.8, at + setback)
			# Use the stationary footprint here. Applying the driving
			# margin to an already safe post makes the wing switch sides
			# across the gun each time the turret turns.
			if arrived and forward.dot(v.p - rear) < tolerance and not _gun_path(leader, v.p, v.p, true, WING_REACH, PARK_CLEAR):
				v.drive_mode = "На позиции"
				return v.p
			if not _gun_path(leader, rear, rear, true) and _room(battle, v, v.p, rear):
				return rear
		if arrived and not _gun_path(leader, v.p, v.p, true):
			v.drive_mode = "На позиции"
			return v.p
		if guarded or occupied:
			# Follow through the open gap before choosing a lateral
			# parking point beyond a departing leader.
			if leader.speed > 1.9 and forward.dot(v.p - leader.p) < -10.0:
				return pin
			var axis := Vector2(leader.direction.x, leader.direction.z).normalized()
			var normal := Vector2(-axis.y, axis.x)
			var origin := Vector2(leader.gun.origin.x, leader.gun.origin.z)
			var offset := normal.dot(pin - (leader.p if occupied else origin))
			var sign_side := -1.0 if normal.dot(v.p - origin) < 0.0 else 1.0
			var passing := axis.dot(v.p - leader.p) < 0.0 and axis.dot(pin - leader.p) > 0.0
			for margin: float in ([7.2] if occupied else [7.2, 6.0, 5.4, 4.6]):
				var width := margin if occupied else minf(margin, 6.0)
				for direction: float in [sign_side, -sign_side]:
					var post := pin + normal * (direction * width - offset)
					if passing and not battle.land.is_free(leader.p + normal * direction * margin, 2.45):
						continue
					# Leave a sweep for the nose during a future recall.
					if not occupied and not battle.land.is_free(post + normal * direction * 1.62, 1.57):
						continue
					if post.distance_to(pin) < 7.35 and _room(battle, v, pin, post):
						if arrived and v.p.distance_to(post) < 0.6:
							v.drive_mode = "На позиции"
							return v.p
						return post
		if arrived:
			v.drive_mode = "На позиции"
		# When passing the leader on a long order, leave a lane for the
		# moving player even while reloading. Don't rejoin halfway through.
		if pin.distance_to(leader.p) > 50.0 and v.p.distance_to(leader.p) < 44.0:
			var road := leader.p.direction_to(pin)
			var side := Vector2(-road.y, road.x)
			var offset := side.dot(v.p - leader.p)
			var ahead := road.dot(v.p - leader.p)
			if absf(offset) < 18.0 and ahead > -19.0 and ahead < 30.0:
				var direct := Vector2(cos(leader.yaw), -sin(leader.yaw)).dot(pin - leader.p)
				if absf(direct) > 9.0 and ahead < -7.0:
					offset = direct
				var pass_at := leader.p + road * 46.0 + side * (12.0 if offset >= 0.0 else -12.0)
				if _room(battle, v, v.p, pass_at):
					return pass_at
		return pin
	var heading := Vector2(-sin(leader.yaw), -cos(leader.yaw))
	var right := Vector2(-heading.y, heading.x)
	var spacing := 10.0 if absf(leader.p.y) > 65.0 else 3.25
	var flank := -1.0 if battle.mode == 2 else 1.0
	var trail := 11.0 - clampf(leader.speed * 0.60, 0.0, 7.5)
	if spacing < 5.0:
		trail = maxf(trail, 10.0)
	var point := leader.p + right * spacing * flank - heading * trail
	var other := leader.p - right * spacing * flank - heading * trail
	var same_lane := right.dot(v.p - leader.p) * flank < -3.0
	if same_lane or not battle.land.is_free(point, 2.25) or _gun_path(leader, v.p, point):
		if battle.land.is_free(other, 2.25) and not _gun_path(leader, other, other):
			if not _gun_path(leader, v.p, other) or _gun_path(leader, point, point) or not battle.land.is_free(point, 2.25):
				point = other
	if not battle.land.is_free(point, 2.25):
		point = leader.p - heading * 13.0
	v.drive_mode = "Прикрываю"
	return point


static func _post(battle, v: Vehicle) -> Vector2:
	if v.role == "wing":
		return _wing_goal(battle, v)
	if v.role == "assault":
		v.drive_mode = "Штурм площади"
		var sector: Vector2 = (v.spawn - battle.objective).normalized() * 25.5
		return battle.objective + sector + Vector2(v.lane * 3.2, 0.0)
	var sector: int = clampi(v.wave - 1, 0, battle.goals.size() - 1)
	var base: Vector2 = battle.goals[sector]
	if (battle.contested or battle.capture > 0.0) and sector == battle.stage:
		v.drive_mode = "Контратака"
		var flank := signf(v.spawn.x - base.x)
		var offset := Vector2(flank * 0.70, -0.29) if v.role != "screen" else Vector2(0.0, -0.68)
		var post: Vector2 = base + offset * battle.radius
		if battle.land.is_free(post, 2.85):
			return post
		return base + offset * 11.5
	if v.role == "screen":
		v.drive_mode = "Дозор"
		var phase: int = int((battle.clock + 8.0 * v.id) / 28.0) % 3
		if phase == 1:
			return base + Vector2(13.0 * v.lane, 13.0)
		if phase == 2:
			return base + Vector2(-23.0 * v.lane, -8.0)
	elif v.role == "reserve":
		var mobilized: bool = battle.alarm_at >= 0.0 and battle.clock - battle.alarm_at > 4.2
		if v.memory_at > 0.0 or (sector == battle.stage and (mobilized or battle.clock - battle.stage_at > 23.0)):
			v.drive_mode = "Резерв"
			return base + Vector2(18.0 * v.lane, -12.0)
	v.drive_mode = "Засада"
	return v.spawn


static func _firing_position(battle, v: Vehicle, threat: Vector2) -> Vector2:
	# Prefer a clear gun line with the lower hull behind cover. Check once per
	# reload, never aim using a position the crew has not observed.
	var forward := v.p.direction_to(threat)
	var side := Vector2(-forward.y, forward.x) * v.lane
	var best := Vector2.INF
	var value := -INF
	for offset: Vector2 in [Vector2(12,12), Vector2(-13,9), Vector2(8,17), Vector2(-8,17)]:
		var candidate := v.p + side * offset.x + forward * offset.y
		if v.role == "wing":
			if _gun_path(battle.vehicles[0], v.p, candidate) or candidate.distance_to(battle.vehicles[0].p) > 21.0:
				continue
		if not _clear_segment(battle.land, v.p, candidate, 2.36):
			continue
		var crowded := false
		for other: Vehicle in battle.vehicles:
			if other == v or not other.active:
				continue
			if Geometry2D.get_closest_point_to_segment(other.p, v.p, candidate).distance_squared_to(other.p) < 35.0:
				crowded = true
				break
		if crowded:
			continue
		var foot := Vector3(candidate.x, battle.land.height(candidate), candidate.y)
		if not battle.land.cast(foot + Vector3.UP*2.2, v.memory, 1).is_empty():
			continue
		var score := 0.25 if offset.x > 0.0 else 0.0
		if not battle.land.cast(foot + Vector3.UP*1.1, v.memory, 1).is_empty():
			score += 3.0
		if battle.land.wet(candidate):
			score -= 1.0
		score -= absf(foot.y - v.pose.origin.y) * 0.15
		if score > value:
			value = score
			best = candidate
	return best


static func _maneuver(battle, v: Vehicle, goal: Vector2) -> Vector2:
	if v.role == "assault":
		return goal
	if v.role != "wing" and (battle.contested or battle.capture > 0.0) and v.wave == battle.stage + 1:
		if v.p.distance_to(battle.objective) < battle.radius - 2.0 and v.contacts.has(v.target):
			return v.p
		return goal
	if v.role == "wing":
		var leader: Vehicle = battle.vehicles[0]
		if battle.order_at.is_finite() or goal.distance_to(v.p) > 21.0 or absf(leader.speed) > 4.0 or _gun_path(leader, v.p, v.p):
			return goal
		if v.sidestep_until > battle.clock and _gun_path(leader, v.p, v.sidestep):
			v.sidestep_until = 0.0
	if v.role == "reserve" and v.wave == battle.stage + 1 and v.p.distance_to(goal) > 29.0:
		return goal
	if v.sidestep_until > battle.clock:
		return v.sidestep
	var threat := Vector2(v.memory.x, v.memory.z)
	var engaged: bool = v.target >= 0 and v.contacts.has(v.target)
	if not engaged and v.target >= 0 and battle.clock - v.memory_at > 1.8 and v.role != "wing":
		var distance := clampf(v.observation_post.distance_to(threat) - 25.0, 0.0, 21.0)
		var probe := v.observation_post.move_toward(threat, distance)
		if battle.land.is_free(probe, 2.4):
			return probe
	if not engaged:
		return goal
	if battle.clock - v.last_shot < 0.65 and v.p.distance_to(threat) > 48.0 and (v.shot_count + v.id) % 2 == 0 and v.last_move_check != v.shot_count:
		v.last_move_check = v.shot_count
		var place := _firing_position(battle, v, threat)
		if place.is_finite():
			v.sidestep = place
			v.sidestep_until = battle.clock + 3.65
			v.lane *= -1.0
			v.drive_mode = "Меняю позицию"
			return place
	return v.p


static func _face_threat(battle, v: Vehicle, cmd: Dictionary) -> void:
	if not v.contacts.has(v.target) or v.reverse_until > battle.clock:
		return
	var offset := Vector2(v.memory.x, v.memory.z) - v.p
	var error := wrapf(atan2(-offset.x, -offset.y) - v.yaw, -PI, PI)
	if cmd.brake and absf(v.speed) < 0.6 and absf(error) > 0.32 and v.loading > 0.9:
		cmd.brake = false
		cmd.throttle = 0.0
		cmd.steer = clampf(0.72 * error, -0.42, 0.42)
	if offset.length() >= 13.5 or v.role == "wing":
		return
	# At barrel length stop closing first, then back out looking at the threat.
	var reverse := absf(error) < PI * 0.60
	var retreat := Vector2(sin(v.yaw), cos(v.yaw)) * (1.0 if reverse else -1.0)
	var behind := v.p + retreat * 5.6
	cmd.brake = true
	if not _clear_segment(battle.land, v.p, behind, 2.4):
		return
	for other: Vehicle in battle.vehicles:
		if other != v and other.active and behind.distance_squared_to(other.p) < 39.0:
			return
	cmd.brake = false
	if reverse:
		v.reverse_until = battle.clock + 1.7
		v.reverse_steer = clampf(error * 0.45, -0.35, 0.35)
		cmd.throttle = -0.70
	else:
		cmd.throttle = 0.45
		cmd.steer = -signf(error) * 0.25


static func _in_the_way(battle, v: Vehicle) -> bool:
	if v.role != "wing":
		return false
	var leader: Vehicle = battle.vehicles[0]
	# Leave time to clear the approaching leader near a stopping point.
	if battle.order_at.is_finite() and v.p.distance_to(battle.order_at) < 10.0 and _closing(leader, v):
		return true
	var roll := Vector2(v.velocity.x, v.velocity.z) * (absf(v.speed) / 17.6)
	var closing := Vector2(leader.velocity.x, leader.velocity.z) * 0.8
	return _gun_path(leader, v.p, v.p + roll - closing)


static func _aim(battle, v: Vehicle, cmd: Dictionary) -> void:
	var now: float = battle.clock
	if v.target < 0:
		if v.panic_until > now:
			cmd.yaw = v.impact_yaw
		elif cmd.throttle > 0.10:
			cmd.yaw = v.yaw
		else:
			cmd.yaw = v.initial_yaw + 0.63 * sin(now * 0.20 + v.id * 1.7)
		cmd.pitch = 0.023
		return
	var visible := v.contacts.has(v.target)
	var d := v.pose.origin.distance_to(v.memory)
	var difficulty: int = battle.difficulty
	var ally := v.team == 0
	var reaction: float = 2.05 if ally else [4.40, 3.30, 2.30][difficulty]
	var error: float = 0.0037 if ally else [0.0066, 0.0049, 0.0031][difficulty]
	if v.adjusted != v.shot_count:
		var first := v.adjusted < 0
		var correction := (1.28 if first else 0.88) * (0.31 + d * error)
		var rng: RandomNumberGenerator = battle.rng
		var lateral := Vector3(clampf(rng.randfn(), -1.85, 1.85), 0.0, clampf(rng.randfn(), -1.85, 1.85))
		v.bias = (lateral + Vector3.UP * clampf(rng.randfn(0.0, 0.54), -1.3, 1.3)) * correction
		v.adjusted = v.shot_count
	var age := clampf(now - v.memory_at, 0.0, 1.5)
	var estimated := v.memory + v.estimate * age + v.bias
	var fraction := 0.86 if ally else 0.57 + 0.15 * difficulty
	var aim := Flight.solution(v, estimated, v.estimate * fraction)
	if not aim.in_range and d < 32.0:
		var close_aim := v.memory
		close_aim.y = minf(v.gun.origin.y, v.memory.y + 0.8)
		aim = Flight.solution(v, close_aim, v.estimate * fraction)
	cmd.yaw = aim.yaw
	cmd.pitch = aim.pitch
	var readied := now >= maxf(v.guard_until, v.first_contact + reaction)
	var interval: float = 0.45 if ally else [2.35, 1.00, 0.20][difficulty]
	if not visible or not aim.in_range or not readied or now - v.last_shot < v.cycle + interval or not v.can_fire():
		return
	if absf(v.speed) > 4.8 and d > 57.0:
		if ally and absf(battle.vehicles[0].speed) > 3.5 and v.p.distance_to(battle.vehicles[0].p) > 35.0:
			return
		if _in_the_way(battle, v):
			return
		if now >= v.halt_until:
			v.halt_until = now + 1.5
		cmd.brake = true
		return
	if v.direction.dot(aim.dir) < 0.999967:
		return
	cmd.trigger = true


static func _practice(battle, v: Vehicle) -> Dictionary:
	var cmd := {"yaw": v.initial_yaw, "pitch": 0.025, "throttle": 0.0, "steer": 0.0, "brake": true}
	if v.spawn.y > 160.0:
		if v.p.x > 420.0:
			v.lane = -1.0
		elif v.p.x < 280.0:
			v.lane = 1.0
		cmd.throttle = 0.40 if v.lane > 0.0 else -0.92
		cmd.steer = clampf(wrapf(-PI * 0.5 - v.yaw, -PI, PI) * 2.5, -1.0, 1.0)
		cmd.brake = false
	if not v.faults.is_empty() and not v.fixing and v.blaze <= 0.0 and battle.clock > v.repair_after:
		cmd.repair = true
	return cmd


static func decide(battle, v: Vehicle) -> Dictionary:
	if battle.clock < v.mind_at:
		return v.decision
	v.mind_at = battle.clock + 0.113 + 0.004 * (v.id % 4)
	var cmd := {"throttle": 0.0, "steer": 0.0, "brake": false, "trigger": false}
	if v.role == "dummy":
		cmd = _practice(battle, v)
	else:
		if v.blaze > 0.0 and v.bottles > 0 and battle.clock - v.last_hit > 1.45:
			cmd.extinguish = true
		if not v.faults.is_empty() and v.blaze <= 0.0 and not v.fixing and battle.clock > v.repair_after:
			var essential := v.immobilized() or v.faults.has("gun") or v.faults.has("ring") or v.faults.has("breech")
			if essential or v.target < 0:
				cmd.repair = true
				if v.panic_until > battle.clock and v.smoke > 0 and v.smoke_wait <= 0.0:
					cmd.smoke = true
		if v.fixing or cmd.has("repair"):
			cmd.brake = true
			v.drive_mode = "Ремонт"
		elif v.halt_until > battle.clock and not _in_the_way(battle, v):
			cmd.brake = true
			v.drive_mode = "Короткая остановка"
		else:
			var goal := _maneuver(battle, v, _post(battle, v))
			var radius := 5.5 if v.role == "wing" else 4.0
			if v.role == "wing":
				if (battle.order_at.is_finite() and goal != battle.order_at) or _gun_path(battle.vehicles[0], v.p, v.p):
					radius = 0.6
			_drive(battle, v, goal, radius, cmd)
			_face_threat(battle, v, cmd)
		_aim(battle, v, cmd)
		if v.ammo == 1 and v.shot_count > 0 and v.stock[0] > 0:
			cmd.ammo = 0
	v.decision = cmd
	return cmd


static func safe_to_fire(battle, v: Vehicle) -> bool:
	if not v.contacts.has(v.target) or v.target < 0:
		return false
	var target: Vehicle = battle.vehicles[v.target]
	if not target.live:
		return false
	# Check yet again at trigger time. Moving allies and newly laid smoke have priority.
	if _blocked(battle, v, target, v.gun.origin, v.memory):
		return false
	var span := v.gun.origin.distance_to(v.memory)
	for friend: Vehicle in battle.vehicles:
		if not friend.active or friend == v or friend.team != v.team:
			continue
		if not Impact.contact(friend, v.gun.origin, v.muzzle).is_empty():
			return false
		var delta := friend.pose.origin + Vector3.UP * 1.46 - v.gun.origin
		var along := clampf(delta.dot(v.direction), 0.0, span)
		var delay := maxf(0.0, along - v.gun_length()) / Flight.speed(v)
		var intercept := v.direction * along + v.velocity * delay * 0.82 + Flight.FALL * (0.5 * delay * delay)
		if intercept.distance_squared_to(delta + friend.velocity * delay) < 16.0:
			return false
	var intended := Vector3(-sin(v.decision.yaw) * cos(v.decision.pitch), sin(v.decision.pitch), -cos(v.decision.yaw) * cos(v.decision.pitch))
	return intended.dot(v.direction) > 0.99994
