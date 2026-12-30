extends SceneTree
## QA only. Read the engine's own viewport into a PNG. No desktop capture.
const GAME=preload("res://deployment.tscn")
const OPS=preload("res://director/operation.gd")
var app
var folder:String
var menu_only:=false
var fails:=0
var pictures:=0
var start_time:=Time.get_ticks_msec()
var actual:=Vector2i.ZERO

func _initialize()->void:
	if DisplayServer.get_name()=="headless" or not "--qa" in OS.get_cmdline_user_args():
		push_error("Game render test requires the QA graphics harness.")
		quit(1)
		return
	if AudioServer.get_output_device_list().size()>1 and OS.get_cmdline_args().find("Dummy")<0:
		quit(1)
		return
	folder=ProjectSettings.globalize_path("res://lab/frames/")
	DirAccess.make_dir_recursive_absolute(folder)
	menu_only="--menu-only" in OS.get_cmdline_user_args()
	call_deferred("run")

func turn(n:=2)->void:
	for i in n:
		app._process(1./60.)
		await process_frame
		await RenderingServer.frame_post_draw

func snap(tag:String)->void:
	await turn(2)
	var img:=root.get_texture().get_image()
	if not img or img.is_empty():
		push_error("Empty QA frame")
		fails+=1
		return
	var where:=folder.path_join(tag+".png")
	if img.save_png(where)!=OK:fails+=1
	actual=img.get_size()
	pictures+=1
	print("FRAME ",tag," ",actual," objects ",Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," triangles ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," time ",Time.get_ticks_msec()-start_time)

func drive(n:int,cmd:Dictionary,k:=4)->void:
	app.scripted=cmd
	for i in n:
		app._physics_process(1./60.)
		if i%k==0:app._process(k/60.)
	app.scripted={}

func run()->void:
	start_time=Time.get_ticks_msec()
	app=GAME.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.set_process_input(false)
	if not app.qa or not app.ready_for_input:
		push_error("No QA scene")
		quit(1)
		return
	await turn(3)
	await snap("yard")
	if "--showcase" in OS.get_cmdline_user_args():
		var center:Vector3=app.gallery_state.pose.origin
		for i in 6:
			if i==3:app.change_model()
			if i%3==0:
				app.gallery_state=app.sim.pose_for_display(Vector2(0,103),-.127,.16,.064)
				app._process(.03)
				var point:=center+Vector3(-6.35,2.88,8.55)
				if app.stage:app.stage.tick(.03,point,[app.gallery_state])
				app.camera.fov=37.
				app.camera.look_at_from_position(point,center+Vector3(-1.43,1.35,-1.04))
				for n in 3:
					await process_frame
					await RenderingServer.frame_post_draw
				var frame:=root.get_texture().get_image()
				frame.save_png(folder.path_join("light"+str(i)+".png"))
			else:
				app.gallery_state=app.sim.pose_for_display(Vector2(0,103),PI-.085,(-.16 if i%3==1 else .305),.054)
				app.garage_moved=1.
				app.garage_yaw=-.814 if i%3==1 else .684
				app.garage_el=.142 if i%3==1 else .165
				app.garage_dist=12.1 if i<3 else 12.7
				await snap("nose"+str(i))
			if i%3==2:
				app.garage_yaw=.625
				app.garage_el=.224
				app.garage_dist=9.1
				var heavy:=i>2
				app.gallery_state.scars=[
					{"piece":1,"n":Vector3(-.671,.209,-.712) if heavy else Vector3(-.584,.242,-.775),"p":Vector3(-.970,.679,-.816) if heavy else Vector3(-.949,.679,-.788),"through":true},
					{"piece":0,"n":Vector3(0,.676,-.737) if heavy else Vector3(0,.782,-.623),"p":Vector3(-.024,1.567,-2.605) if heavy else Vector3(-.024,1.52,-2.537),"through":false},
					{"piece":1,"n":Vector3(-.983,.182,0),"p":Vector3(-1.318,.49,.473) if heavy else Vector3(-1.216,.49,.473),"through":true}]
				await snap("scars"+str(i))
		print("QA_RENDER_COMPLETE ",pictures," fail=",fails)
		app.queue_free()
		await process_frame
		quit(fails)
		return
	if not menu_only:
		for z in [260,103]:
			app.gallery_state=app.sim.pose_for_display(Vector2(0,z),-.127,.16,.064)
			app._process(.03)
			var center:Vector3=app.gallery_state.pose.origin
			var point:=center+Vector3(6.5,2.73,8.25)
			if app.stage:app.stage.tick(.03,point,[app.gallery_state])
			app.camera.fov=34.5
			app.camera.look_at_from_position(point,center+Vector3(-1.39,1.64,1.06))
			await process_frame
			await RenderingServer.frame_post_draw
			await process_frame
			await RenderingServer.frame_post_draw
			var shot:=root.get_texture().get_image()
			shot.save_png(folder.path_join("row"+str(z)+".png"))
		app.gallery_state=app.sim.pose_for_display(Vector2(0,260),-.127,.16,.064)
		app.change_model()
		app.garage_yaw=2.32
		app.garage_el=.138
		app.garage_moved=1.
		await snap("yard2")
		app._open(OPS.Screen.MECHANIC)
		await snap("exam")
		app.section.heading=.72
		app.section.elevation=.72
		app.section.zoom_by(1)
		app.book.part=7
		await snap("interior")
		app.book.spatial=false
		app.book.profile=true
		app.book.part=9
		await snap("cutaway")
		app.close_page()
		app.start()
		drive(24,{})
		await snap("heavy_chase")
		app.yard()
		app.change_model()
		app.brief()
		app.chart.place(Vector2(-346,66),0,app.sim,app.land,app.units)
		app.chart.place(Vector2(0,-56),2,app.sim,app.land,app.units)
		await snap("brief")
		app.start()
		drive(36,{})
		await snap("chase")
		app._scope()
		drive(6,{})
		await snap("scope")
		app._scope()
		app.field_panel=true
		await snap("crew")
		app.field_panel=false
		drive(625,{"throttle":1.0})
		await snap("road")
		var anchor:Vector3=app.units[0].pose.origin
		var look:=anchor+Vector3(5,4.4,10.5)
		app.camera.look_at_from_position(look,anchor+Vector3(0.,.4,3.))
		app.ui.visible=false
		for n in 3:
			app.stage.tick(.02,look,app.units)
			await process_frame
			await RenderingServer.frame_post_draw
		var im:=root.get_texture().get_image()
		im.save_png(folder.path_join("prints.png"))
		app.ui.visible=true
		app._battle_key(KEY_Q)
		drive(67,{"brake":true})
		await snap("smoke")
		app.pause_game()
		await snap("pause")
		app._open(OPS.Screen.OPTIONS)
		await snap("settings")
		app.close_page()
		app._open(OPS.Screen.KEYS)
		await snap("help")
		for i in [1,2,3]:
			app.yard()
			app.choose_task(i)
			app.start()
			drive(5,{})
			await snap("task"+str(i))
		app.ui.visible=false
		app.army.visible=false
		app.camera.fov=54.
		var pose:=[Vector3(-13,5.3,30),Vector3(32,4.1,-15),Vector3(-345,6.3,-13),Vector3(-325,9.,-234),Vector3(334,9,-173)]
		var aim:=[Vector3(5,3,-2),Vector3(-20,2,15),Vector3(-294,1.,-8),Vector3(-378,6.,-165),Vector3(281.,8.,-230)]
		for j in pose.size():
			if j>=3:
				pose[j].y=app.land.height(OPS.xz(pose[j]))+6.
				aim[j].y=app.land.height(OPS.xz(aim[j]))+2.5
			app.camera.look_at_from_position(pose[j],aim[j])
			for n in 9:
				app.stage.tick(.1,pose[j],[])
				await process_frame
				await RenderingServer.frame_post_draw
			var pic:=root.get_texture().get_image()
			pic.save_png(folder.path_join("edge"+str(j)+".png"))
		app.ui.visible=true
		app.army.visible=true
		app._scope()
		drive(20,{})
		var loc:Vector3=app.units[1].pose*Vector3(.04,1.17,.0)
		var dir:Vector3=(loc-app.rig.ray_origin).normalized()
		app.rig.pan=atan2(-dir.x,-dir.z)
		app.rig.tilt=asin(dir.y)
		drive(120,{})
		await snap("range")
		drive(1,{"trigger":true})
		await snap("muzzle")
		drive(90,{})
		await snap("strike")
		app.pause_game()
		app.act("examine")
		app.book.select(2)
		app.book.replay_time=1.7
		await snap("analysis3")
		app.act("side")
		await snap("analysis2")
	print("QA_RENDER_COMPLETE ",pictures," fail=",fails)
	app.queue_free()
	await process_frame
	quit(fails)
