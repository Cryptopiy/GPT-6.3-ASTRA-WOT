extends SceneTree
const GAME=preload("res://deployment.tscn")
var app
func _initialize()->void:
	if DisplayServer.get_name()=="headless" or not "--qa" in OS.get_cmdline_user_args():
		quit(1)
		return
	call_deferred("run")

func pct(a:Array,f:float)->float:
	return a[clampi(roundi((a.size()-1)*f),0,a.size()-1)]

func phase(label:String,ticks:int,steering:float)->void:
	var wall:=[]
	var cpu:=[]
	var previous:=Time.get_ticks_usec()
	var base:=previous
	var slow:=0
	for i in range(-45,ticks):
		var before:=Time.get_ticks_usec()
		app.scripted={"throttle":1.,"steer":steering*sin(i*.038)}
		for j in 2:app._physics_process(1./60.)
		app._process(1./30.)
		var done:=Time.get_ticks_usec()
		await process_frame
		await RenderingServer.frame_post_draw
		var instant:=Time.get_ticks_usec()
		if i>=0:
			wall.append((instant-previous)*.001)
			if instant-previous>33333:slow+=1
			cpu.append((done-before)*.001)
		else:base=instant
		previous=instant
	wall.sort()
	cpu.sort()
	var speed:=float(ticks)*1000000./float(previous-base)
	print("DRIVE ",label," q",app.cfg.quality," msaa ",root.msaa_3d," frames ",ticks," fps %.2f p50 %.2f p90 %.2f p95 %.2f p99 %.2f >33ms %d CPU p50 %.2f p95 %.2f p99 %.2f pos "%[speed,pct(wall,.5),pct(wall,.9),pct(wall,.95),pct(wall,.99),slow,pct(cpu,.5),pct(cpu,.95),pct(cpu,.99)],app.units[0].p)

func run()->void:
	app=GAME.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.set_process_input(false)
	Engine.max_fps=0
	app.choose_task(3)
	app.start()
	var me=app.sim.vehicles[0]
	me.p=Vector2(-2.,350.)
	me.yaw=0.
	me.ground(app.land,true)
	me.articulate()
	app.units=app.sim.sample()
	app.rig.reset(app.units[0])
	await phase("straight",310,.0)
	await phase("bend",260,.24)
	print("QA_RENDER_COMPLETE")
	app.queue_free()
	await process_frame
	quit(0)
