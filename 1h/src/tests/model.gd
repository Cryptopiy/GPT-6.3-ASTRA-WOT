extends SceneTree
const Tank=preload("res://sim/unit.gd")
const Vehicle=preload("res://view/vehicle.gd")
func _initialize():
	call_deferred("run")
func run():
	var world:=Node3D.new()
	root.add_child(world)
	var sky:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("505864")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("c1cce2")
	env.ambient_light_energy=.56
	sky.environment=env
	world.add_child(sky)
	var sun:=DirectionalLight3D.new()
	world.add_child(sun)
	sun.rotation_degrees=Vector3(-49,34,0)
	sun.light_color=Color("ffe4c2")
	sun.light_energy=1.53
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=32
	var floor_node:=MeshInstance3D.new()
	var pm:=PlaneMesh.new()
	pm.size=Vector2(90,90)
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("6d6f62")
	floor_node.mesh=pm
	floor_node.material_override=mat
	world.add_child(floor_node)
	var camera:=Camera3D.new()
	world.add_child(camera)
	camera.current=true
	camera.fov=36
	var t=Tank.new(0,0,Vector2.ZERO,0)
	t.position=Vector3.ZERO
	t.normal=Vector3.UP
	t.drive.turret=-.21
	t.drive.elevation=.032
	t.update_pose()
	var model:=Vehicle.new()
	world.add_child(model)
	model.make(t)
	for n in 2:
		camera.position=[Vector3(8.1,4.85,6.1),Vector3(-7.4,3.1,-10.2)][n]
		camera.look_at(Vector3(0,1.42,-.52),Vector3.UP)
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		print("capture ",n," ",root.get_visible_rect())
		var img:=root.get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path("res://../test_vehicle"+str(n)+".png"))
	quit()
