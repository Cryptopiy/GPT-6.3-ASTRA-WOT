extends SceneTree
## Navigation without enemies. Use the valley if available. "valley" requires
## the actual resource, "synthetic" explicitly selects the asset-free fixture.
const Game = preload("res://forces/battle.gd")
const Vehicle = preload("res://forces/vehicle.gd")
const Valley = preload("res://valley/land.gd")

const PATHS := [
	[Vector2(10,262), Vector2(0,-66)],
	[Vector2(-318,260), Vector2(-330,-225)],
	[Vector2(350,300), Vector2(330,-215)],
	[Vector2(-330,-225), Vector2(0,-215)],
	[Vector2(0,-215), Vector2(330,-215)],
	[Vector2(354,-217), Vector2(-330,-225)],
	[Vector2(-242,225), Vector2(0,-215)],
	[Vector2(121,-116), Vector2(-116,191)],
	[Vector2(0,260), Vector2(0,-56), Vector2(0, 1)],
	[Vector2(0,260), Vector2(0,-56), Vector2(-3.1,-16)],
	[Vector2(0,-215), Vector2(0,150), Vector2(3.1,18)],
	[Vector2(0,260), Vector2(0,-56), Vector2(0,-36)],
	[Vector2(0,260), Vector2(0,-56), Vector2(-3.1,16), Vector2(3.1,-16)],
	[Vector2(0,-215), Vector2(0,150), Vector2(-3.1,16), Vector2(3.1,-16)]
]


# Count the actual solver calls, not a proximity flag from the steering AI.
# These isolated fixtures have only the player, the wing and static wrecks.
class TestWing extends Vehicle:
	var solver_calls := 0

	func settle_after_contact(land, offset: Vector2) -> void:
		solver_calls += 1
		super.settle_after_contact(land, offset)


## Only test data. Exercise the production A*, route smoothing, collision
## resolution and casts on a strip with two wet gaps and one narrow deck.
## No river.bin is generated and the game's world is never modified.
class TestRiver extends Valley:
	func _init() -> void:
		_cells.resize(CELLS * CELLS)
		_fixed.resize(CELLS * CELLS)
		_breakable.resize(CELLS * CELLS)
		_maxima.resize(CELLS * CELLS)
		_maxima.fill(DECK)
		_left.resize(SIZE)
		_right.resize(SIZE)
		for i in SIZE:
			var x := i - SPAN
			var gap := absi(x) <= 8 or absi(x + 345) <= 15 or absi(x - 350) <= 13
			_left[i] = 28.0 if gap else -28.0
			_right[i] = -_left[i]
		_cost.resize(NAV * NAV)
		for j in NAV:
			for i in NAV:
				var p := Vector2(i * PITCH - LIMIT, j * PITCH - LIMIT)
				_cost[i + j * NAV] = 1.0 if is_free(p, 2.9) else 0.0

	func height(p: Vector2) -> float:
		return DECK - (DECK + 0.3) * smoothstep(10.0, 32.0, absf(p.x)) * (1.0 - smoothstep(16.0, 54.0, absf(p.y)))

	func traction(p: Vector2) -> float:
		return 0.58 if wet(p) else 1.0


static func test_field(options: PackedStringArray) -> Valley:
	var available := FileAccess.file_exists("res://valley/river.bin")
	if "valley" in options and (not available or "synthetic" in options):
		printerr("Requested valley requires valley/river.bin and excludes synthetic.")
		return null
	if "synthetic" in options or not available:
		print("FIELD synthetic (TestRiver, no scenery, NOT valley/river.bin)")
		return TestRiver.new()
	print("FIELD valley/river.bin")
	return Valley.new()


# SAT gap along the best separating axis of the actual rotated hulls.
# blocked_by is unsuitable here: the driver also sets it before contact.
static func _gap(a: Vehicle, b: Vehicle) -> float:
	var az := Vector2(-sin(a.yaw), -cos(a.yaw))
	var bz := Vector2(-sin(b.yaw), -cos(b.yaw))
	var ax := Vector2(-az.y, az.x)
	var bx := Vector2(-bz.y, bz.x)
	var best := -INF
	for axis: Vector2 in [ax, az, bx, bz]:
		var ra := 1.58 * absf(ax.dot(axis)) + 3.03 * absf(az.dot(axis))
		var rb := 1.58 * absf(bx.dot(axis)) + 3.03 * absf(bz.dot(axis))
		best = maxf(best, absf((a.p - b.p).dot(axis)) - ra - rb)
	return best


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var field := test_field(args)
	var runs := 0
	if field == null:
		print("ESCORT runs=",runs," failures=1 touched=0")
		quit(2)
		return
	var indices: Array[int] = []
	for arg in args:
		if arg.is_valid_int():
			if int(arg) < 0 or int(arg) >= PATHS.size():
				printerr("Unknown route ", arg)
				print("ESCORT runs=",runs," failures=1 touched=0")
				quit(2)
				return
			indices.append(int(arg))
		elif arg not in ["--qa", "detail", "all", "valley", "synthetic"]:
			printerr("Unknown option ", arg)
			print("ESCORT runs=",runs," failures=1 touched=0")
			quit(2)
			return
	var errors := 0
	var touched := 0
	for idx in PATHS.size():
		if not indices.is_empty() and not idx in indices and not "all" in args:
			continue
		runs += 1
		field.reset()
		var task: Array = PATHS[idx]
		var source: Vector2 = field.resolve(task[0], 3.35)
		var target: Vector2 = field.resolve(task[1], 3.35)
		var b := Game.new(field, 0, 0)
		b.vehicles.clear()
		var heading := source.direction_to(target)
		var yaw := atan2(-heading.x, -heading.y)
		b.vehicles.append(Vehicle.new(0,0,0,field.resolve(source - heading * 14.0, 3.35),yaw,"player",1))
		var v := TestWing.new(1,0,0,source,yaw,"wing",1)
		b.vehicles.append(v)
		for j in range(2, task.size()):
			var angle := 0.0 if task.size() == 3 else (0.58 if j == 2 else -0.65)
			var wreck := Vehicle.new(j,1,0,task[j],angle,"player",1)
			wreck.live = false
			b.vehicles.append(wreck)
		for vehicle in b.vehicles:
			vehicle.ground(field,true)
			vehicle.articulate()
		b.order(target)
		var traveled := 0.0
		var contacts := 0
		var in_contact := false
		var contact_frames := 0
		var first_touch := -1.0
		var jump := 0.0
		var at_rest := 0
		var crossing := INF
		var wet := false
		var passed := 0
		var clearance := INF
		var cap := ceili((source.distance_to(target) * 0.19 + 35.0) * 60.0)
		for frame in cap:
			var prior := v.p
			var prior_contacts := v.solver_calls
			b.step(1.0/60.0)
			var touch := v.solver_calls > prior_contacts
			if touch:
				contact_frames += 1
				if not in_contact:
					contacts += 1
					if first_touch < 0.0:
						first_touch = b.clock
			in_contact = touch
			var change := prior.distance_to(v.p)
			traveled += change
			jump = maxf(jump,change)
			if (prior.y > 0.0) != (v.p.y > 0.0):
				crossing = v.p.x
			wet = wet or field.wet(v.p)
			for j in range(2, task.size()):
				var wreck := b.vehicles[j]
				if (prior.y > wreck.p.y) != (v.p.y > wreck.p.y) and absf(v.p.x - wreck.p.x) < 10.0:
					passed |= 1 << (j - 2)
				if v.p.distance_squared_to(wreck.p) < 225.0:
					clearance = minf(clearance, _gap(v, wreck))
			if frame % 300 == 0 and "detail" in args:
				print("  t=",frame/60," p=",v.p.snapped(Vector2.ONE)," yaw=",snappedf(v.yaw,0.01)," speed=",snappedf(v.speed,0.01)," waypoint=",v.route_idx,"/",v.route.size()," blocked=",snappedf(v.blocked,0.1))
			var steady: bool = absf(v.speed) < 0.40 and absf(v.angular) < 0.06 and v.decision.get("brake", false)
			if v.p.distance_to(target) < 8.0 and steady and v.drive_mode == "На позиции":
				at_rest += 1
			else:
				at_rest = 0
			if at_rest >= 60:
				break
		var delta := v.p.distance_to(target)
		if contacts > 0:
			touched += 1
		var ok := at_rest >= 60 and contacts == 0 and jump < 0.45 and b.order_at == target
		if idx == 1 or idx == 2:
			var ford := -345.0 if idx == 1 else 350.0
			ok = ok and absf(crossing - ford) <= 16.0 and wet
		elif idx in [0, 6, 7] or task.size() > 2:
			ok = ok and absf(crossing) <= 9.05
		if task.size() > 2:
			ok = ok and passed == (1 << (task.size() - 2)) - 1 and clearance >= -0.001
			# Resolution can separate a touching pair by just 1 mm. Require
			# a measurable margin on both passes through the angled pair.
			if task.size() == 4:
				ok = ok and clearance > 0.05
			for j in range(2, task.size()):
				ok = ok and b.vehicles[j].p == task[j]
		if not ok:
			errors += 1
		print("ESCORT ",idx," ok=",ok," clock=",roundi(b.clock)," path=",roundi(traveled),
			" jump=",snappedf(jump,0.001)," left=",snappedf(delta,0.1)," at=",v.p.snapped(Vector2.ONE),
			" rest=",at_rest," river_x=",snappedf(crossing,0.1) if is_finite(crossing) else "-",
			" wet=",wet," passed_mask=",passed," gap=",snappedf(clearance,0.001) if is_finite(clearance) else "-",
			" contacts=",contacts," contact_frames=",contact_frames," first_touch=",snappedf(first_touch,0.001))
		if not ok:
			print("  waypoint ",v.route_idx," ",v.route)
	if runs == 0:
		printerr("No routes exercised")
		errors += 1
	elif (indices.is_empty() or "all" in args) and runs != PATHS.size():
		printerr("Incomplete route set ", runs)
		errors += 1
	print("ESCORT runs=",runs," failures=",errors," touched=",touched)
	quit(errors)
