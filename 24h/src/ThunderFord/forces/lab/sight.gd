extends SceneTree
## Direct optical hit → solution → actual traverse → trace → live shot. Uses
## normal spread, controls, moving obstacles, stock and the current valley.
const Game = preload("res://forces/battle.gd")
const Valley = preload("res://valley/land.gd")
var failures := 0
var cases := 0
var maximum := 0.0
var preview_error := 0.0


func _initialize() -> void:
	var land := Valley.new()
	for model in [0,1]:
		land.reset()
		var b := Game.new(land,0,model)
		var start: Dictionary = b.sample()[0]
		var direct := b.inspect(start.muzzle, start.muzzle+start.direction*850.0)
		var prediction := b.trace()
		var sight := b.solution(b.sample()[2].pose * Vector3(0.33,1.22,0.0))
		b.step(1.3,sight)
		var focused := b.trace()
		print("ROAD model=",model," direct=",direct.kind,"/",roundi(direct.distance)," arc=",prediction.kind,"/",roundi(prediction.distance)," guard=",focused.victim," at=",roundi(focused.distance))
		for ammo in [0,1]:
			for target in [1,2,3]:
				for y in [1.18,2.13]:
					land.reset()
					attempt(land,model,ammo,target,y)
	print("RANGE cases=",cases," failures=",failures," worst_prediction=",snappedf(preview_error,0.001)," worst_live=",snappedf(maximum,0.001))
	quit(failures)


func attempt(land, model:int, ammo:int, victim:int, y:float) -> void:
	var b := Game.new(land,3,model)
	var hit := {}
	var ray := {}
	var aim := {}
	var actual := {}
	var origin := Vector3.ZERO
	var trace := {}
	var launched := false
	cases += 1
	var x := 0.24 if y < 1.9 else 0.51
	for tick in 1350:
		var state := b.sample()
		var hero: Dictionary = state[0]
		var target: Dictionary = state[victim]
		var cmd := {}
		if tick == 0:
			cmd.ammo = ammo
		if not launched:
			var at: Vector3 = target.pose * Vector3(x,y,-0.17)
			origin = hero.gun.origin + hero.gun.basis * Vector3(-0.18,0.078,0.0)
			ray = b.inspect(origin, origin + origin.direction_to(at)*800.0)
			aim = b.solution(ray.p if ray.victim == victim else at)
			cmd.yaw = aim.yaw
			cmd.pitch = aim.pitch
			if tick > 20 and hero.ready and ray.victim == victim and hero.direction.angle_to(aim.dir)<0.00015:
				trace = b.trace()
				cmd.trigger = true
				launched = true
		b.step(1.0/60.0,cmd)
		for event in b.events:
			if event.kind == "hit" and event.id == 0:
				hit = event
				if event.victim == victim:
					actual = event
				break
		if not hit.is_empty():
			break
	var key := "%d/%d id=%d y=%.2f" % [model,ammo,victim,y]
	if actual.is_empty() or trace.get("victim",-1) != victim:
		failures += 1
		print("MISS ",key," ray=",ray.get("victim",-1)," trace=",trace.get("victim",-1)," hit=",hit.get("victim",-1)," material=",hit.get("mat",""))
		return
	var delta: float = actual.p.distance_to(ray.p)
	var preview: float = trace.p.distance_to(ray.p)
	maximum = maxf(delta,maximum)
	preview_error = maxf(preview,preview_error)
	var local: Vector3 = actual.damage.entry
	var local_error := absf(local.y-y)
	var ok := local_error <= 0.48 and preview <= 0.16 and delta < 0.75
	if not ok:
		failures += 1
	print("SIGHT ",key," ok=",ok," preview=",snappedf(preview,0.001)," live=",snappedf(delta,0.001)," height=",snappedf(local.y,0.01))
