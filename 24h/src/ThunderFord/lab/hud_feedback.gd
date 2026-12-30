extends "res://lab/first_run.gd"
## godot --headless --path . --script res://lab/hud_feedback.gd
## Uses the real visor, input, atlas and terrain without the 3D or sound banks.
const VIEWS:=[Vector2(1024,576),Vector2(1280,720),Vector2(1440,810),Vector2(1600,900),Vector2(1920,1080)]
var shots:=false

func _page(label:String)->void:
	var before:int=app.units[0].hash()
	await draw(M.SORTIE,label)
	test(app.units[0].hash()==before,label+" changed player snapshot")
	test(ui.mini_box()==Rect2(ui.width-246.,ui.height-242.,206.,206.),"minimap footprint")
	for item in ui.debug_shapes:
		var r:Rect2=item.rect
		test(ui.page.grow(1.).encloses(r),label+" cropped "+item.msg)
		if not app.planning:
			test(not r.intersects(Rect2(ui.mid-Vector2(24,18),Vector2(48,36))),label+" text over sight")
		if item.msg in ["ЗАТОПЛЕНИЕ","ГЛУБОКАЯ ВОДА","Двигайся к берегу"]:
			test(r.end.y<(ui.chart_box().position.y-6. if app.planning else ui.mid.y-174.),"water clearance")
	if shots and label in ["chase","loading","smoke","danger","map","crew","reverse","practice"]:
		await RenderingServer.frame_post_draw
		var frame:=root.get_texture().get_image()
		test(frame!=null and frame.get_size()==root.size,"readback")
		if frame: test(frame.save_png("user://%d-%s.png"%[root.size.x,label])==OK,"PNG")

func _exercise(view:Vector2,model:int)->void:
	await size_at(view)
	app.cfg.mission=0
	app.cfg.model=model
	app.cfg.hints=true
	app.cfg.colourblind=model==1
	app.cfg.show_fps=false
	app.start(false)
	var s:Dictionary=app.units[0]
	var rig:Command.Sight=app.rig
	rig.shake_amount=0.
	rig.advance(0.,s,app.land,app.sim)
	await _page("chase")
	for name in ["ПЕРЕПРАВА","ББ","ОФ","Q","F","N","X",Ops.VEHICLES[model]]:
		test(_shown(name),"missing "+name)
	test(not _shown("ЗАТОПЛЕНИЕ") and not _shown("ГЛУБОКАЯ ВОДА"),"missing water fields")
	test("Карта без паузы" in _line(ui.height-42.,ui.height),"map reminder")
	test(ui._drive_gear(-2.)=="R" and ui._drive_gear(0.)=="N","neutral and reverse")
	test(ui._drive_gear(1.)=="1" and ui._drive_gear(12.)=="5","speed bands")
	var bore:Vector2=ui._bore(s)
	test(bore.is_finite() and bore.distance_to(ui.to_screen(rig.reticle_position))<.01,"actual bore")
	var skew:=s.duplicate(true)
	skew.direction=skew.direction.rotated(Vector3.UP,.04)
	test(ui._bore(skew).distance_to(bore)>12.,"bore independent of view and predicted impact")
	skew.direction=-s.direction
	test(not ui._bore(skew).is_finite(),"bore behind camera")
	s.loading=.42*s.cycle
	s.ready=false
	s.speed=5.75
	s.depth=.4
	s.flood=0.
	s.smoke_wait=4.1
	await _page("loading")
	test(is_equal_approx(ui._loaded(s),.58) and _shown("5 с"),"reload arc and smoke cooldown")
	test(not _shown("Двигайся к берегу"),"shallow water")
	s.loading=0.
	s.ready=true
	s.speed=-2.
	s.ammo=1
	s.turn=deg_to_rad(32.)
	s.depth=1.8
	await _page("reverse")
	test(_shown("R") and _shown("-32°") and _shown("ГЛУБОКАЯ ВОДА"),"turn, gear, caution")
	test(not _shown("ЗАТОПЛЕНИЕ") and not _shown("10,0 с"),"depth cannot start a clock")
	s.turn=0.
	key(KEY_SHIFT)
	key(KEY_PAGEUP)
	test(rig.scope==1 and not rig.range_auto,"manual sight")
	app.sim.clouds.append({"p":rig.ray_origin+rig.gaze*9.,"r":4.,"life":8.})
	rig.sight_cooldown=0.
	rig.advance(0.,s,app.land,app.sim)
	test(rig.look_contact.get("kind")=="smoke","real smoke contact")
	s.depth=0.
	await _page("smoke")
	test(_shown("Завеса") and _shown("Дым") and _shown("%d м"%roundi(rig.zero)),"smoke and manual range")
	test(_bounds("Дым").get_center().distance_to(ui.mid)<120.,"smoke replaces range in sight")
	key(KEY_H)
	key(KEY_V)
	rig.change_scope(2,s)
	rig.advance(0.,s,app.land,app.sim)
	s.depth=2.65
	s.flooded=true
	s.faults={"motor":3.,"right":4.,"ring":1.}
	s.blaze=4.
	s.crew[2]=-1
	s.ready=false
	s.loading=s.cycle*.5
	app.cfg.show_fps=true
	for sample in [[.01,"10,0 с"],[2.75,"7,3 с"],[9.99,"0,1 с"],[10.,"0,0 с"],[11.,"0,0 с"]]:
		s.flood=sample[0]
		await _page("danger" if sample[0]==2.75 else "water")
		test(_shown(sample[1]) and _shown("Двигайся к берегу") and _shown("ЗАТОПЛЕНИЕ"),"time left "+sample[1])
		test(_shown("ПОЖАР") and _shown("АВТО") and not app.cfg.hints,"independent alerts")
	s.flood=8.4
	key(KEY_M)
	await _page("map")
	test(app.planning and _shown("1,6 с") and button("fold").x>0.,"water with live map")
	key(KEY_M)
	key(KEY_X)
	await _page("crew")
	test(app.field_panel and _shown("Двигатель") and _shown("1,6 с"),"crew panel and flood coexist")
	key(KEY_X)
	key(KEY_SHIFT)
	s.flooded=false
	s.depth=.31
	await _page("drain")
	test(_shown("ОТКАЧКА ВОДЫ") and not _shown("ЗАТОПЛЕНИЕ") and not _shown("1,6 с"),"recovery cancels countdown")
	s.depth=0.
	s.flood=0.
	s.blaze=0.
	s.bottles=0
	s.smoke=0
	key(KEY_C)
	await _page("free")
	test(_shown("СВОБОДНЫЙ ОБЗОР") and not _shown("ЗАТОПЛЕНИЕ"),"water clears on exit")
	test(not _shown("Q") and not _shown("F"),"empty consumables")
	key(KEY_C,false)
	app.sim.clouds.clear()
	app.cfg.hints=true
	for mission in [1,2,3]:
		app.cfg.mission=mission
		app.start(false)
		await _page("practice" if mission==3 else "objective")
		test(_shown(Ops.MODES[mission].to_upper()),"mission heading")
		if mission==3:test(_shown("∞"),"practice ammunition")

func run()->void:
	shots="--shots" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
	_set_up()
	app.land=Command.Land.new()
	app.chart.setup(app.land)
	_launch()
	test(app.chart.map!=null,"supplied atlas")
	for i in VIEWS.size():
		await _exercise(VIEWS[i],i%2)
		print("HUD FEEDBACK ",VIEWS[i]," pages=",pages," failures=",failures)
	for problem in issues.keys().slice(0,12):prints(problem,issues[problem])
	test(issues.is_empty(),"bounds and label intersections")
	print("HUD FEEDBACK ",checks-failures,"/",checks," issues=",issues.size()," shots=",shots)
	ui.queue_free()
	app.camera.queue_free()
	app.free()
	await process_frame
	quit(int(failures>0))
