extends Node3D
## Гром за рекой. Simulation runs fixed steps. Rendering and menu input never
## change physics, apart from submitted driving commands and explicit orders.
const Ops=preload("res://director/operation.gd")
const Mode=Ops.Screen
const Land=preload("res://valley/land.gd")
const Fight=preload("res://forces/battle.gd")
const XRay=preload("res://director/slice.gd")
const Sight=preload("res://director/observer.gd")
const Vehicle=preload("res://garage/armour.gd")
const Sheet=preload("res://director/atlas.gd")
const Journal=preload("res://director/logbook.gd")
const Plumes=preload("res://vfx/atmosphere.gd")
const Sound=preload("res://audio/engine.gd")
const UI=preload("res://interface/visor.gd")
const STAGE:="res://valley/stage.gd"
const START=Vector2(.0,103.)
const NEUTRAL:=Color("ebe7da")
const GOOD:=Color("b7dbba")
const WARNING:=Color("ffa375")
var cfg:=Ops.new()
var land:Land
var sim:Fight
var chart:=Sheet.new()
var book:=Journal.new()
var models:Array[Vehicle]=[]
var army:Node3D
var camera:Camera3D
var rig:Sight
var section:XRay
var effects:Plumes
var audio:Sound
var ui:UI
var stage
var gallery_model:Vehicle
var gallery_state:Dictionary={}
var units:Array=[]
var stats:Dictionary={}
var screen:=Mode.YARD
var previous:=Mode.YARD
var option:=0
var age:=.0
var garage_moved:=.0
var garage_yaw:=.0
var garage_el:=.0
var garage_dist:=.0
var focused:=true
var ready_for_input:=false
var fullscreen:=false
var field_panel:=false
var planning:=false
var orbit:=false
var prompt:=""
var message:=""
var message_time:=.0
var message_tint:=NEUTRAL
var edge:Dictionary={}
var qa:=false
var scripted:Dictionary={}
var _left_down:=false
var prevent_fire:=false
var fire_once:=false
var throttle:=.0
var sequence:=0
var last_index:=0
var smoke_seen:=false
var no_land_render:=false

func _ready()->void:
	qa="--qa" in OS.get_cmdline_user_args() or DisplayServer.get_name()=="headless"
	no_land_render=qa and "--test-logic" in OS.get_cmdline_user_args()
	Engine.max_fps=75
	if not qa:
		DisplayServer.window_set_min_size(Vector2i(960,540))
		get_tree().auto_accept_quit=false
		fullscreen=DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN
	cfg.initialize(qa)
	land=Land.new()
	chart.setup(land)
	camera=Camera3D.new()
	add_child(camera)
	rig=Sight.new(camera)
	section=XRay.new()
	add_child(section)
	audio=Sound.new()
	add_child(audio)
	audio.build(qa)
	if not no_land_render:
		var factory:Script=load(STAGE)
		if factory==null:
			push_error("Valley presentation unavailable")
			return
		stage=factory.new()
		add_child(stage)
		stage.setup(land,cfg.quality)
	effects=Plumes.new()
	add_child(effects)
	effects.build(cfg.quality)
	land.broken.connect(effects.breakage)
	land.crumbling.connect(effects.house_break)
	land.broken.connect(audio.shatter)
	army=Node3D.new()
	add_child(army)
	var canvas:=CanvasLayer.new()
	add_child(canvas)
	ui=UI.new()
	ui.game=self
	canvas.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reset_orbit()
	apply_options(false)
	if not qa:focused=DisplayServer.window_is_focused()
	yard()
	ready_for_input=true
	if qa:print("THUNDER_READY ",ProjectSettings.get_setting("application/config/version")," surface=",not no_land_render)
	
func _notification(what:int)->void:
	if not ready_for_input:return
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_OUT:
			focused=false
			# The release may go to another window. Forget the entire gesture,
			# including drags on pages that do not need to enter pause.
			_left_down=false
			if screen==Mode.SORTIE:pause_game()
			else:
				_release_actions()
				_sync_audio()
		NOTIFICATION_WM_WINDOW_FOCUS_IN,NOTIFICATION_APPLICATION_FOCUS_IN:
			focused=true
			_sync_audio()
		NOTIFICATION_WM_CLOSE_REQUEST:
			if qa:return
			cfg.save()
			_quit_after_audio()

func _quit_after_audio()->void:
	ready_for_input=false
	await audio.shutdown()
	get_tree().quit()

func _motion_allowed()->bool:
	return screen==Mode.SORTIE or screen==Mode.RESULT or screen==Mode.YARD or (previous==Mode.YARD and screen!=Mode.BREAK)

func _sync_audio()->void:
	# The result camera moves, but its shells and vehicle states are frozen.
	if focused and screen==Mode.RESULT:audio.finish_battle()
	else:audio.hold(not focused or not _motion_allowed())

func apply_options(geometry:=false)->void:
	var samples:=Viewport.MSAA_2X if cfg.quality==2 else Viewport.MSAA_DISABLED
	var viewport:=get_viewport() if is_inside_tree() else null
	if viewport and viewport.msaa_3d!=samples:viewport.msaa_3d=samples
	rig.sensitiv=cfg.sensitivity
	rig.shake_amount=cfg.motion
	rig.range_auto=cfg.auto_zero
	audio.set_master(cfg.volume)
	effects.quality=cfg.quality
	if geometry:
		if stage:stage.quality(cfg.quality)
		for m in models:m.detail(cfg.quality)
		if gallery_model:gallery_model.detail(cfg.quality)

func _cursor(battle:bool)->void:
	if not qa and DisplayServer.get_name()!="headless":
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if battle and focused else Input.MOUSE_MODE_VISIBLE

func _cancel_drag()->void:
	orbit=false
	chart.drag_at=Vector2.INF
	chart.dragging=false
	chart.intention=0
	if section:
		section.drag_now=false
		section.moved=false

func _release_actions()->void:
	edge.clear()
	fire_once=false
	prevent_fire=_left_down
	_cancel_drag()
	rig.stop_free()

func _refresh(manual_pause:=false)->void:
	if manual_pause and focused and screen==Mode.BREAK:
		audio.pause_manual()
	else:
		_sync_audio()
	_release_actions()
	ui.new_page()
	_cursor(screen==Mode.SORTIE and not planning)
	
func _discard_army()->void:
	for m in models:
		m.visible=false
		m.queue_free()
	models.clear()

func _new_squad()->void:
	while models.size()<units.size():
		var i:=models.size()
		var sample:Dictionary=units[i]
		var m:=Vehicle.new()
		army.add_child(m)
		m.name="Vehicle_"+str(i)
		m.setup(sample.type,sample.team,170+i if sample.team==0 else 231+i,cfg.quality)
		models.append(m)
	
func _sync_models(dt:float,conceal:=false)->void:
	if units.size()>models.size():_new_squad()
	var k:=rig.magnification() if screen==Mode.SORTIE else 1.
	for i in models.size():
		var m:=models[i]
		if i>=units.size():
			m.visible=false
			continue
		var s:Dictionary=units[i]
		m.visible=s.active and (i!=0 or not conceal)
		if not m.visible:continue
		var p:Vector3=s.pose.origin
		s["wet"]=1.0 if land.wet(s.p) else 0.0
		m.sync(s,dt,camera.global_position.distance_to(p)/k)

func _fresh_battle()->void:
	audio.clear()
	land.reset()
	if stage:stage.clear_changes()
	effects.reset()
	sim=Fight.new(land,cfg.mission,cfg.model,cfg.level,172)
	chart.known=sim.obstacles
	units=sim.sample()
	stats=sim.status()
	smoke_seen=false
	book.reset(units[0].pose.origin)
	chart.reset()
	rig.reset(units[0])
	message_time=0.
	sequence+=1
	last_index=0
	planning=false
	field_panel=false
	throttle=.0
	
func _mount_showcase()->void:
	if gallery_model:
		gallery_model.visible=false
		gallery_model.queue_free()
	gallery_model=Vehicle.new()
	gallery_model.name="Showcase_"+str(sequence)
	add_child(gallery_model)
	gallery_model.setup(cfg.model,0,170,cfg.quality)
	gallery_state=sim.pose_for_display(START,PI-.085,.295,.06)
	gallery_model.sync(gallery_state,.001,6.)
	if stage:stage.tick(.001,gallery_state.pose.origin,[gallery_state])
	audio.begin(gallery_state,true)
	_sync_audio()
	_show(.001)
	
func _show(dt:float)->void:
	var angle:=garage_yaw
	if garage_moved==.0:angle+=.061*sin(age*.141)
	rig.showroom(gallery_state,land,angle,garage_el,garage_dist,garage_dist*.193,dt)
	gallery_model.sync(gallery_state,dt,6.)
	
func reset_orbit()->void:
	orbit=false
	garage_yaw=.684
	garage_el=.165
	garage_dist=12.1 if cfg.model==0 else 12.7
	garage_moved=0.
	
func yard()->void:
	screen=Mode.YARD
	previous=screen
	prompt=""
	_discard_army()
	_fresh_battle()
	_mount_showcase()
	_refresh()
	
func choose_task(index:int)->void:
	if cfg.mission==posmod(index,4):return
	orbit=false
	cfg.mission=posmod(index,4)
	sim=Fight.new(land,cfg.mission,cfg.model,cfg.level,172)
	chart.known=sim.obstacles
	units=sim.sample()
	stats=sim.status()
	chart.reset()
	book.reset(units[0].pose.origin)
	ui.new_page()

func change_model()->void:
	if screen!=Mode.YARD and not (screen==Mode.MECHANIC and previous==Mode.YARD):return
	orbit=false
	cfg.model=1-cfg.model
	if garage_moved==0.:reset_orbit()
	var nav:=chart.stops.duplicate()
	var order:=chart.last_order
	sim=Fight.new(land,cfg.mission,cfg.model,cfg.level,172)
	chart.known=sim.obstacles
	units=sim.sample()
	stats=sim.status()
	chart.stops=nav
	chart.rebuild(land,units)
	if order.is_finite():
		sim.order(order)
		stats=sim.status()
	_mount_showcase()
	ui.new_page()

func examined()->Dictionary:
	if screen==Mode.MECHANIC and previous==Mode.YARD:return gallery_state
	return units[0]
	
func brief()->void:
	chart.start()
	screen=Mode.BRIEF
	previous=Mode.YARD
	message_time=.0
	_refresh()

func start(keep_plan:=true)->void:
	var planned:=chart.stops.duplicate() if keep_plan else PackedVector2Array()
	var order:=chart.last_order if keep_plan else Vector2.INF
	_discard_army()
	if gallery_model:gallery_model.visible=false
	prompt=""
	screen=Mode.SORTIE
	previous=screen
	_fresh_battle()
	for i in planned.size():chart.place(planned[i],0 if i==0 else 2,sim,land,units)
	if order.is_finite():
		chart.place(order,1,sim,land,units)
		stats=sim.status()
	var me:Dictionary=units[0]
	var eye:Vector3=me.pose.origin
	var direction:=Vector2.UP.rotated(-me.yaw)
	var distant:Vector2=me.p+direction*132.
	rig.tilt=atan2(land.height(distant)+1.5-eye.y-4.04,132.+rig.arm)
	rig.pan=me.yaw+me.turn
	rig.advance(0.,me,land,sim)
	_new_squad()
	_sync_models(.001)
	if stage:stage.tick(.001,camera.global_position,units)
	audio.begin(me,false)
	_refresh()
	cfg.save()
	
func pause_game(manual:=false)->void:
	if screen!=Mode.SORTIE:return
	screen=Mode.BREAK
	previous=Mode.BREAK
	planning=false
	_refresh(manual)
	
func _open(page:int)->void:
	if screen==Mode.SORTIE:pause_game()
	previous=screen
	screen=page
	option=0
	if screen==Mode.MECHANIC:
		book.open(previous==Mode.RESULT,examined())
		section.reset()
		_review()
	_refresh()

func close_page()->void:
	if prompt!="":
		prompt=""
		ui.new_page()
		return
	match screen:
		Mode.YARD:prompt="exit"
		Mode.SORTIE:
			if planning:fold()
			else:pause_game()
			return
		Mode.BREAK:
			if not focused:return
			screen=Mode.SORTIE
			previous=screen
		Mode.RESULT:
			yard()
			return
		Mode.OPTIONS:
			apply_options()
			cfg.save()
			screen=previous
		Mode.MECHANIC:
			section.release()
			screen=previous
		Mode.KEYS,Mode.RECORD,Mode.BRIEF:screen=previous
	_refresh()

func fold()->void:
	if screen!=Mode.SORTIE:return
	planning=not planning
	if planning:
		field_panel=false
		chart.start()
	_refresh()

func notify_driver(text:String,tint:=NEUTRAL,seconds:=2.)->void:
	if text=="":return
	message=text
	message_tint=tint
	message_time=seconds


func _full()->void:
	fullscreen=not fullscreen
	if not qa:DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)

func _preference(i:int,step:int)->void:
	option=i
	match i:
		0:cfg.quality=posmod(cfg.quality+step,3)
		1:cfg.volume=clampf(snappedf(cfg.volume+step*.05,.05),0.,1.)
		2:cfg.sensitivity=clampf(snappedf(cfg.sensitivity+step*.1,.1),.3,2.3)
		3:cfg.motion=clampf(snappedf(cfg.motion+step*.05,.05),0.,1.)
		4:cfg.auto_zero=not cfg.auto_zero
		5:cfg.level=posmod(cfg.level+step,3)
		6:cfg.hints=not cfg.hints
		7:cfg.colourblind=not cfg.colourblind
		8:cfg.show_fps=not cfg.show_fps
		9:_full()
	apply_options(i==0)

func act(id:String)->void:
	if id.is_empty():return
	audio.inside("switch",.11,1.03)
	if not prompt.is_empty():
		if id=="yes":
			match prompt:
				"home":yard()
				"retry":start(false)
				"exit":
					cfg.save()
					if qa:close_page()
					else:_quit_after_audio()
		elif id=="no":close_page()
		return
	if id.begins_with("task_"):choose_task(int(id.substr(5)))
	elif id.begins_with("cfg"): _preference(int(id.substr(4)),1 if id[3]=="+" else -1)
	elif id.begins_with("part_"):book.part=clampi(int(id.substr(5)),0,12)
	elif id.begins_with("book_"):
		book.select(int(id.substr(5)))
		ui.new_page()
	match id:
		"drive":start(true)
		"back":close_page()
		"retry","home","exit":
			if screen==Mode.RESULT:
				if id=="retry":start(false)
				else:yard()
			else:
				prompt=id
				_refresh()
		"fold":fold()
		"plan":brief()
		"model","change":change_model()
		"reset_orbit":reset_orbit()
		"examine":_open(Mode.MECHANIC)
		"service":_open(Mode.RECORD)
		"settings":_open(Mode.OPTIONS)
		"help":_open(Mode.KEYS)
		"newer":book.flip(-1)
		"older":book.flip(1)
		"booknext":
			book.cycle(1)
			ui.new_page()
		"partnext":book.part=posmod(book.part+1,13)
		"spaceview":
			book.spatial=not book.spatial
			ui.new_page()
		"side":
			book.spatial=false
			book.profile=not book.profile
			ui.new_page()
		"replay":book.replay_time=0.
	if screen==Mode.MECHANIC:_review()

func _review()->void:
	if not book.spatial:
		if section.enabled:section.release()
		return
	var rec:=book.current()
	var after:Dictionary=examined() if rec.is_empty() else rec.unit
	var moment:Dictionary=after if rec.is_empty() else rec.hit.frame
	section.show_state(moment,after,rec,ui.focus_part())

func _battle_key(key:int)->void:
	var me:Dictionary=units[0]
	match key:
		KEY_M:fold()
		KEY_Q:
			if me.smoke<=0:notify_driver("Дымовые шашки закончились",WARNING)
			elif me.smoke_wait>.0:notify_driver("Дым через %d с"%ceili(me.smoke_wait))
			else:edge.smoke=true
		KEY_F:
			if me.blaze<=0.:notify_driver("Пожара нет")
			elif me.bottles<=0:notify_driver("Нет огнетушителей",WARNING)
			else:edge.extinguish=true
		KEY_R:
			if me.faults.is_empty():notify_driver("Все узлы исправны",GOOD)
			else:
				edge.repair=true
				if me.fixing:notify_driver("Ремонт прерван")
				elif absf(me.speed)>1.:notify_driver("Остановись для ремонта",WARNING)
				else:notify_driver("Экипаж приступил к ремонту",GOOD)
		KEY_1,KEY_2:
			var pack:=0 if key==KEY_1 else 1
			if me.stock[pack]>0:
				edge.ammo=pack
				notify_driver(["Бронебойный","Осколочно-фугасный"][pack],NEUTRAL,1.25)
			else:notify_driver("Снаряды этого типа закончились",WARNING)
		KEY_SHIFT:_scope()
		KEY_C:rig.set_free(true)
		KEY_X:field_panel=not field_panel
		KEY_Z:
			if field_panel:book.profile=not book.profile
		KEY_H:cfg.hints=not cfg.hints
		KEY_V:
			cfg.auto_zero=not cfg.auto_zero
			rig.range_auto=cfg.auto_zero
			rig.sight_cooldown=0.
			notify_driver("Поправка на дальность   ·   Авто" if cfg.auto_zero else "Ручной прицел   ·   %d м"%roundi(rig.zero))
		KEY_PAGEUP,KEY_PAGEDOWN:
			cfg.auto_zero=false
			rig.range_auto=false
			rig.zero=clampf(rig.zero+(25. if key==KEY_PAGEUP else -25.),50.,900.)
			rig.sight_cooldown=0.
			notify_driver("Ручной прицел   ·   %d м"%roundi(rig.zero),NEUTRAL,1.26)
		KEY_HOME:rig.reset_bearing(me)

func _scope()->void:
	if rig.free:return
	rig.change_scope(1 if rig.scope==0 else 0,units[0])
	rig.advance(0.,units[0],land,sim)
	audio.inside("switch",.19)

func _key(e:InputEventKey)->void:
	var key:=e.physical_keycode if e.physical_keycode else e.keycode
	if not e.pressed:
		if key==KEY_C:rig.set_free(false)
		return
	if e.echo and key not in [KEY_PAGEUP,KEY_PAGEDOWN]:return
	if e.alt_pressed or e.meta_pressed:return
	if key==KEY_KP_ENTER:key=KEY_ENTER
	if key==KEY_ESCAPE:
		if screen==Mode.SORTIE and not planning and prompt.is_empty() and focused:
			pause_game(true)
		else:
			close_page()
		return
	if prompt!="":
		if key==KEY_ENTER:act("yes")
		return
	match key:
		KEY_F11:_full()
		KEY_F3:cfg.show_fps=not cfg.show_fps
		KEY_F1:
			if screen==Mode.KEYS:close_page()
			elif screen in [Mode.SORTIE,Mode.BREAK,Mode.YARD]:act("help")
		_:
			if screen==Mode.BRIEF or planning:
				match key:
					KEY_M:close_page()
					KEY_SPACE:chart.center(units[0].p)
					KEY_ENTER:
						if screen==Mode.BRIEF:act("drive")
						else:fold()
				return
			match screen:
				Mode.YARD:
					match key:
						KEY_SPACE,KEY_ENTER:act("drive")
						KEY_TAB,KEY_LEFT,KEY_RIGHT:act("model")
						KEY_1,KEY_2,KEY_3,KEY_4:choose_task(key-KEY_1)
						KEY_UP,KEY_W:choose_task(cfg.mission-1)
						KEY_DOWN,KEY_S:choose_task(cfg.mission+1)
						KEY_M:act("plan")
						KEY_X:act("examine")
						KEY_C:reset_orbit()
				Mode.SORTIE:_battle_key(key)
				Mode.BREAK:
					if key==KEY_ENTER:close_page()
					elif key==KEY_X:act("examine")
				Mode.RESULT:
					if key==KEY_ENTER:act("retry")
					elif key==KEY_X:act("examine")
				Mode.OPTIONS:
					match key:
						KEY_UP,KEY_W:option=posmod(option-1,10)
						KEY_DOWN,KEY_S:option=posmod(option+1,10)
						KEY_LEFT,KEY_A:_preference(option,-1)
						KEY_RIGHT,KEY_D:_preference(option,1)
						KEY_ENTER:close_page()
				Mode.MECHANIC:
					match key:
						KEY_TAB:act("model" if previous==Mode.YARD else "booknext")
						KEY_LEFT,KEY_A:act("newer")
						KEY_RIGHT,KEY_D:act("older")
						KEY_Z:act("side")
						KEY_G:act("spaceview")
						KEY_SPACE:act("replay")
						KEY_X:close_page()
						KEY_UP,KEY_W:book.part=posmod(book.part-1,13)
						KEY_DOWN,KEY_S:book.part=posmod(book.part+1,13)
				Mode.RECORD,Mode.KEYS:
					if key==KEY_ENTER:close_page()

func _move(e:InputEventMouseMotion)->void:
	if screen==Mode.SORTIE and not planning:
		rig.look(e.relative)
		return
	ui.hit(e.position)
	if prompt!="":return
	if screen==Mode.MECHANIC and book.spatial and section.drag_now:
		section.orbit(ui.cursor,e.relative/ui.scale_px)
	elif planning or screen==Mode.BRIEF:
		chart.move(ui.anchor(e.position),ui.chart_box())
	elif screen==Mode.YARD and orbit:
		garage_yaw=wrapf(garage_yaw+e.relative.x*.006,-PI,PI)
		garage_el=clampf(garage_el+.0037*e.relative.y,.035,.825)
		garage_moved=1.

func _click(e:InputEventMouseButton)->void:
	var b:=e.button_index
	var wheel:=0
	if b==MOUSE_BUTTON_LEFT:
		_left_down=e.pressed and not e.canceled
		if not _left_down:
			prevent_fire=false
			orbit=false
		if e.canceled:
			fire_once=false
			_cancel_drag()
			return
	if e.pressed and b in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		wheel=1 if b==MOUSE_BUTTON_WHEEL_UP else -1
	if screen==Mode.SORTIE and not planning:
		if e.pressed:
			if b==MOUSE_BUTTON_LEFT and not prevent_fire and not rig.free:fire_once=true
			if b==MOUSE_BUTTON_RIGHT:_scope()
			if wheel:
				rig.adjust_zoom(wheel,units[0])
				rig.advance(0.,units[0],land,sim)
		return
	var id:=ui.hit(e.position)
	# The overview button is drawn inside the inspection pane. A press on
	# a button must never start a simultaneous rotation or selection.
	if id=="overview" and e.pressed and b in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		section.reset()
		_review()
		return
	if e.pressed and b==MOUSE_BUTTON_LEFT and not id.is_empty():
		act(id)
		return
	if not prompt.is_empty():return
	if screen==Mode.MECHANIC and book.spatial:
		var pane:=ui.xray_box()
		if b==MOUSE_BUTTON_LEFT and not e.pressed and section.drag_now:
			section.drag_now=false
			if not section.moved and pane.has_point(ui.cursor):
				var part:=section.pick(ui.cursor,pane)
				if part>=0:book.part=part
			return
		if pane.has_point(ui.cursor):
			if not section.plot_box(pane).has_point(ui.cursor):return
			if b==MOUSE_BUTTON_LEFT and e.pressed:section.press(ui.cursor)
			if b==MOUSE_BUTTON_RIGHT and e.pressed:section.reset()
			if wheel:section.zoom_by(wheel)
			return
	if planning or screen==Mode.BRIEF:
		var box:=ui.chart_box()
		var point:=ui.anchor(e.position)
		if not e.pressed and b==MOUSE_BUTTON_LEFT:
			notify_driver(chart.lift(point,box,sim,land,units))
			chart.dragging=false
			stats=sim.status()
		elif not box.has_point(point):return
		elif wheel:chart.enlarge(wheel,box,point)
		elif e.pressed and b==MOUSE_BUTTON_LEFT:chart.begin(point,1 if e.shift_pressed else (2 if e.ctrl_pressed else 0))
		elif e.pressed and b==MOUSE_BUTTON_RIGHT:
			chart.clear(sim)
			chart.dragging=false
			stats=sim.status()
			notify_driver("Путь и приказ отменены")
	elif screen==Mode.YARD and id.is_empty() and ui.page.has_point(ui.cursor):
		if b==MOUSE_BUTTON_LEFT:orbit=e.pressed
		if wheel:
			garage_dist=clampf(garage_dist-1.05*wheel,8.1,16.9)
			garage_moved=1.
	elif screen==Mode.MECHANIC and wheel:
		if id in ["newer","older"] or (book.type==0 and (id.begins_with("part_") or id=="partnext")):
			book.flip(-wheel)
			# Retire the old model and its drag before the next input event.
			_review()

func _input(e:InputEvent)->void:
	if not ready_for_input or not focused:return
	if e is InputEventKey:_key(e)
	elif e is InputEventMouseMotion:_move(e)
	elif e is InputEventMouseButton:_click(e)


func _controls()->Dictionary:
	var cmd:={"yaw":rig.target_angles.x,"pitch":rig.target_angles.y,"throttle":.0,"steer":.0,"brake":planning,"trigger":false}
	if not planning:
		if qa:cmd.merge(scripted,true)
		else:
			cmd.throttle=float(Input.is_physical_key_pressed(KEY_W))-float(Input.is_physical_key_pressed(KEY_S))
			cmd.steer=float(Input.is_physical_key_pressed(KEY_A))-float(Input.is_physical_key_pressed(KEY_D))
			cmd.brake=Input.is_physical_key_pressed(KEY_SPACE)
		# Only continue a press received in this view. A short tap still
		# counts once even when down and up both precede the physics tick.
		if fire_once or (_left_down and (qa or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))):cmd.trigger=true
		if prevent_fire or rig.free or rig.easing>.08:cmd.trigger=false
		cmd.merge(edge,true)
	throttle=cmd.throttle
	fire_once=false
	edge.clear()
	return cmd

func _on_event(e:Dictionary)->void:
	book.remember(e,units,stats.clock)
	audio.report(e,units)
	effects.on_event(e)
	match e.kind:
		"ram":rig.bump(e.force)
		"sink":notify_driver("Машина затоплена",NEUTRAL,2.7)
		"notice":notify_driver(e.text,NEUTRAL,2.65)
		"fire":
			if e.id==0:rig.trauma(.64,true)
			else:rig.trauma(.19*(1.-smoothstep(6.,46.,camera.global_position.distance_to(e.p))))
		"hit":
			if e.victim==0:rig.trauma(.81)
			else:rig.trauma(.45*(1.-smoothstep(4.,24.,camera.global_position.distance_to(e.p))))
		"smoke":
			if e.id==0:
				notify_driver("Дымовая завеса",NEUTRAL,1.3)
				smoke_seen=true
		"wreck":
			var d:float=camera.global_position.distance_to(e.p)
			rig.trauma(1.-smoothstep(4.,33.,d))
			if e.id!=0 and e.by==0 and units[e.id].team!=0:notify_driver("Цель выведена из боя",GOOD)

func _physics_process(dt:float)->void:
	if not ready_for_input or screen!=Mode.SORTIE:return
	rig.advance(dt,units[0],land,sim)
	sim.step(dt,_controls())
	units=sim.sample()
	stats=sim.status()
	book.step(dt,units[0])
	message_time=maxf(.0,message_time-dt)
	var step:=chart.step(dt,land,units,stats.order)
	if not step.is_empty():notify_driver(step,GOOD)
	for e in sim.events:_on_event(e)
	if stats.result!=0:
		screen=Mode.RESULT
		previous=screen
		cfg.tally(stats)
		planning=false
		field_panel=false
		_sync_models(dt)
		_refresh()

func _process(seconds:float)->void:
	if not ready_for_input:return
	var dt:=minf(seconds,.067)
	age+=dt
	if screen==Mode.MECHANIC:
		book.page_turn=maxf(.0,book.page_turn-dt)
		book.replay_time+=dt
		_review()
	if screen!=Mode.SORTIE:message_time=maxf(.0,message_time-dt)
	if focused and _motion_allowed():
		var eye:Vector3
		if screen==Mode.YARD or previous==Mode.YARD:
			_show(dt)
			eye=camera.global_position
			if stage:stage.tick(dt,eye,[gallery_state])
			effects.tick(dt,camera,[gallery_state],[],[],land,false)
			audio.update(dt,eye,[gallery_state],.0,false,false,[])
		else:
			if screen==Mode.RESULT:rig.aftermath(units[0],land,dt)
			var optic:=screen==Mode.SORTIE and rig.scope>0
			_sync_models(dt,optic or (screen==Mode.SORTIE and rig.near_cover))
			eye=camera.global_position
			if stage:stage.tick(dt,eye,units)
			effects.tick(dt,camera,units,sim.clouds,sim.shells,land,optic)
			audio.update(dt,eye,units,throttle,land.wet(units[0].p),optic,sim.shells)
	ui.queue_redraw()
