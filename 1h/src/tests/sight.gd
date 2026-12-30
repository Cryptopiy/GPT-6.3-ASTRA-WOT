extends SceneTree
const Mission=preload("res://sim/mission.gd")
const Vehicle=preload("res://view/vehicle.gd")
const Land=preload("res://view/landscape.gd")
const Effects=preload("res://view/effects.gd")
const Sight=preload("res://view/observer.gd")
func _initialize():
	call_deferred("run")
func run():
	var scene:=Node3D.new()
	root.add_child(scene)
	var game:=Mission.new()
	var land:=Land.new()
	scene.add_child(land)
	land.make(game.field,true)
	var fx:=Effects.new()
	scene.add_child(fx)
	fx.make()
	var cam:=Camera3D.new()
	scene.add_child(cam)
	cam.current=true
	var eye:=Sight.new(cam)
	var crew:=[]
	for t in game.units:
		var visual:=Vehicle.new()
		scene.add_child(visual)
		visual.make(t)
		crew.append(visual)
	crew[1].visible=false
	land.step(.1,game.player.position,true)
	var dt:=1.0/60.0
	var t1:=Time.get_ticks_msec()
	for n in 185:
		if n%20==0:print("step ",n)
		if n==16:eye.reset(game)
		if n==36:eye.scope(1,game)
		if n==51:eye.scope(0,game)
		if n<16:eye.menu(dt,game)
		else:
			crew[1].visible=true
			crew[0].visible=eye.zoom==0
			eye.advance(dt,game)
			game.advance(dt,{"yaw":eye.aim_yaw,"pitch":eye.aim_pitch,"gas":int(n>84),"fire":n==60,"smoke":n==134})
		for evt in game.events:
			fx.event(evt)
			print(n," ",evt.type)
		game.events.clear()
		for ob in crew:ob.sync(dt,ob.model.position.distance_to(cam.position))
		fx.advance(dt,game,n>15)
		land.step(dt,cam.position)
		await process_frame
		if n in [14,31,45,63,80,176]:
			RenderingServer.force_draw(false)
			print("view ",n," fov ",cam.fov," d ",eye.metre," target ",eye.target," az ",eye.yaw," elapsed ",Time.get_ticks_msec()-t1)
			root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../focus_"+str(n)+".png"))
	quit()
