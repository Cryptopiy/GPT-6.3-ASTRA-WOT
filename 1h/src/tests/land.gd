extends SceneTree
const Mission=preload("res://sim/mission.gd")
const Vehicle=preload("res://view/vehicle.gd")
const Land=preload("res://view/landscape.gd")
func _initialize():
	call_deferred("run")
func run():
	var start:=Time.get_ticks_msec()
	var scene:=Node3D.new()
	root.add_child(scene)
	var match_data:=Mission.new()
	var land:=Land.new()
	scene.add_child(land)
	land.make(match_data.field,true)
	var camera:=Camera3D.new()
	scene.add_child(camera)
	camera.current=true
	camera.far=1040
	camera.near=.086
	for t in match_data.units:
		var visual:=Vehicle.new()
		scene.add_child(visual)
		visual.make(t)
		print("unit ",t.id," ",t.position)
	var pc:=match_data.player.position
	var data:=[
		[pc+Vector3(.382,5.14,10.94),pc+Vector3(.14,1.19,-14.8),55.],
		[pc+Vector3(-6.3,2.3,7.8),pc+Vector3(.61,1.21,-1.91),42.],
		[Vector3(1,4.4,57),Vector3(-3,2.4,-24),54.],
		[Vector3(84,6,137),Vector3(52,6.,80),57.],
		[Vector3(25,45,48),Vector3(0,0,-17),65.]]
	for n in data.size():
		camera.position=data[n][0]
		camera.look_at(data[n][1],Vector3.UP)
		camera.fov=data[n][2]
		land.step(0,camera.position,true)
		for i in 6:await process_frame
		await RenderingServer.frame_post_draw
		var t1:=Time.get_ticks_msec()
		for q in 15:await process_frame
		var end:=Time.get_ticks_msec()
		var v:=root.get_texture().get_image()
		v.save_png(ProjectSettings.globalize_path("res://../valley_"+str(n)+".png"))
		print("view ",n," @",t1-start," frame ",(end-t1)/15.," ms, tris ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)," calls ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	quit()
