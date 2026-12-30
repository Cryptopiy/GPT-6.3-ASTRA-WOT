extends "res://lab/pictures.gd"
const S=preload("res://valley/scenery.gd")
func frame(label:String)->void:
	for j in 2:
		await process_frame
		await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.save_png(folder.path_join(label+".png"))!=OK:fails+=1
	pictures+=1
	print("SHOT ",label," ",img.get_size())

func scene_at(q:S,side:float)->void:
	var center:=Vector3(q.p.x,q.y,q.p.y)
	var axis:=Vector3(q.v.x,0,q.v.y)*side
	var across:=Vector3(q.u.x,0,q.u.y)
	var eye:=center+axis*(q.size.y+9.)+across*6.2+Vector3.UP*4.3
	app.ui.visible=false
	app.camera.fov=43.
	app.camera.look_at_from_position(eye,center+Vector3.UP*1.37)
	app.stage.tick(1./60.,eye,[])
	await frame("standing")
	app.land.impact({"id":q.id,"p":center+axis*q.size.y+Vector3.UP,"kind":"wood","n":axis},3.,-axis)
	for j in 144:
		app.stage.tick(1./60.,eye,[])
		app.effects.tick(1./60.,app.camera,[],[],[],app.land,false)
		if j==26:await frame("splitting")
		if j==48:await frame("falling")
	await frame("ruin")

func run()->void:
	app=GAME.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.set_process_input(false)
	Engine.max_fps=0
	app.choose_task(3)
	await turn(3)
	await snap("yard")
	app.start()
	drive(36,{})
	await snap("chase")
	app._scope()
	drive(3,{})
	await snap("scope")
	app._scope()
	var me=app.sim.vehicles[0]
	me.p=Vector2(40.,38.)
	me.yaw=0.
	me.speed=0.
	me.ground(app.land,true)
	me.articulate()
	app.units=app.sim.sample()
	app.rig.reset(app.units[0])
	drive(181,{"throttle":1.},2)
	await snap("ford")
	drive(122,{"throttle":1.},2)
	await snap("deep")
	drive(171,{"throttle":-1.},2)
	drive(226,{"throttle":-1.},2)
	await snap("recovery")
	app.sim.clouds=[{"p":me.pose.origin+Vector3.UP*2.,"r":12.,"id":0,"life":12.}]
	drive(5,{})
	await snap("veil")
	app.sim.clouds.clear()
	app.effects.visible=false
	for q in app.land.props:
		if q.kind==S.SHED and not q.down:
			var test:Vector2=q.p+q.v*(q.size.y+9.)+q.u*6.2
			if not app.land.is_free(test,3.) or q.id==44:continue
			app.effects.visible=true
			print("SHED id ",q.id," ",q.p)
			await scene_at(q,1.)
			break
	print("QA_RENDER_COMPLETE ",pictures," errors=",fails)
	app.queue_free()
	await process_frame
	quit(0 if fails==0 and pictures>=10 else 1)
