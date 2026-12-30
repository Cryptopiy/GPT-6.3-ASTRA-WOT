extends SceneTree

const Battle = preload("res://forces/battle.gd")
const Vehicle = preload("res://forces/vehicle.gd")
const Flat = preload("res://forces/lab/flat.gd")
const Impact = preload("res://forces/impact.gd")
const Flight = preload("res://forces/trajectory.gd")

var assertions := 0
var fails := 0


func check(condition: bool, text: String) -> void:
	assertions += 1
	if not condition:
		fails += 1
		print("FAIL ", text)


func _initialize() -> void:
	_schema()
	_commands()
	_recovery()
	_visibility()
	_hit_test()
	_crowd()
	_goals()
	_deterministic()
	print("CONTRACT checks ", assertions, " failures ", fails)
	quit(fails)


func _schema() -> void:
	var field := Flat.new()
	for mode in range(4):
		for model in range(2):
			var b := Battle.new(field, mode, model)
			var cars := b.sample()
			var status := b.status()
			check(status.has_all(["clock","result","reason","objective","radius","progress","step","goals","contested","remaining","shots","hits","kills","goal_name","alive","order","wave","waves"]), "status")
			check(status.radius == [26.0,40.0,30.0,0.0][mode] and status.hold_time == [9.0,22.0,8.0,0.0][mode], "goal radii")
			check(cars[0].type == model and cars[0].team == 0 and cars[0].live and cars[0].id == 0, "player")
			for i in cars.size():
				var s: Dictionary = cars[i]
				check(s.has_all(["id","type","team","pose","yaw","turn","lift","kick","velocity","speed","belts","springs","live","seen","crew","faults","blaze","scars","muzzle","direction","ammo","stock","loading","cycle","bottles","smoke","smoke_wait","fixing","reason","parts","repair_left","stun","seats_wait","age","last_seen","active","drift"]), "snapshot")
				check(s.id == i and s.springs.size() == 10 + 2*s.type and s.crew == [0,1,2,3], "consistent frame")
				check(s.parts.has_all(["left","right","motor","gear","ring","breech","gun","fuel","rack","crew0","crew1","crew2","crew3"]), "parts")
				check(absf(s.direction.length()-1) < 0.0001 and s.pose.basis.is_equal_approx(s.pose.basis.orthonormalized()), "mount unit vectors")
				var length := 3.5 if s.type == 0 else 4.07
				check(s.muzzle.distance_to(s.gun * Vector3(0,0,-length)) < 0.0001, "muzzle")
			var view := b.pose_for_display(Vector2(100,50), -0.84, 1.1, 0.2)
			check(view.p == Vector2(100,50) and view.yaw == -0.84 and view.turn == 1.1 and view.lift == 0.2, "menu view")
			check(cars[0].pose == b.sample()[0].pose and b.clock == 0.0, "menu side effects")
			check(b.trace().has_all(["p","n","kind","victim","distance","flight"]), "trace")
			check(b.inspect(cars[0].muzzle, cars[0].muzzle + Vector3.UP).has_all(["p","n","kind","victim","distance","flight"]), "inspect")
			check(b.solution(cars[0].muzzle + Vector3.UP).has_all(["yaw","pitch","flight","in_range"]), "solution")


func _commands() -> void:
	var b := Battle.new(Flat.new(),3,0)
	var p := b.vehicles[0]
	b.step(0.1, {"smoke":true, "ammo":1, "trigger":true})
	check(b.clouds.size() == 1 and b.shots == 0 and p.ammo == 1 and p.loading > 2.8, "pulse once, recent reload blocks trigger")
	b.step(0.1, {"smoke":true, "ammo":1})
	check(b.clouds.size() == 1, "smoke cooldown")
	b.step(3.4, {"trigger":true})
	check(b.shots == 1 and p.stock == [26,10] and p.loading > 1.0, "practice infinite shells")
	b.step(0.5, {"yaw":PI * 0.75, "pitch":0.85})
	check(p.turn < PI * 0.5 and p.lift < 0.4, "finite traverse")
	b.step(4.1, {"yaw":PI * 0.75, "pitch":0.85})
	check(absf(p.lift-Vehicle.UPPER)<0.001 and absf(p.turn-PI*0.75)<0.001, "travel stops")
	var light := Battle.new(Flat.new(),0,0)
	var heavy := Battle.new(Flat.new(),0,1)
	for i in 190:
		light.step(1.0/60,{"throttle":1.0})
		heavy.step(1.0/60,{"throttle":1.0})
	check(light.vehicles[0].speed > heavy.vehicles[0].speed and light.vehicles[0].p.y < heavy.vehicles[0].p.y, "chassis mass")
	light.step(0.10,{"brake":true})
	check(light.vehicles[0].speed > 3.0, "braking inertia")
	light.step(2.0,{"brake":true})
	check(light.vehicles[0].speed == 0.0, "brakes stop")
	light.step(0.70,{"steer":1.0})
	var q := light.vehicles[0]
	check(q.belts.x < q.belts.y and q.yaw > 0.0, "pivot direction")
	light.step(0.50,{"throttle":-1.0})
	check(q.speed < 0.0, "reverse")
	for flank in ["left","right"]:
		var track := Vehicle.new(0, 0, 0, Vector2.ZERO, 0.0, "player", 1)
		track.ground(light.land, true)
		track.speed = 11.0
		track.faults[flank] = 5.5
		for i in 120:
			track.drive(light.land,1.0/60.0, {"throttle":1.0})
		check(track.speed == 0.0 and absf(track.yaw)>0.13, "single track skid")
		check(track.yaw>0.0 and track.belts.x==0.0 if flank=="left" else track.yaw<0.0 and track.belts.y==0.0, "single track direction")


func _recovery() -> void:
	var b := Battle.new(Flat.new(),0,1)
	for i in range(1,b.vehicles.size()):
		b.vehicles[i].active = false
	var p := b.vehicles[0]
	p.faults = {"left": 1.0, "motor": 2.6}
	p.blaze = 3.5
	p.crew = [-1,1,2,3]
	p.seats_wait = 2.75
	b.step(0.4, {"throttle":1.0})
	check(p.speed == 0.0 and p.blaze > 0.0, "disabled movement")
	b.step(0.5, {"repair":true,"extinguish":true})
	check(p.fixing and p.bottles == 1 and p.blaze == 0.0 and p.faults.left < 1.0, "extinguisher and repair")
	b.step(0.1, {"repair":true})
	var prior: float = p.faults.motor
	b.step(1.0, {"trigger":true})
	check(not p.fixing and prior == p.faults.motor and b.shots == 1, "repair toggle")
	b.step(4.0, {"repair":true})
	check(p.crew[0] == 3 and p.crew[3] == -1 and p.seats_wait == 0.0 and p.faults.is_empty(), "seat shift, all faults resolved")
	p.blaze = 0.05
	b.step(0.2,{})
	check(b.result == 2 and b.reason == "Машина сгорела" and not p.live, "fire loss")


func _visibility() -> void:
	var terrain := Flat.new()
	var b := Battle.new(terrain,0,0)
	var p := b.vehicles[0]
	var t := b.vehicles[2]
	check(b.obstacles().size() == 3 and b.obstacles().has(b.vehicles[1].p) and not b.obstacles().has(t.p), "map includes ally, excludes live adversary")
	b.vehicles[1].active = false
	check(t.seen and b.inspect(p.gun.origin,t.turret.origin).victim == t.id, "sighting")
	b.step(0.55,{"smoke":true})
	check(not t.seen and t.age > 0.25 and t.last_seen.is_finite(), "fog hides label")
	check(b.inspect(p.gun.origin,t.turret.origin).kind == "smoke" and b.trace().kind == "smoke", "fog masks view")
	check(not t.contacts.has(0), "same smoke for AI")
	b.clouds.clear()
	terrain.wall = 100.0
	b.step(0.44,{})
	check(not t.seen and b.inspect(p.muzzle,t.turret.origin).kind == "stone", "wall masks view")
	terrain.wall = -INF
	b.step(0.35,{})
	check(t.seen and t.age < 0.23 and t.contacts.has(0), "clear")
	terrain.wall = 90.0
	b.step(0.55,{})
	b.wreck(t,0,"test")
	check(not b.obstacles().has(t.p), "hidden wreck unknown")
	terrain.wall = -INF
	b.step(0.35,{})
	check(b.obstacles().has(t.p) and b.obstacles().size() == 3, "spotted wreck pinned")
	terrain.wall = 90.0
	b.step(0.55,{})
	check(not t.seen and b.obstacles().has(t.p), "wreck remembered")


func _hit_test() -> void:
	var b := Battle.new(Flat.new(),3,0)
	var p := b.vehicles[0]
	var t := b.vehicles[1]
	var point := t.pose * Vector3(0.45,1.17,0.05)
	var aim := b.solution(point)
	b.step(1.2,aim)
	var reticle := b.trace()
	check(reticle.victim == 1, "reticle tracks a hull")
	var fired := p.muzzle
	b.step(1.0/60.0, {"trigger":true})
	check(b.events.front().kind == "fire" and b.events.front().p.is_equal_approx(fired) and p.kick == 1.0, "fire pose before recoil")
	var found := false
	for i in 130:
		b.step(1.0/60.0)
		for e in b.events:
			if e.kind == "hit" and e.victim == 1:
				found = true
				check(e.damage.has_all(["result","through","parts","spots","entry","end","frame"]), "analysis")
				check(e.damage.parts.size() == e.damage.spots.size(), "one spot per part")
				check(e.damage.frame.scars.is_empty() and t.scars.size() == 1, "analysis retains original appearance")
				check((e.damage.frame.pose * e.damage.entry).distance_to(e.p) < 0.001, "analysis transform")
	check(found and b.hits == 1, "swept collision")
	var center := t.pose * Vector3(0.0,1.50,0.0)
	check(Impact.contact(t,center + Vector3(4,0,0),center).piece == 0, "hull collision")
	center = t.turret * Vector3(0.0,0.71,0.0)
	check(Impact.contact(t,center+Vector3(4,0,0),center).piece == 1, "turret collision")
	center = t.gun * Vector3(0,0,-2.0)
	check(Impact.contact(t,center+Vector3(4,0,0),center).piece == 2, "gun collision")
	var flank := t.pose * Vector3(1.265,0.7,0.0)
	var contact := Impact.contact(t,t.pose * Vector3(4,0.7,0.0),flank)
	check(contact.part == "right", "right track")
	t.live = true
	var shell := {"id":0,"ammo":1,"v":Vector3.LEFT*157.0,"launch":157.0,"charge":1.14}
	var damage := Impact.hit_vehicle(t,contact,shell,b.rng,b.clock)
	check("right" in damage.parts and t.faults.has("right"), "HE disables exposed track")
	b.wreck(t,0,"test")
	b.step(9.1,{})
	check(b.vehicles[1] != t and b.vehicles[1].live and b.vehicles[1].scars.is_empty(), "practice replacement")


func _crowd() -> void:
	var b := Battle.new(Flat.new(),0,1)
	for i in range(2,b.vehicles.size()):
		b.vehicles[i].active = false
	var player := b.vehicles[0]
	var ally := b.vehicles[1]
	var offset := ally.p + Vector2(-34,-100)
	b.order(offset)
	b.step(16.0)
	check(ally.p.distance_to(offset) < 8.0 and b.status().order == offset, "ally order")
	b.order(Vector2.INF)
	b.step(16.0)
	check(ally.p.distance_to(player.p) < 23.0 and not b.status().order.is_finite(), "ally returns")
	ally.p = player.p + Vector2(0,-16)
	ally.ground(b.land,true)
	ally.articulate()
	b.wreck(ally,0,"test")
	var obstruction := ally.p
	b.step(6.0,{"throttle":1.0})
	check(ally.p == obstruction and player.p.y > obstruction.y + 5.95 and player.p.y < obstruction.y + 6.8, "wreck blocks movement")


func _goals() -> void:
	var b := Battle.new(Flat.new(),2,0)
	for v in b.vehicles:
		if v.team == 1:
			v.active = false
			v.live = false
	var p := b.vehicles[0]
	for i in 3:
		p.p = b.objective
		p.ground(b.land,true)
		p.articulate()
		p.stock = [1,2]
		b.step(8.1)
		if i < 2:
			check(b.stage == i + 1 and p.stock[0] > 1, "ordered captures and resupply")
	check(b.result == 1 and b.capture == 1.0, "raid success")
	var d := Battle.new(Flat.new(),1,0)
	d.step(44.0)
	check(d.wave == 2 and d.vehicles[4].active and d.vehicles[5].active, "reinforcement")
	var s := Battle.new(Flat.new(),0,0)
	var goal := s.objective
	s.vehicles[0].p = goal
	s.vehicles[0].ground(s.land,true)
	s.vehicles[0].articulate()
	s.step(1.5)
	check(s.contested and s.capture == 0.0, "contested objective")


func _deterministic() -> void:
	var a := Battle.new(Flat.new(),0,0,1,172)
	var b := Battle.new(Flat.new(),0,0,1,172)
	for i in 800:
		var cmd := {"throttle":0.75, "steer":0.15*sin(i/65.0), "trigger":i % 130 == 0}
		a.step(1.0/60.0,cmd)
		b.step(1.0/60.0,cmd)
	check(a.status() == b.status() and a.sample() == b.sample() and a.events == b.events, "deterministic replay")
