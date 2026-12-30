extends "res://lab/engage.gd"
## Exercise the real visor and simulation without loading scenery, meshes or sound.
const Command=preload("res://command.gd")
const Flat=preload("res://forces/lab/flat.gd")

# The 2D inspection view uses the same tabs and records, without the mesh bank.
class DiagramBook extends Command.Journal:
	func open(after:bool,s:Dictionary)->void:
		super.open(after,s)
		spatial=false

func _start(mode:int,car:int)->void:
	app.cfg.mission=mode
	app.cfg.model=car
	app.cfg.hints=true
	app.cfg.colourblind=false
	app.screen=M.SORTIE
	app.message_time=0.
	app.sim=Command.Fight.new(Flat.new(),mode,car)
	app.units=app.sim.sample()
	app.stats=app.sim.status()
	app.rig.reset(app.units[0])
	app.book.reset(app.units[0].pose.origin)
	app.ready_for_input=true

func _look(at:Vector3,scope:int)->void:
	var rig:Command.Sight=app.rig
	rig.scope=scope
	for i in 5:
		rig.sight_cooldown=0.
		rig.advance(0.,app.units[0],app.sim.land,app.sim)
		var dir:=rig.ray_origin.direction_to(at)
		rig.pan=atan2(-dir.x,-dir.z)
		rig.tilt=asin(dir.y)

func _advance(dt:float,cmd:Dictionary={})->void:
	app.sim.step(dt,cmd)
	app.units=app.sim.sample()
	app.stats=app.sim.status()
	app.book.step(dt,app.units[0])
	for e in app.sim.events:app.book.remember(e,app.units,app.stats.clock)

func _fire(at:Vector3,victim:int)->void:
	var aim:Dictionary=app.sim.solution(at)
	_advance(maxf(1.2,app.units[0].loading+.3),aim)
	test(app.sim.trace().victim==victim,"predicted contact")
	aim.trigger=true
	_advance(1./60.,aim)
	_advance(1.3)
	var struck:=false
	for e in app.sim.events:
		if e.kind=="hit" and e.id==0 and e.victim==victim:struck=true
	test(struck,"actual impact "+str(victim))
	_look(at,1)

func _shown(text:String)->bool:
	for item in ui.debug_shapes:
		if item.msg==text:return true
	return false

func _inspect_hit()->void:
	key(KEY_ESCAPE)
	await draw(M.BREAK,"pause")
	key(KEY_X)
	await draw(M.MECHANIC,"journal")
	click("book_2")
	await draw(M.MECHANIC,"outgoing")
	test(app.book.type==2 and app.book.current().id==1,"Esc → X → По целям")
	test(not app.book.outgoing.is_empty() and _shown(app.book.outgoing[0].hit.result),"shot details")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	await range_page("resume")

func _practice(car:int)->void:
	var before:=career_totals()
	_start(3,car)
	var original=app.sim.vehicles[1]
	var spot:Vector3=original.pose*Vector3(.45,1.17,0.)
	_look(spot,0)
	await range_page("fresh")
	key(KEY_H)
	test(not app.cfg.hints,"H off")
	await range_page("hidden")
	key(KEY_H)
	test(app.cfg.hints,"H on")
	_fire(Vector3(350,0,262),-1)
	test(app.stats.shots==1 and app.stats.hits==0 and app.stats.kills==0,"miss")
	await range_page("miss")
	_fire(spot,1)
	test(original.live and original.blaze>0. and not original.faults.is_empty(),"damaged live target")
	test(app.stats.shots==2 and app.stats.hits==1 and app.stats.kills==0,"one hit, no loss")
	await range_page("penetration")
	test(_shown("Пробитие"),"penetration card")
	await _inspect_hit()
	# Aim away while the fire burns. The kill arrives without a second hit.
	_look(spot+Vector3.RIGHT*30.,2)
	test(app.rig.look_contact.victim!=1,"lost sight of target")
	_advance(original.blaze-.05)
	test(original.live and app.stats.kills==0,"no premature kill")
	await range_page("off target")
	_advance(.1)
	test(not original.live and app.stats.hits==1 and app.stats.kills==1,"delayed loss")
	await range_page("loss")
	_fire(spot,1)
	test(app.stats.shots==3 and app.stats.hits==1 and app.stats.kills==1,"wreck uncounted")
	await range_page("wreck")
	test(_shown("Остов машины") and not _shown("Выведен из боя"),"wreck card")
	_advance(original.life_end+9.-app.stats.clock-.05)
	test(not app.units[1].live,"wreck until respawn")
	await range_page("before respawn")
	_advance(.1)
	test(app.sim.vehicles[1]!=original and app.units[1].live,"target replaced")
	test(app.stats.hits==1 and app.stats.kills==1,"replacement preserves score")
	await range_page("respawn")
	_fire(spot,1)
	test(app.stats.hits==2,"replacement counts again")
	await range_page("new target")
	for ammo in [1,0]:
		key(KEY_2 if ammo else KEY_1)
		_advance(1./60.,app._controls())
		test(app.units[0].ammo==ammo,"shell key "+str(ammo+1))
	app.cfg.tally(app.sim.status())
	test(career_totals()==before,"practice preserves prior career")

func _warning(expected:bool,note:String)->void:
	await draw(M.SORTIE,note)
	var count:=0
	var range_text:=false
	for item in ui.debug_shapes:
		if "Сведи кольца" in item.msg or "По целям" in item.msg or "Попадания" in item.msg:range_text=true
		if "СОЮЗНИК" in item.msg:
			count+=1
			var r:Rect2=item.rect
			test(item.msg=="СОЮЗНИК В ПРИЦЕЛЕ" and absf(r.get_center().x-ui.mid.x)<1.,note+" centered warning")
			test(r.position.y>ui.mid.y-122. and r.end.y<ui.mid.y-90.,note+" between zoom and sight")
	test(count==int(expected),"ally warning "+note)
	test(not range_text,"no range cues "+note)

func _allies()->void:
	_start(1,0)
	var wing=app.sim.vehicles[1]
	var at:Vector3=wing.pose*Vector3(0,1.1,0)
	_look(app.sim.vehicles[2].pose*Vector3(0,1.1,0),1)
	await _warning(false,"enemy")
	for scope in 3:
		_look(at,scope)
		test(app.rig.look_contact.victim==1,"ally in view")
		app.rig.look_contact.erase("victim")
		await _warning(true,"geometry "+str(scope))
		_look(at+Vector3.UP*6.,scope)
		app.rig.look_contact.victim=1
		await _warning(false,"stale contact "+str(scope))
	_look(at,1)
	app.sim.land.wall=(at.z+app.rig.ray_origin.z)*.5
	_look(at,1)
	test(app.rig.look_contact.kind=="stone","blocked view")
	await _warning(false,"cover")
	app.sim.land.wall=-INF
	app.sim.clouds.append({"p":at.lerp(app.rig.ray_origin,.5),"r":3.,"life":5.})
	_look(at,1)
	test(app.rig.look_contact.kind=="smoke","smoke screens ally")
	await _warning(false,"smoke")
	app.sim.clouds.clear()
	_look(wing.turret*Vector3(0,.55,0),1)
	await _warning(true,"ally turret")
	_look(at,1)
	# Between sight updates the ally moves away, then crosses out of the ray.
	var axis:Vector2=app.units[0].p.direction_to(wing.p)
	for offset in [axis*.5,axis.orthogonal()*7.]:
		wing.p+=offset
		wing.ground(app.sim.land,true)
		wing.articulate()
		app.units[1]=wing.snapshot()
		await _warning(offset.length()<1.,"moving "+str(offset))
	_look(wing.pose*Vector3(0,1.1,0),1)
	app.cfg.colourblind=true
	key(KEY_H)
	await _warning(true,"hints off")
	key(KEY_C)
	await _warning(false,"free look")
	key(KEY_C,false)
	app.rig.stop_free()
	wing.active=false
	app.units[1]=wing.snapshot()
	await _warning(false,"inactive")
	wing.active=true
	app.sim.wreck(wing,2,"Испытание")
	app.units=app.sim.sample()
	await _warning(false,"allied wreck")

func _results()->void:
	_start(1,0)
	var target=app.sim.vehicles[2]
	target.role="dummy"
	_fire(target.pose*Vector3(.45,1.17,0),2)
	_fire(Vector3(0.,0.,-177.),-1)
	app.sim.wreck(app.sim.vehicles[0],3,"Машина потеряна")
	_advance(1./60.)
	test(app.stats.result==2 and app.stats.hits==1 and app.stats.shots==2,"combat result")
	app.screen=M.RESULT
	await draw(M.RESULT,"summary")
	result_columns()
	app.screen=M.RECORD
	await draw(M.RECORD,"career")
	test(_shown("Попадания") and _shown("Выведено из боя"),"career headings")
	test(_shown("4 / 7") and _shown("2"),"only previous combat results")

func _long_score()->void:
	# Exercise a wide font and long totals separately from the live-fire checks.
	var normal:Font=ui.strong
	ui.strong=ui._system(["DejaVu Sans","Arial"],650)
	app.sim.shots=20000
	app.sim.hits=12345
	app.sim.kills=4321
	app.stats=app.sim.status()
	await range_page("stress")
	ui.strong=normal

func run()->void:
	# Leave Command outside the tree so its resource-heavy _ready doesn't run.
	app=Command.new()
	app.qa=true
	app.cfg.initialize(true)
	app.cfg.mission=1
	app.cfg.tally({"shots":7,"hits":4,"kills":2,"clock":93.,"result":1})
	app.book=DiagramBook.new()
	app.audio=Command.Sound.new()
	app.add_child(app.audio)
	app.section=Command.XRay.new()
	app.add_child(app.section)
	app.camera=Camera3D.new()
	root.add_child(app.camera)
	app.rig=Command.Sight.new(app.camera)
	ui=Command.UI.new()
	app.ui=ui
	ui.game=app
	ui.debug=true
	root.add_child(ui)
	for view in [Vector2(960,540),Vector2(1920,810)]:
		await size_at(view)
		for car in 2:await _practice(car)
		await _long_score()
		await _results()
		await _allies()
		print("HUD ",view," pages=",pages," failures=",failures)
	print("HUD LABEL REVIEW ",issues.size()," ",str(issues.keys()).left(500))
	test(issues.is_empty(),"label bounds and intersections")
	print("HUD ",checks-failures,"/",checks)
	ui.queue_free()
	app.camera.queue_free()
	app.free()
	await process_frame
	quit(1 if failures>0 else 0)
