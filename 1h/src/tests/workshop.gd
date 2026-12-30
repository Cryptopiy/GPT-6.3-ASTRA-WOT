extends SceneTree
## Synthetic Godot events only. Never inject keys into a desktop or load user settings.
const Field=preload("res://sim/field.gd")
const Gun=preload("res://sim/gunnery.gd")
const Mission=preload("res://sim/mission.gd")
var app
var failed:=0
var checks:=0
func check(ok:bool,desc:String)->void:
	checks+=1
	if not ok:
		printerr("FAIL ",desc)
		failed+=1
func _initialize()->void:call_deferred("run")
func key(k:Key)->void:
	var event:=InputEventKey.new()
	event.physical_keycode=k
	event.pressed=true
	app._input(event)
func pointer(p:Vector2,button:MouseButton,press:=true,shift:=false)->void:
	var ev:=InputEventMouseButton.new()
	ev.position=p*app.ui.factor
	ev.button_index=button
	ev.pressed=press
	ev.shift_pressed=shift
	app._input(ev)
func move(p:Vector2)->void:
	var ev:=InputEventMouseMotion.new()
	ev.position=p*app.ui.factor
	app._input(ev)
func run()->void:
	if not "--iv-check" in OS.get_cmdline_user_args():
		quit(1)
		return
	app=load("res://battle.tscn").instantiate()
	root.add_child(app)
	app.set_physics_process(false)
	app.set_process(false)
	app.ui.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	for sz in [Vector2(960,540),Vector2(1280,960),Vector2(1440,810),Vector2(1920,810)]:
		app.ui.size=sz
		await paint()
		key(KEY_X)
		await paint()
		check(app.page==6 and app.previous==0,"menu workshop "+str(sz))
		check(app.ui.buttons.size()==30,"13 rows + 14 points + 3 buttons")
		for row in app.ui.buttons:
			check(Rect2(Vector2.ZERO,app.ui.canvas).encloses(row.box),"bounds "+row.action)
		for i in 13:
			key(KEY_DOWN)
			check(app.part_id==(i+1)%13,"keyboard loop")
		key(KEY_W)
		check(app.part_id==12,"reverse wrap")
		pointer(Vector2.ZERO,MOUSE_BUTTON_WHEEL_DOWN)
		check(app.part_id==0,"wheel")
		for side in 2:
			for id in 13:
				for point in 2:
					var row:Dictionary=app.ui.buttons[id+13*point]
					move(row.box.get_center())
					check(app.ui.hovered==row.action,"hover "+str(id)+" diagram "+str(point)+" side "+str(side))
					pointer(row.box.get_center(),MOUSE_BUTTON_LEFT)
					check(app.part_id==id,"select "+str(id)+" diagram "+str(point)+" side "+str(side))
			key(KEY_UP)
			check(app.ui.hovered.is_empty() and app.part_id==11,"keyboard selection after cursor")
			key(KEY_Z)
			await paint()
			check(app.side_view==(side==0),"projection")
		key(KEY_TAB)
		await paint()
		check(app.vehicle==1 and app.active.player.body_type==1 and app.page==6,"garage remains open")
		key(KEY_TAB)
		key(KEY_ESCAPE)
		await paint()
		check(app.vehicle==0 and app.page==0,"back to menu")
	app.ui.size=Vector2(1440,810)
	app.start_mode(0)
	var game:Mission=app.active
	key(KEY_ESCAPE)
	key(KEY_X)
	for i in 24:
		game.player.drive.turret=game.player.drive.yaw+float(i)*TAU/24.
		game.player.drive.elevation=[0.,.17,-.07][i%3]
		for side in 2:
			await paint()
			var valid:=true
			for j in 13:
				var ref:Dictionary=app.ui.buttons[13+j]
				if app.ui.point_at(ref.box.get_center()*app.ui.factor)!=ref.action:valid=false
			check(valid,"all points selectable at angle %d, side %d"%[i,side])
			key(KEY_Z)
	key(KEY_X)
	key(KEY_ESCAPE)
	var p:=game.player
	var point:=p.deck*Vector3(-1.43,.49,.12)
	for i in 8:
		game.clock=5.+i*3.
		p.drive.turret=p.drive.yaw+float(i)*.33
		p.update_pose()
		var hit:={"target":0,"point":point,"normal":Vector3.LEFT,"plate":Vector3.LEFT,"zone":Gun.Zone.TRACK}
		var shot:={"who":2,"v":Vector3.RIGHT*120.,"start":point+Vector3.LEFT*60.,"ammo":0,"scale":1.,"bounced":false,"counted":false}
		game._impact(hit,shot)
	game.events.clear()
	check(game.hits_taken.size()==6 and game.hits_taken[5].time==11. and game.hits_taken[0].time==26.,"keep last six")
	check(p.gear.broken(4),"physical state")
	key(KEY_ESCAPE)
	key(KEY_X)
	await paint()
	check(app.page==6 and app.previous==2 and app.part_id==4,"paused on damaged part")
	var t:=game.clock
	var angle:=p.drive.turret
	var repairs:=p.gear.repairs.duplicate(true)
	for i in 6:
		key(KEY_RIGHT)
		await paint()
		check(app.hit_index==i,"record "+str(i))
		check(absf(game.hits_taken[i].report.turn-(7-i)*.33)<.001,"historical turret")
		for j in 40:app._physics_process(.016)
		check(game.clock==t and p.drive.turret==angle and repairs==p.gear.repairs,"frozen")
	key(KEY_D)
	check(app.hit_index==-1,"back to current")
	key(KEY_A)
	check(app.hit_index==5,"cycle backward")
	key(KEY_TAB)
	check(app.vehicle==0 and game==app.active,"no change while paused")
	key(KEY_X)
	check(app.page==2,"exit to pause")
	key(KEY_ESCAPE)
	check(app.page==1,"resume")
	app._physics_process(1./60.)
	check(game.clock>t and game.shots==0,"no click through")
	p.gear.leave(1)
	app._physics_process(1./60.)
	await paint()
	key(KEY_X)
	await paint()
	check(app.page==6 and app.previous==3 and app.hit_index==0,"loss opens on last impact")
	key(KEY_ESCAPE)
	check(app.page==3,"back to results")
	key(KEY_ENTER)
	check(app.page==1 and app.active.hits_taken.is_empty(),"fresh battle")
	print("WORKSHOP ",checks-failed,"/",checks)
	quit(1 if failed else 0)

func paint()->void:
	app.ui.queue_redraw()
	await process_frame
	await process_frame
