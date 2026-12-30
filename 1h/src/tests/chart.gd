extends SceneTree
## Synthetic Godot events only. Never inject keys into a desktop or load user settings.
const Field=preload("res://sim/field.gd")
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
	app.ui.size=Vector2(1440,810)
	await process_frame
	await process_frame
	key(KEY_Q)
	key(KEY_4)
	check(app.district==4 and app.selection==3,"wrap to fords")
	key(KEY_E)
	key(KEY_E)
	key(KEY_ENTER)
	check(app.active.mode==Mission.Mode.COLUMN and app.active.sector==1,"northern offensive")
	var g:Mission=app.active
	var count:=g.shots
	key(KEY_X)
	check(app.status_panel and not app.profile_view,"diagram")
	key(KEY_Z)
	check(app.profile_view and app.status_panel,"side view")
	key(KEY_Z)
	key(KEY_M)
	check(not app.status_panel,"map hides diagram")
	check(app.show_map and app.map_zoom==0,"open")
	for x in Field.Valley.BRIDGES:
		check(app.ui._terrain_hint(g,Vector2(x,Field.Valley.river(x)))=="Каменный мост","crossing "+str(x))
	var f:=Vector2(78.,Field.Valley.river(78.))
	check(app.ui._terrain_hint(g,f).begins_with("Брод"),"ford on map")
	g.spawn_smoke()
	var smoke:=Field.flat(g.clouds[1].center)
	check(app.ui._terrain_hint(g,smoke).begins_with("Дымовая"),"smoke marker")
	g.field.block_wreck(Vector2(163.,94.))
	check(app.ui._terrain_hint(g,Vector2(163.,94.)).begins_with("Остов"),"wreck mark")
	var shown:=false
	for wall in g.field.pieces.duplicate():
		if wall.kind=="wall" and wall.foot.x>3.4 and g.field.breach(wall,wall.base,true):
			if app.ui._terrain_hint(g,Field.flat(g.field.debris.back().p)).begins_with("Пролом"):
				shown=true
				break
	check(shown,"gap in cover")
	app.ui.queue_redraw()
	await process_frame
	await process_frame
	var box:Rect2=app.ui.chart_rect()
	var p:=box.get_center()+Vector2(.227,.3)*box.size.x
	pointer(p,MOUSE_BUTTON_LEFT)
	pointer(p,MOUSE_BUTTON_LEFT,false)
	check(g.own_marker.distance_to(Vector2(227.,300.))<.05 and not g.order_point.is_finite(),"world projection")
	pointer(box.get_center(),MOUSE_BUTTON_WHEEL_UP)
	check(app.map_zoom==1 and app.map_width()==550.,"zoom")
	move(p)
	pointer(p,MOUSE_BUTTON_LEFT)
	move(p+Vector2(100.,75.))
	pointer(p+Vector2(100.,75.),MOUSE_BUTTON_LEFT,false)
	check(app.map_focus.length()>80. and g.own_marker.distance_to(Vector2(227.,300.))<.05,"drag without order")
	var loc:Vector2=app.map_focus
	pointer(box.get_center(),MOUSE_BUTTON_LEFT,true,true)
	pointer(box.get_center(),MOUSE_BUTTON_LEFT,false,true)
	check(g.own_marker.distance_to(loc)<25. and g.own_marker==g.order_point,"escort")
	key(KEY_SPACE)
	check(app.map_focus.distance_to(Field.flat(g.player.position))<.1,"recenter")
	for i in 4:pointer(p,MOUSE_BUTTON_WHEEL_UP)
	check(app.map_zoom==2 and app.map_width()==290.,"zoom stop")
	for i in 3:pointer(p,MOUSE_BUTTON_WHEEL_DOWN)
	check(app.map_focus==Vector2.ZERO,"reset full map")
	pointer(p,MOUSE_BUTTON_RIGHT)
	check(not g.own_marker.is_finite() and not g.order_point.is_finite(),"cancel")
	key(KEY_ESCAPE)
	check(not app.show_map and app.page==1,"escape")
	for j in 67:app._physics_process(1./60.)
	check(not g.shots>count and g.clock>1.,"no fire")
	for sz in [Vector2(1280,960),Vector2(960,540),Vector2(2000,810),Vector2(1440,810)]:
		app.ui.size=sz
		app.ui.queue_redraw()
		await process_frame
		await process_frame
		key(KEY_M)
		var pane:Rect2=app.ui.chart_rect()
		var bounds:=Rect2(Vector2.ZERO,app.ui.canvas)
		check(bounds.encloses(pane.grow(30.)) and bounds.has_point(pane.end+Vector2(320.,0.)),"bounds "+str(sz))
		pointer(pane.get_center(),MOUSE_BUTTON_LEFT)
		pointer(pane.get_center(),MOUSE_BUTTON_LEFT,false)
		check(g.own_marker.length()<.1,"anchor "+str(sz))
		key(KEY_M)
	key(KEY_ESCAPE)
	check(app.page==2,"pause")
	app.choose("home")
	for sector in 5:
		app.district=sector
		app.start_mode(3)
		app._process(.016)
		key(KEY_M)
		app.ui.queue_redraw()
		await process_frame
		key(KEY_M)
		check(app.active.sector==sector and app.cars.size()==4,"init district")
		for j in 4:app._physics_process(1./60.)
		app._process(.016)
		key(KEY_ESCAPE)
		app.choose("home")
		await process_frame
	# Test the reserve action at the second checkpoint on a lost mission.
	app.district=3
	app.start_mode(3,1)
	app.active.player.gear.leave(app.active.player.gear.Loss.CREW)
	app._physics_process(1./60.)
	check(app.has_reserve() and app.page==3,"relief available")
	key(KEY_ENTER)
	check(app.page==1 and app.active.player.gear.count()==4 and app.active.stage==1,"reserve from menu")
	check(app.active.main_goal==Field.Valley.PLACES[0] and Field.flat(app.active.player.position).distance_to(Field.Valley.PLACES[3])<15.,"start location of relief")
	app.pause_battle()
	app.choose("restart")
	check(app.active.stage==0 and app.active.sector==3,"full restart")
	print("TACTICAL ",checks-failed,"/",checks)
	quit(1 if failed else 0)
