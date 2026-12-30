extends SceneTree
const Battle = preload("res://forces/battle.gd")
const Valley = preload("res://valley/land.gd")
const Flat = preload("res://forces/lab/flat.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var terrain = Flat.new() if "flat" in args else Valley.new()
	var duration := 6
	for option in args:
		if option.begins_with("seconds="):
			duration = int(option.get_slice("=", 1))
	for mode in [3, 0, 1, 2]:
		if terrain is Valley:
			terrain.reset()
		var battle := Battle.new(terrain, mode, 0)
		var initial := battle.sample()
		print("mode ", mode, ", spawn ", initial[0].p, ", sight ", battle.inspect(initial[0].muzzle, initial[0].muzzle + initial[0].direction * 500.0))
		var start := Time.get_ticks_usec()
		for frame in duration * 60:
			var state := battle.sample()
			var cmd := {"throttle":0.45 if mode != 3 else 0.0}
			var target: Dictionary = state[1 if mode == 3 else 2]
			if target.seen and target.live:
				var sol := battle.solution(target.pose * Vector3(0.3, 1.23, 0.0), target.velocity)
				cmd.yaw = sol.yaw
				cmd.pitch = sol.pitch
				cmd.trigger = frame > 110
			battle.step(1.0/60.0, cmd)
			if not battle.events.is_empty():
				for event in battle.events:
					if event.kind == "hit":
						print("hit ", event.id, "→", event.victim, " ", event.damage.get("result", event.mat))
					elif event.kind == "notice":
						print(event.text)
			if battle.result != 0:
				break
		print("t ", snappedf(battle.clock,0.1), " step cost ", int((Time.get_ticks_usec()-start) / (battle.clock * 60.0)), " us")
		for v in battle.vehicles:
			if v.active:
				print("  ", v.id, " ", v.drive_mode, " pos ", v.p.snapped(Vector2.ONE), " seen ", v.seen, " aim ", v.target, " shots ", v.shot_count, " faults ", v.faults.keys(), " crew ", v.crew)
	quit()
