extends SceneTree
# Non-interactive end-to-end checks. No mouse capture, sound output, or preference writes.
var errors:=0
var checks:=0
var world
func _initialize()->void:
	call_deferred("run")
func ensure(ok:bool,message:String)->void:
	checks+=1
	if not ok:
		printerr("FAIL ",message)
		errors+=1
func page_wait()->void:
	await process_frame
	await process_frame
func check_rows(expected:int)->void:
	ensure(world.ui.buttons.size()==expected,"page %s buttons %s instead of %s"%[world.page,world.ui.buttons.size(),expected])
	for row in world.ui.buttons:
		ensure(Rect2(Vector2.ZERO,world.ui.canvas).encloses(row.box),"bounds "+str(row))
		ensure(world.ui.point_at(row.box.get_center()*world.ui.factor)==row.action,"pointer "+str(row.action))
func run()->void:
	ensure("--iv-check" in OS.get_cmdline_user_args(),"test flag")
	if errors:
		quit(1)
		return
	world=load("res://battle.tscn").instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	# The headless display otherwise uses a square virtual canvas.
	world.ui.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	world.ui.size=Vector2(1440,810)
	await page_wait()
	print("Device ",DisplayServer.get_name()," logical ",root.get_visible_rect().size," canvas ",world.ui.canvas," buttons ",world.ui.buttons.size())
	check_rows(12)
	for sz in [Vector2(1280,960),Vector2(1280,720),Vector2(960,540),Vector2(1920,810)]:
		world.ui.size=sz
		await page_wait()
		check_rows(12)
	world.ui.size=Vector2(1440,810)
	world.choose("garage")
	await page_wait()
	ensure(world.active.player.body_type==1 and world.active.player.gear.count()==4 and world.active.player.frontal>1. and world.active.player.drive.reload_time>4.7,"switch to heavy tank")
	world.choose("garage")
	await page_wait()
	ensure(world.active.player.body_type==0 and world.active.player.gear.count()==4,"switch to medium")
	world.choose("help")
	await page_wait()
	check_rows(1)
	world.choose("back")
	world.choose("settings")
	await page_wait()
	check_rows(13)
	world.choose("quality")
	world.choose("lowersense")
	world.choose("prevlevel")
	ensure(not world.pretty and world.level==0 and world.sensitivity<1.0, "option changes")
	world.choose("back")
	world.choose("mission2")
	world.choose("deploy")
	await page_wait()
	ensure(world.page==1 and world.active.units.size()==6,"range")
	world.status_panel=true
	await page_wait()
	world.status_panel=false
	world.show_map=true
	await page_wait()
	world.show_map=false
	world.sight.scope(1,world.active)
	for i in 18:world._physics_process(1./60)
	await page_wait()
	world.sight.scope(2,world.active)
	world.override_input={"gas":1.,"fire":true}
	for i in 80:world._physics_process(1./60)
	await page_wait()
	ensure(world.active.shots==1 and world.active.player.distance_driven>0,"hold fire, movement")
	world.sight.scope(0,world.active)
	world.override_input={"smoke":true}
	world._physics_process(1./60)
	await page_wait()
	ensure(world.active.grenades==2 and world.active.clouds.size()==3,"smoke")
	world.pause_battle()
	var time:float=world.active.clock
	for i in 35:world._physics_process(1./60)
	await page_wait()
	check_rows(7)
	ensure(world.active.clock==time,"pause freezes simulation")
	world.choose("help")
	world.back()
	ensure(world.page==2,"nested back")
	world.back()
	ensure(world.page==1,"resume")
	world.override_input={}
	world.choose("nextlevel")
	ensure(world.level==1, "return to normal difficulty")
	world.start_mode(0)
	await page_wait()
	var aimed:int=world.sight.target
	var dist:float=world.sight.metre
	world.sight.scope(1,world.active)
	world._physics_process(1./60.)
	ensure(aimed==2 and world.sight.target==aimed and absf(world.sight.metre-dist)<3.,"retained target")
	world.sight.scope(0,world.active)
	for i in 8000:
		world._physics_process(1./60.)
		if world.page==3:break
	await page_wait()
	ensure(world.page==3 and world.active.state==2,"normal loss")
	check_rows(3)
	world.choose("restart")
	ensure(world.page==1 and world.active.player.gear.count()==4 and world.active.player.live(),"retry")
	world.pause_battle()
	world.choose("home")
	await page_wait()
	ensure(world.page==0 and world.cars.size()==1,"return to menu")
	check_rows(12)
	print("FLOW ",checks-errors,"/",checks)
	quit(1 if errors else 0)
