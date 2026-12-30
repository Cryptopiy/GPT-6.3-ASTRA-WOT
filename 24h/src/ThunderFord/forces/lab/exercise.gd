extends SceneTree
## Black-box drive-through. Player decisions use public controls, spotted contacts
## and the map route only. Reports read the full state after each sortie.
const Game = preload("res://forces/battle.gd")
const Valley = preload("res://valley/land.gd")

var route := PackedVector2Array()
var turn_at := 0.0
var last_pos := Vector2.INF
var last_point := Vector2.INF
var back := 0.0
var stalled := 0.0
var focus := -1
var look_at := Vector3.ZERO
var look_at_time := 0.0
var previous_order := -1
var replan := 0.0
var hit_at := -1.0
var prior_hit := -1.0
var counts := {}
var args := {}
var profile := "field"
var detail := false
var journal := false
var waypoint := Vector2.INF
var times := PackedInt32Array()
var required := false
var failed := 0
var metrics := false
var path_length := 0.0
var max_jump := 0.0
var first_contact := -1.0
var first_foe_shot := -1.0
var friendly_hit := 0
var support_gap := PackedFloat32Array()
var smoke_used := 0
var extinguished := 0
var repair_seconds := 0.0
var under_fire := 0.0
var lost_seats := 0
var reached := []
var crew_rng := RandomNumberGenerator.new()
var correction := Vector3.ZERO
var correction_for := -1
var wait_shot := 0.0
var order_check := 0.0
var tactical_position := Vector2.INF
## Optional QA driver. "adapt" tries another visible point after repeatedly
## hitting the same part. The original controller stays available for replays.
const CHECK_POINTS := [Vector2(-0.74,1.3),Vector2(0.82,1.44),Vector2(-0.31,2.1),Vector2(0.35,1.18)]
var last_victim := -1
var last_report := ""
var same_reports := 0
var aim_choices := {}
var blocked_view := 0.0
var alternate_post := Vector2.INF
var post_until := 0.0
var flank_sign := 1.0
var change_angle := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	profile = args.get("driver", "field")
	detail = args.has("detail")
	journal = args.has("journal")
	required = args.has("required")
	metrics = args.has("metrics")
	var land := Valley.new()
	for mode in String(args.get("mode", "0,1,2")).split(","):
		for model in String(args.get("model", "0")).split(","):
			for level in String(args.get("level", "1")).split(","):
				for seed_id in String(args.get("seed", "172")).split(","):
					land.reset()
					run(land, int(mode), int(model), int(level), int(seed_id))
	quit(failed if required else 0)


func _refresh_path(game: Game, cars: Array, status: Dictionary) -> void:
	route = game.land.route(cars[0].p, status.objective, game.obstacles())
	last_point = status.objective
	replan = status.clock + 7.5


func _drive(game: Game, cars: Array, status: Dictionary, cmd: Dictionary) -> void:
	var p: Vector2 = cars[0].p
	var speed: float = cars[0].speed
	if profile == "tactical" and game.mode == 1:
		if previous_order != status.wave:
			var offsets := [Vector2(8,9),Vector2(-7,-6),Vector2(8,-7)]
			var offset: Vector2 = offsets[status.wave-1]
			tactical_position = game.land.resolve(status.objective + offset,3.4)
			game.order(status.objective - offset*1.8)
			previous_order = status.wave
		status = status.duplicate()
		status.objective = tactical_position
		status.radius = 12.0
	elif profile == "tactical" and game.mode in [0,2] and status.clock >= order_check:
		order_check = status.clock + 5.0
		if p.distance_to(status.objective) < 53.0:
			var flank := Vector2(-14,-8) if game.mode == 0 else Vector2(16,8)
			game.order(status.objective + flank)
		elif cars[1].p.distance_to(p) > 25.0:
			game.order(p)
		else:
			var suggested: PackedVector2Array = game.land.route(p,status.objective)
			if suggested.size() >= 2:
				game.order(suggested[mini(2,suggested.size()-1)])
	# When a contested circle is screened by a wreck the brake alone
	# cannot settle the objective. Pick a lateral post from the map,
	# without asking for the location of the unseen vehicle.
	if args.has("adapt") and game.mode == 2:
		if not status.contested or p.distance_to(status.objective) > status.radius + 3.0:
			alternate_post = Vector2.INF
			blocked_view = 0.0
			change_angle = false
		# A spotted target can be too close to depress the gun. A driver
		# with a loaded round should relocate instead of aiming forever.
		elif (focus < 0 or (cars[0].ready and not cmd.trigger and absf(speed) < 0.35)) and not cars[0].fixing:
			blocked_view += 1.0/60.0
		else:
			blocked_view = 0.0
		if (blocked_view > 6.0 or change_angle) and status.clock >= post_until and not cars[0].fixing:
			var radial:Vector2 = (p - status.objective).normalized()
			if radial.is_zero_approx():radial = Vector2.UP
			var displacement:Vector2 = radial.rotated(flank_sign * PI * 0.5) * (status.radius * 0.55)
			alternate_post = game.land.resolve(status.objective + displacement,3.4)
			flank_sign = -flank_sign
			change_angle = false
			blocked_view = 0.0
			post_until = status.clock + 11.0
			if journal:print("ADAPT move at ",status.clock," to ",alternate_post)
		if alternate_post.is_finite() and status.clock < post_until:
			status = status.duplicate()
			status.objective = alternate_post
			status.radius = 11.0
	if (game.mode == 1 and profile != "tactical") or game.mode == 3 or p.distance_to(status.objective) < status.radius - 8.0:
		cmd.brake = true
		if game.mode == 1 and profile != "tactical" and status.step != previous_order:
			game.order(status.objective + Vector2(-15.0, 2.0))
			previous_order = status.step
		return
	if route.is_empty() or status.objective != last_point or status.clock >= replan:
		_refresh_path(game, cars, status)
	if cmd.brake:
		stalled = 0.0
		return
	if back > status.clock:
		cmd.throttle = -0.8
		cmd.steer = -0.4
		return
	while route.size() > 1 and p.distance_to(route[0]) < 5.6:
		route.remove_at(0)
	waypoint = route[0] if not route.is_empty() else status.objective
	var line := waypoint - p
	var angle := wrapf(atan2(-line.x,-line.y) - cars[0].yaw, -PI, PI)
	cmd.steer = clampf(1.9 * angle, -1.0, 1.0)
	cmd.throttle = 1.0 if absf(angle) < 0.40 else (0.46 if absf(angle) < 1.12 else 0.0)
	if absf(speed) < 0.76 and cmd.throttle > 0.25 and not cars[0].fixing and cars[0].faults.is_empty():
		stalled += 1.0 / 60.0
	else:
		stalled = 0.0
	if stalled > 1.4:
		stalled = 0.0
		back = status.clock + 2.2
		replan = back


func _select(game: Game, cars: Array, status: Dictionary) -> void:
	var best := INF
	var id := -1
	var local := Vector3(0.39, 1.12, 0.0)
	var player: Dictionary = cars[0]
	for v in cars:
		if v.team == 0 or not v.active or not v.live or not v.seen:
			continue
		var score: float = player.p.distance_to(v.p)
		if v.id == focus:
			score *= 0.73
		if score >= best:
			continue
		var y := 1.18
		var x := 0.35 if not profile in ["basic", "casual"] else 0.0
		if args.has("adapt") and aim_choices.has(v.id):
			var choice:Vector2 = CHECK_POINTS[int(aim_choices[v.id]) % CHECK_POINTS.size()]
			x = choice.x
			y = choice.y
		var target: Vector3 = v.pose * Vector3(x, y, 0.0)
		var hit := game.inspect(player.gun.origin, target)
		if hit.victim != v.id:
			y = 2.06
			x = -0.40
			target = v.pose * Vector3(x, y, 0.0)
			hit = game.inspect(player.gun.origin, target)
		if hit.victim != v.id:
			continue
		best = score
		id = v.id
		local = Vector3(x, y, 0.0)
	if profile == "casual" and id != focus:
		wait_shot = status.clock + crew_rng.randf_range(0.50, 1.40)
		correction_for = -1
	focus = id
	look_at = local
	look_at_time = status.clock + 0.19


func _controls(game: Game, cars: Array, status: Dictionary) -> Dictionary:
	var cmd := {"throttle":0.0, "steer":0.0, "brake":false, "trigger":false}
	if profile == "idle":
		return cmd
	var p: Dictionary = cars[0]
	if p.blaze > 0.0 and p.bottles > 0 and status.clock - hit_at > 0.68:
		cmd.extinguish = true
	if not p.faults.is_empty() and not p.fixing and status.clock - hit_at > 0.68:
		var critical: bool = p.faults.has("motor") or p.faults.has("gear") or p.faults.has("left") or p.faults.has("right") or p.faults.has("breech") or p.faults.has("ring") or p.faults.has("gun")
		if critical or focus == -1:
			cmd.repair = true
			if p.smoke > 0 and p.smoke_wait <= 0.0 and focus != -1:
				cmd.smoke = true
	if status.clock >= look_at_time:
		_select(game, cars, status)
	if focus != -1 and cars[focus].live and cars[focus].seen and profile != "drive":
		var target: Dictionary = cars[focus]
		var predicted: Vector3 = target.pose * look_at
		var lead := 0.0 if profile == "basic" else 0.85
		if profile == "casual":
			if correction_for != status.shots:
				correction_for = status.shots
				var error: float = 0.12 + p.p.distance_to(target.p) * 0.0016
				correction = Vector3(crew_rng.randfn(),crew_rng.randfn()*0.68,crew_rng.randfn()) * error
			predicted += correction
			lead = 0.62
		var sol := game.solution(predicted, target.velocity * lead)
		if not sol.in_range and p.p.distance_to(target.p) < 20.0:
			sol = game.solution(target.turret * Vector3(0.0, 0.52, 0.0))
		cmd.yaw = sol.yaw
		cmd.pitch = sol.pitch
		var gap: float = target.p.distance_to(p.p)
		var angle: float = p.direction.angle_to(sol.dir)
		if sol.in_range and p.loading < 1.25 and angle < 0.3 and gap > 28.0:
			cmd.brake = true
		if sol.in_range and status.clock > maxf(1.6, wait_shot) and p.ready and angle < 0.0037 and (absf(p.speed) < 2.0 or gap < 38.0):
			cmd.trigger = true
	else:
		cmd.yaw = p.yaw
		if game.mode == 1 and profile == "tactical":
			cmd.yaw = [PI, PI * 0.5, -2.3][status.wave - 1]
		cmd.pitch = 0.01
	_drive(game, cars, status, cmd)
	# Pivot the frontal hull toward the current threat between shots without
	# changing the aim order. These are standard steering and brake inputs.
	if game.mode == 1 and profile == "hull" and not p.fixing and absf(p.speed) < 0.2:
		var facing: float = cmd.yaw if focus >= 0 else [PI,PI*0.5,-2.1][status.wave-1]
		var error := wrapf(facing - p.yaw,-PI,PI)
		if absf(error) > 0.24 and (focus < 0 or p.loading > 1.4 or p.direction.angle_to(Vector3(-sin(facing),0,-cos(facing)))>0.5):
			cmd.steer = clampf(1.4*error,-0.83,0.83)
			cmd.brake = false
	return cmd


func _events(game: Game) -> void:
	for e in game.events:
		var now := "%.1f  " % game.clock
		match e.kind:
			"fire":
				if game.vehicles[e.id].team == 1 and first_foe_shot < 0.0:
					first_foe_shot = game.clock
			"notice":
				if journal:
					print(now, e.text)
			"wreck":
				if journal:
					print(now, "wreck ", e.id, " from ", e.by, " ", e.reason, " pos=", game.vehicles[e.id].p.snapped(Vector2.ONE*0.1), " yaw=",snappedf(game.vehicles[e.id].yaw,0.01))
			"hit":
				if args.has("adapt") and e.id == 0 and e.victim >= 2:
					var report:String = e.damage.get("result","")
					if e.victim != last_victim or last_report != report:
						same_reports = 0
					last_victim = e.victim
					last_report = report
					same_reports += 1
					if same_reports >= 2:
						change_angle = true
						aim_choices[last_victim] = aim_choices.get(last_victim,-1) + 1
						same_reports = 0
						if journal:
							print("ADAPT ", now, " target=",last_victim," last=",report)
				if e.victim == 0:
					hit_at = game.clock
					if prior_hit < 0.0:
						prior_hit = game.clock
				if e.victim >= 0 and e.id >= 0:
					var team: int = game.vehicles[e.id].team
					counts[team] = counts.get(team, 0) + 1
					if team == game.vehicles[e.victim].team:
						friendly_hit += 1
						if metrics:
							print("FRIEND ", now, e.id, "→", e.victim, " ", e.damage.get("result","")," d=",roundi(e.distance))
				if journal and (e.victim >= 0 or e.id == 0 or args.has("all")):
					print(now, e.id,"→",e.victim," ",e.damage.get("result",e.mat)," ",e.damage.get("parts",[])," d=",roundi(e.distance))
			"smoke":
				if e.id == 0:
					smoke_used += 1
				if journal:
					print(now, "smoke ",e.id)


func _measure(game: Game, cars: Array, status: Dictionary) -> void:
	var player: Dictionary = cars[0]
	var move := game.vehicles[0].p.distance_to(player.p)
	path_length += move
	max_jump = maxf(max_jump, move)
	if first_contact < 0.0:
		for car in cars:
			if car.team != 0 and car.live and car.seen:
				first_contact = status.clock
				break
	if player.fixing:
		repair_seconds += 1.0/60.0
	if player.blaze > 0.0:
		under_fire += 1.0/60.0
	if player.bottles > game.vehicles[0].bottles:
		extinguished += 1
	lost_seats = maxi(lost_seats,player.crew.count(-1))
	if status.step < game.stage or (game.result == 1 and status.result == 0):
		reached.append(roundi(game.clock))
	if game.mode != 3 and cars[1].live:
		support_gap.append(player.p.distance_to(cars[1].p))


func run(terrain, mode:int, model:int, level:int, seed_id:int) -> void:
	last_victim = -1
	last_report = ""
	same_reports = 0
	aim_choices.clear()
	blocked_view = 0.0
	alternate_post = Vector2.INF
	post_until = 0.0
	flank_sign = 1.0
	change_angle = false
	last_point = Vector2.INF
	back = 0.0
	stalled = 0.0
	focus = -1
	look_at_time = 0.0
	previous_order = -1
	replan = 0.0
	hit_at = -1.0
	prior_hit = -1.0
	counts.clear()
	times.clear()
	path_length = 0.0
	max_jump = 0.0
	first_contact = -1.0
	first_foe_shot = -1.0
	friendly_hit = 0
	repair_seconds = 0.0
	under_fire = 0.0
	lost_seats = 0
	smoke_used = 0
	extinguished = 0
	support_gap.clear()
	reached.clear()
	crew_rng.seed = seed_id + 97
	correction_for = -1
	wait_shot = 0.0
	order_check = 0.0
	tactical_position = Vector2.INF
	var game := Game.new(terrain, mode, model, level, seed_id)
	var duration := int(args.get("seconds", "360"))
	for frame in duration * 60:
		var cars := game.sample()
		var status := game.status()
		var cmd := _controls(game, cars, status)
		var start := Time.get_ticks_usec()
		game.step(1.0/60.0, cmd)
		times.append(Time.get_ticks_usec() - start)
		if metrics:
			_measure(game, cars, status)
		_events(game)
		if detail and frame % 600 == 0:
			var line := "%3d " % roundi(game.clock)
			for v in game.vehicles:
				if v.live and v.active:
					line += "%d(%d,%d)%s " % [v.id, roundi(v.p.x), roundi(v.p.y), "*" if v.seen and v.id > 1 else ""]
			print(line, " point ", game.stage, " ", roundi(game.capture*100), "% aim ", focus, " dest ", waypoint.snapped(Vector2.ONE))
		if game.result:
			break
	var totals := [0,0]
	for v in game.vehicles:
		if v.id > 0:
			totals[v.team] += v.shot_count
	if game.result != 1:
		failed += 1
	times.sort()
	var p95 := times[int(0.95 * times.size())]
	print("RUN ",profile," mode=",mode," model=",model," level=",level," seed=",seed_id," result=",game.result," at=",roundi(game.clock)," phase=",game.stage," first_hit=",snappedf(prior_hit,0.1)," p=",game.shots,"/",game.hits,"/",game.kills," ally=",totals[0]," enemy=",totals[1],"/",counts.get(1,0)," reason=",game.reason," us=",p95,"/",times[-1])
	if metrics:
		support_gap.sort()
		var gap := -1
		if not support_gap.is_empty():
			gap = roundi(support_gap[int(support_gap.size() * 0.5)])
		print("METRIC contact=",snappedf(first_contact,0.1)," foe_shot=",snappedf(first_foe_shot,0.1)," track=",roundi(path_length)," jump=",snappedf(max_jump,0.01)," gap=",gap," friendly=",friendly_hit," repair=",snappedf(repair_seconds,0.1)," fire=",snappedf(under_fire,0.1)," smoke=",smoke_used," bottles=",extinguished," crew_lost=",lost_seats," objectives=",reached)
