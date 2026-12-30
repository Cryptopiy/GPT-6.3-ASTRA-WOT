extends SceneTree
## Graphics timing in the same scene as the player. Warm up, then use a
## monotonic clock and separate per-frame CPU and presentation intervals.
const GAME=preload("res://deployment.tscn")
var app
var start:=Time.get_ticks_msec()
var total:=0

func _initialize()->void:
	if DisplayServer.get_name()=="headless" or not "--qa" in OS.get_cmdline_user_args():
		quit(1)
		return
	call_deferred("run")

func pct(a:Array,f:float)->float:
	return a[clampi(roundi(a.size()*f),0,a.size()-1)]

func phase(label:String,ticks:int,dynamic:=false)->void:
	var wall:=[]
	var cpu:=[]
	var gpu:=[]
	var triangles:=[]
	var calls:=[]
	var previous:=Time.get_ticks_usec()
	var speed:=0.
	var base:=previous
	for i in range(-9,ticks):
		var before:=Time.get_ticks_usec()
		if dynamic:
			app.scripted={"throttle":1.,"steer":.0}
			for j in 2:app._physics_process(1./60.)
		app._process(1./30.)
		var done:=Time.get_ticks_usec()
		await process_frame
		await RenderingServer.frame_post_draw
		var instant:=Time.get_ticks_usec()
		if i>=0:
			wall.append((instant-previous)*.001)
			cpu.append((done-before)*.001)
			gpu.append((instant-done)*.001)
			triangles.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		else:base=instant
		previous=instant
	total+=ticks
	wall.sort()
	cpu.sort()
	gpu.sort()
	calls.sort()
	triangles.sort()
	speed=float(ticks)*1000000./float(previous-base)
	print("BENCH ",label," q",app.cfg.quality," ",ticks," FPS %.1f ms median %.2f p90 %.2f cpu %.2f other %.2f calls %d tri %d"%[speed,pct(wall,.5),pct(wall,.9),pct(cpu,.5),pct(gpu,.5),pct(calls,.5),pct(triangles,.5)])

func run()->void:
	app=GAME.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.set_process_input(false)
	Engine.max_fps=0
	if not app.qa or not app.ready_for_input:
		push_error("No QA scene")
		quit(1)
		return
	print("RENDER ",root.size," ",root.scaling_3d_scale," ",root.msaa_3d)
	await phase("yard",34)
	app.start()
	await phase("idle",42)
	await phase("drive",62,true)
	app.ui.visible=false
	await phase("noUI",36)
	app.army.visible=false
	await phase("noModels",36)
	app.stage.visible=false
	await phase("blank",22)
	app.stage.visible=true
	app.army.visible=true
	app.ui.visible=true
	root.msaa_3d=Viewport.MSAA_DISABLED
	await phase("noMSAA",48,true)
	root.scaling_3d_scale=.78
	await phase("small",52,true)
	app._scope()
	await phase("scope",38)
	app._scope()
	app.cfg.quality=0
	app.apply_options(true)
	await phase("lite",56,true)
	app.cfg.quality=2
	app.apply_options(true)
	await phase("high",38,true)
	print("QA_RENDER_COMPLETE ",total," ms=",Time.get_ticks_msec()-start)
	app.queue_free()
	await process_frame
	quit(0)
