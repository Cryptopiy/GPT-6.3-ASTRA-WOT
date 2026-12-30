extends "res://forces/lab/crossings.gd"
## Two-car tests on the actual map. The wing gets only normal orders and
## the player uses the brake and throttle. No changes to the campaign driver.
const STATIONS := [-12, 0, 16, 34, 50, 67]
const CROSSINGS := [0, -345, 350]
const REST := 60
var selected: Array[int] = []
var attempted := 0
var reached_count := 0
var returned := 0
var scrapes := 0
var episodes := 0
var frames := 0
var exposure_sum := Vector4i.ZERO
var waits := 0
var failures := 0
var serial := 0
var group := ""


func _fixture(field: Valley, model: int, leader: Vector2, source: Vector2, sense: int, gated: bool, turn: int) -> Game:
	field.reset()
	# Keep the isolated pair far from the active mission objective on each
	# bank so standing still cannot end a test by taking that objective.
	var game := Game.new(field, 2 if sense < 0 or gated or turn != 0 else 0, model)
	game.vehicles.clear()
	var yaw := 0.0 if sense > 0 else PI
	game.vehicles.append(Vehicle.new(0,model,0,leader,yaw - turn * 0.26,"player",1))
	game.vehicles.append(Escort.TestWing.new(1,0,0,source,yaw,"wing",1))
	if gated:
		# No lane past this parked player. After release the middle is open.
		for x in [-5.65, 5.65]:
			var wreck := Vehicle.new(game.vehicles.size(),1,0,leader+Vector2(x,0),yaw,"player",1)
			wreck.live = false
			game.vehicles.append(wreck)
	for car in game.vehicles:
		car.ground(field, true)
		car.articulate()
	return game


func _case(field: Valley, kind: String, model: int, sense: int, lead: Vector2, spawn: Vector2,
		pin: Vector2, turn: int = 0, pace: float = 0.0) -> void:
	serial += 1
	if (group != "" and group != kind) or (not selected.is_empty() and serial not in selected):
		return
	attempted += 1
	var gated := kind == "hold"
	var change := kind == "order" or kind == "turn"
	var sweep := kind == "side"
	var overtake := kind == "pass"
	var parked := false
	var passed := false
	var game := _fixture(field, model, lead, spawn, sense, gated, turn)
	var player := game.vehicles[0]
	var wing: Escort.TestWing = game.vehicles[1]
	var forward := Vector2(0,-sense)
	var probe := Exposure.new()
	var target := field.resolve(pin, 2.5)
	game.order(lead - forward * 6.0 if change else pin)
	var moving := not change
	var held := false
	var closest := INF
	var touching := false
	var touches := 0
	var touch_ticks := 0
	var first_touch := -1.0
	var displacement := 0.0
	var wet := false
	var crossing := INF
	var return_x := INF
	var return_wet := false
	var arrived := false
	var recalled := false
	var gap := INF
	var outbound := 0.0
	var post := Vector2.INF
	var wait_ticks := 0
	var longest := 0
	var longest_wait := 0
	var jump := 0.0
	for back in [false, true]:
		if back:
			game.order(Vector2.INF)
		var rest := 0
		var fixed := 0
		var cap := (50 if change or gated or overtake else 35) * 60
		for frame in cap:
			if change and not back and frame == 90:
				moving = absf(wing.speed) > 1.0
				game.order(pin)
				rest = 0
			var release: bool = gated and not back and frame >= 600 and frame < 1080
			if gated and not back and frame == 600:
				held = fixed >= 90 and game.order_at == target and wing.drive_mode == "Жду прохода" and touches == 0
			var calls := wing.solver_calls
			var prior := wing.p
			probe.before(game, journal)
			var cmd := {"brake":not release, "throttle":0.85 if release else 0.0}
			if overtake and not back and frame >= 540:
				if frame == 540:
					parked = rest >= REST
				if player.p.y * sense > -6.0:
					cmd.brake = false
					cmd.throttle = pace
				elif absf(player.speed) < 0.4:
					passed = true
				if not passed:
					rest = 0
			if turn != 0:
				cmd.yaw = (0.0 if sense > 0 else PI) + turn * 0.1
			if sweep:
				# An order beside the player, then a sweep across the
				# original stopping point with the gun ready.
				if frame == 660 and not back:
					parked = rest >= REST
				var aim := PI * 0.5 * signf(pin.x - lead.x) if not back and frame >= 660 and frame < 960 else 0.0
				cmd.yaw = player.yaw + aim
			game.step(DT, cmd)
			probe.after(game)
			var bump := wing.solver_calls > calls
			if bump:
				touch_ticks += 1
				if not touching:
					touches += 1
					if first_touch < 0.0:
						first_touch = game.clock
			touching = bump
			if (not gated or game.clock < 10.0) and (not overtake or game.clock < 9.0):
				displacement = maxf(displacement, player.p.distance_to(lead))
			jump = maxf(jump, prior.distance_to(wing.p))
			closest = minf(closest, Escort._gap(wing,player))
			var rel := wing.p - player.p
			if back:
				return_wet = return_wet or field.wet(wing.p)
				if (prior.y < 0.0) != (wing.p.y < 0.0):
					return_x = wing.p.x
			else:
				wet = wet or field.wet(wing.p)
				if (prior.y < 0.0) != (wing.p.y < 0.0):
					crossing = wing.p.x
			var near := rel.dot(forward) < 0.0 and rel.length() < 23.0 if back else wing.p.distance_to(target) < 8.0
			var settled := _settled(wing)
			var state := "Прикрываю" if back else "На позиции"
			rest = rest + 1 if near and settled and wing.drive_mode == state else 0
			fixed = fixed + 1 if settled and not near else 0
			longest = maxi(longest, fixed)
			if wing.drive_mode == "Жду прохода":
				wait_ticks += 1
				longest_wait = maxi(longest_wait, wait_ticks)
			else:
				wait_ticks = 0
			if detail and frame % 60 == 0:
				print("  t=%.2f p=%s wing=%s yaw=%.2f sp=%.1f target=%s goal=%s route=%d/%d turn=%.2f throttle=%.2f %s" % [
					game.clock, player.p, wing.p, wing.yaw, wing.speed, game.order_at, wing.goal, wing.route_idx,
					wing.route.size(), wing.decision.get("steer",0), wing.decision.get("throttle",0), wing.drive_mode])
			var finish: bool = not sweep or back or frame >= 20 * 60
			if overtake and not back:
				finish = passed
			if (finish and rest >= REST) or game.result != 0:
				break
		if back:
			recalled = rest >= REST and not game.order_at.is_finite()
		else:
			outbound = game.clock
			post = wing.p
			gap = wing.p.distance_to(target)
			arrived = rest >= REST and game.order_at == target
	# A blocked order and a completed recall are separate outcomes.
	var ok := arrived and recalled and moving and game.result == 0 and jump < 0.45
	if kind == "order":
		var width := 9.05 if lead.x == 0.0 else 16.0
		ok = ok and absf(crossing - lead.x) <= width and absf(return_x - lead.x) <= width
		ok = ok and (lead.x == 0.0 or (wet and return_wet))
	if kind == "turn" and (spawn.y > 0.0) != (target.y > 0.0):
		ok = ok and absf(crossing) <= 9.05 and absf(return_x) <= 9.05
	if sweep:
		ok = ok and parked
	if overtake:
		ok = ok and parked and passed and closest > 0.05
	if gated:
		ok = ok and held
		if held:
			waits += 1
	if arrived:
		reached_count += 1
	if recalled:
		returned += 1
	if touches:
		scrapes += 1
	episodes += touches
	frames += touch_ticks
	exposure_sum += probe.counts
	ok = ok and touches == 0 and displacement <= 0.01 and probe.counts == Vector4i.ZERO
	if not ok:
		failures += 1
	print("CASE ",serial," ",kind," model=",model," sense=",sense," player=",lead," start=",spawn," pin=",target,
		" reached=",arrived," recalled=",recalled," moving=",str(moving) if change else "-",
		" held=",str(held) if gated else "-"," gap=",snappedf(gap,0.01),
		" pace=",pace," parked=",str(parked) if sweep or overtake else "-"," passed=",str(passed) if overtake else "-",
		" out=",snappedf(outbound,0.01)," back=",snappedf(game.clock-outbound,0.01)," sep=",snappedf(closest,0.001),
		" jump=",snappedf(jump,0.001)," contacts=",touches," ticks=",touch_ticks," first=",snappedf(first_touch,0.001)," push=",snappedf(displacement,0.001),
		" stop_s=",snappedf(longest*DT,0.01)," wait_s=",snappedf(longest_wait*DT,0.01)," exposure=",probe.counts,
		" crossing=",snappedf(crossing,0.1) if is_finite(crossing) else "-"," wet=",wet,
		" return_x=",snappedf(return_x,0.1) if is_finite(return_x) else "-"," return_wet=",return_wet,
		" post=",post," end=",wing.p," state=",wing.drive_mode," speed=",snappedf(wing.speed,0.01)," ok=",ok)


func _initialize() -> void:
	var options := OS.get_cmdline_user_args()
	for arg in options:
		if arg in ["bridge","order","hold","side","turn","pass"] and group == "":
			group = arg
		elif arg.is_valid_int():
			selected.append(int(arg))
		elif arg not in ["--qa","valley","synthetic","detail","journal","all"]:
			printerr("Unknown option ",arg)
			quit(2)
			return
	detail = options.has("detail")
	journal = options.has("journal")
	var field := Escort.test_field(options)
	if field == null:
		quit(2)
		return
	# The first 54 placements repeat the previous synthetic bridge sweep.
	# Then reverse the bank and use the other player vehicle.
	for side in [1, -1]:
		for y in STATIONS:
			for px in [0.0, -1.9, 2.6]:
				for x in [0.0, -3.8, 3.8]:
					_case(field,"bridge",0 if side == 1 else 1,side,Vector2(px,y*side),
						Vector2(x,(y+15)*side),Vector2(0,(y-34)*side))
	for model in [0,1]:
		for side in [1,-1]:
			for x in CROSSINGS:
				for shift in [-4.0,4.0]:
					_case(field,"order",model,side,Vector2(x,42*side),Vector2(x+shift,64*side),Vector2(x-shift,-58*side))
	for model in [0,1]:
		for side in [1,-1]:
			_case(field,"hold",model,side,Vector2.ZERO,Vector2(0,16*side),Vector2(0,-34*side))
	var start := Vector2(0,-215)
	for model in [0,1]:
		for hand in [-1,1]:
			_case(field,"side",model,-1,start,start+Vector2(17*hand,8),start+Vector2(15*hand,2))
	# Aim slightly across the deck with the hull at an angle to it.
	# Switch the order while moving, then return past the same leader.
	for model in [0,1]:
		for sense in [1,-1]:
			for z in [-40.6,40.6]:
				for hand in [-1,1]:
					for post in [-14,14]:
						_case(field,"turn",model,sense,Vector2(0.8*hand*sense,z*sense),
							Vector2(0,(z+16)*sense),Vector2(post*hand*sense,-64*sense),hand)
	# The wing is already at its post when the leader sets off. Check
	# that re-evaluating the occupied pin does not turn a parked hull
	# into a passing one. Drive all the way past it before recalling.
	for model in [0,1]:
		for sense in [1,-1]:
			for hand in [-1,1]:
				for offset in [2.5,4.5,6.5]:
					# The outermost offset may overlap the bank. Place the
					# parallel hull on legal ground before the first tick.
					var source := field.resolve(Vector2(hand*offset,19*sense), 1.61)
					for pace in [0.45,0.70,1.0]:
						_case(field,"pass",model,sense,Vector2(0,46*sense),
							source,Vector2(hand,19*sense),0,pace)
	var expected := {"":244,"bridge":108,"order":24,"hold":4,"side":4,"turn":32,"pass":72}
	if attempted == 0 or (selected.is_empty() and attempted != expected[group]):
		printerr("Wrong number of cases ",attempted)
		failures += 1
	for index in selected:
		if index < 1 or index > serial:
			printerr("Unknown case ",index)
			failures += 1
	print("FORMATION runs=",attempted," reached=",reached_count," recalled=",returned," held=",waits,
		" touched=",scrapes," contacts=",episodes," ticks=",frames," exposure=",exposure_sum," failures=",failures)
	quit(1 if failures else 0)
