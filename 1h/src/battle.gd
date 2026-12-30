extends Node3D
const Mission=preload("res://sim/mission.gd")
const Field=preload("res://sim/field.gd")
const Systems=preload("res://sim/systems.gd")
const Gun=preload("res://sim/gunnery.gd")
const Vehicle=preload("res://view/vehicle.gd")
const Land=preload("res://view/landscape.gd")
const Effects=preload("res://view/effects.gd")
const Sight=preload("res://view/observer.gd")
const Interface=preload("res://view/interface.gd")
enum Page { HOME, BATTLE, PAUSED, RESULTS, SETTINGS, HELP, INSPECT }
var page:=Page.HOME
var previous:=Page.HOME
var selection:=0
var district:=0
var map_zoom:=0
var map_focus:=Vector2.ZERO
var map_down:=Vector2.INF
var map_dragged:=false
var map_shift:=false
var block_shot:=false
const SCALES:=[1000.,550.,290.]
var vehicle:=0
var level:=1
var pretty:=true
var volume:=.64
var sensitivity:=1.
var show_hints:=true
var show_map:=false
var show_performance:=false
var status_panel:=false
var profile_view:=false
var part_id:=0
var side_view:=false
var hit_index:=-1
var service_orders:Dictionary={}
var ask_fire:=false
var ask_smoke:=false
var scene_seed:=2387
var camera:Camera3D
var active:Mission
var land:Land
var sight:Sight
var fx:Effects
var ui
var cars:Array[Vehicle]=[]
var status:=""
var note_t:=0.
var note_total:=0.
var rec_color:=Color.WHITE
var wall_time:=0.
var test:=false
var override_input:Dictionary={}
var level_best:=[0,0,0,0]
var config:=ConfigFile.new()
var lost_focus:=false

func _ready()->void:
	test="--iv-check" in OS.get_cmdline_user_args()
	Engine.max_fps=72
	_read_options()
	DisplayServer.window_set_min_size(Vector2i(960,540))
	camera=Camera3D.new()
	add_child(camera)
	camera.current=true
	sight=Sight.new(camera)
	sight.sensitivity=sensitivity
	land=Land.new()
	add_child(land)
	land.make(Field.new(),pretty)
	var canvas:=CanvasLayer.new()
	add_child(canvas)
	ui=Interface.new()
	ui.manager=self
	canvas.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_home()
	if test:print("IV_READY")

func _read_options()->void:
	if test or config.load("user://settings.cfg")!=OK:return
	pretty=bool(config.get_value("game","details",true))
	sensitivity=clampf(float(config.get_value("game","sensitivity",1.)),.4,2.2)
	volume=clampf(float(config.get_value("game","volume",.64)),0.,1.)
	show_hints=bool(config.get_value("game","hints",true))
	selection=clampi(int(config.get_value("game","last",0)),0,3)
	district=clampi(int(config.get_value("game","district",0)),0,4)
	vehicle=clampi(int(config.get_value("game","vehicle",0)),0,1)
	level=clampi(int(config.get_value("game","difficulty",1)),0,2)
	for i in 4:level_best[i]=maxi(0,int(config.get_value("record","wins"+str(i),0)))

func _write_options()->void:
	if test:return
	config.set_value("game","details",pretty)
	config.set_value("game","sensitivity",sensitivity)
	config.set_value("game","volume",volume)
	config.set_value("game","hints",show_hints)
	config.set_value("game","last",selection)
	config.set_value("game","district",district)
	config.set_value("game","difficulty",level)
	config.set_value("game","vehicle",vehicle)
	for i in 4:config.set_value("record","wins"+str(i),level_best[i])
	config.save("user://settings.cfg")

func _cursor(in_battle:bool)->void:
	if test:return
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if in_battle else Input.MOUSE_MODE_VISIBLE

func _scene(mode:int,home:bool,checkpoint:=0)->void:
	for car in cars:
		car.visible=false
		car.queue_free()
	cars.clear()
	if fx:
		fx.visible=false
		fx.queue_free()
	fx=Effects.new()
	add_child(fx)
	fx.make()
	active=Mission.new(mode,land.field,scene_seed,level,vehicle,0 if home else district,checkpoint)
	map_zoom=0
	map_focus=Vector2.ZERO
	map_down=Vector2.INF
	block_shot=false
	land.reset()
	status_panel=false
	service_orders.clear()
	land.contact(active.player)
	if home:
		active.player.drive.turret=.04
		active.player.drive.elevation=.056
		active.player.update_pose()
		land.step(.01,active.player.position,true)
		_spawn(1)
	else:
		_spawn(active.units.size())
		land.step(.01,active.player.position,true)
	note_t=0.
	ask_fire=false
	ask_smoke=false
	show_map=false
	sight.reset(active)
	sight.sensitivity=sensitivity
	if home:sight.menu(0.,active)
	ui.reset()

func _spawn(count:int)->void:
	while cars.size()<count:
		var ob:=Vehicle.new()
		add_child(ob)
		ob.make(active.units[cars.size()])
		cars.append(ob)

func _home()->void:
	page=Page.HOME
	previous=Page.HOME
	_cursor(false)
	_scene(0,true)

func has_reserve()->bool:
	return page==Page.RESULTS and active.mode==Mission.Mode.COLUMN and active.state==Mission.Result.LOST and active.stage>0

func start_mode(id:int,checkpoint:=0)->void:
	selection=clampi(id,0,3)
	page=Page.BATTLE
	previous=Page.BATTLE
	_scene(selection,false,checkpoint)
	_cursor(true)
	_write_options()

func pause_battle()->void:
	if page!=Page.BATTLE:return
	page=Page.PAUSED
	service_orders.clear()
	status_panel=false
	show_map=false
	ask_fire=false
	ask_smoke=false
	sight.set_free(false)
	_cursor(false)
	ui.reset()

func browse_hits(delta:int)->void:
	var count:=active.hits_taken.size()
	hit_index=posmod(hit_index+1+delta,count+1)-1
	if hit_index>=0:
		var touched:Array=active.hits_taken[hit_index].report.affected
		if not touched.is_empty():part_id=touched[0]
	ui.reset()

func back()->void:
	match page:
		Page.INSPECT:
			page=previous
			hit_index=-1
		Page.PAUSED:
			page=Page.BATTLE
			_cursor(true)
		Page.SETTINGS,Page.HELP:
			page=previous
			_write_options()
		Page.BATTLE:
			if show_map:toggle_map()
			else:pause_battle()
		Page.RESULTS:_home()
	ui.reset()

func choose(action:String)->void:
	if page==Page.INSPECT and action.begins_with("part_"):
		part_id=clampi(action.trim_prefix("part_").to_int(),0,Systems.LABELS.size()-1)
		ui.hovered=""
		ui.queue_redraw()
		return
	match action:
		"inspect":
			if page not in [Page.HOME,Page.PAUSED,Page.RESULTS]:return
			previous=page
			page=Page.INSPECT
			side_view=profile_view if previous!=Page.HOME else false
			var g:=active.player.gear
			part_id=Systems.FUEL if g.fire_left>0 else (g.job() if g.job()>=0 else 0)
			hit_index=-1
			if previous==Page.RESULTS and not active.hits_taken.is_empty():browse_hits(1)
		"side":side_view=not side_view
		"priorhit":browse_hits(-1)
		"nexthit":browse_hits(1)
		"deploy":start_mode(selection)
		"garage":
			vehicle=1-vehicle
			_scene(0,true)
		"resume","back":back()
		"restart":start_mode(selection)
		"reserve":
			if has_reserve():start_mode(selection,active.stage)
		"home":_home()
		"settings":
			previous=page
			page=Page.SETTINGS
		"help":
			if page==Page.BATTLE:pause_battle()
			previous=page
			page=Page.HELP
		"quit":
			_write_options()
			get_tree().quit()
		"mission0","mission1","mission2","mission3":selection=action.right(1).to_int()
		"prevarea","nextarea":district=posmod(district+(1 if action=="nextarea" else -1),Field.Valley.PLACES.size())
		"nextlevel":level=(level+1)%3
		"prevlevel":level=(level+2)%3
		"lowersense","raisesense":
			sensitivity=clampf(sensitivity+(.1 if action=="raisesense" else -.1),.4,2.2)
			sight.sensitivity=sensitivity
		"lowervolume","raisevolume":
			volume=clampf(volume+(.1 if action=="raisevolume" else -.1),0,1)
		"hints":show_hints=not show_hints
		"quality":
			pretty=not pretty
			land.set_quality(pretty)
		"performance":show_performance=not show_performance
		"fullscreen":
			var full:=DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN
			if not test:DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	ui.reset()

func toggle_map()->void:
	show_map=not show_map
	map_down=Vector2.INF
	map_dragged=false
	ask_smoke=false
	ask_fire=false
	status_panel=false
	service_orders.clear()
	sight.set_free(false)
	if show_map:
		map_zoom=0
		map_focus=Vector2.ZERO
		block_shot=true
	else:
		block_shot=not test and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_cursor(not show_map)
	ui.reset()

func map_width()->float:
	return SCALES[map_zoom]

func _bound_chart(p:Vector2)->Vector2:
	var limit:=Vector2.ONE*(Field.MAP_HALF-.5*map_width())
	return p.clamp(-limit,limit)

func _map_input(event:InputEvent)->void:
	var frame:Rect2=ui.chart_rect()
	if event is InputEventMouseMotion:
		var p:Vector2=event.position/ui.factor
		ui.cursor=p
		if map_down.is_finite():
			if p.distance_to(map_down)>4.:map_dragged=true
			if map_dragged:
				map_focus=_bound_chart(map_focus-(p-map_down)*map_width()/frame.size.x)
				map_down=p
		return
	if not event is InputEventMouseButton:return
	var mouse:Vector2=event.position/ui.factor
	var rel:Vector2=(mouse-frame.get_center())/frame.size.x
	var point:=map_focus+rel*map_width()
	ui.cursor=mouse
	if event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		if map_down.is_finite() and not map_dragged and frame.has_point(mouse):
			active.mark_route(point,map_shift)
		map_down=Vector2.INF
		return
	if not event.pressed:return
	if event.button_index==MOUSE_BUTTON_RIGHT:
		map_down=Vector2.INF
		active.mark_route(Vector2.INF)
		return
	if not frame.has_point(mouse):return
	if event.button_index==MOUSE_BUTTON_LEFT:
		map_down=mouse
		map_shift=event.shift_pressed and has_escort()
		map_dragged=false
	elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		map_zoom=clampi(map_zoom+(1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1),0,SCALES.size()-1)
		map_focus=_bound_chart(point-rel*map_width())

func has_escort()->bool:
	for t in active.units:
		if t.id>0 and t.team==0 and t.live():return true
	return false

func _notification(what:int)->void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT and not test and is_node_ready():
		lost_focus=true
		pause_battle()
	if what==NOTIFICATION_WM_WINDOW_FOCUS_IN:lost_focus=false

func _input(event:InputEvent)->void:
	if not ui:return
	if event is InputEventKey and event.pressed and not event.echo:
		var k:int=event.physical_keycode if event.physical_keycode else event.keycode
		if k==KEY_F11:
			choose("fullscreen")
			return
		if k==KEY_F3:
			show_performance=not show_performance
			return
		if k==KEY_ESCAPE:
			back()
			return
		if k==KEY_F1:
			if page==Page.HELP:back()
			elif page in [Page.HOME,Page.PAUSED,Page.BATTLE]:choose("help")
			return
		if page==Page.INSPECT:
			match k:
				KEY_X,KEY_ENTER,KEY_KP_ENTER:back()
				KEY_Z:choose("side")
				KEY_UP,KEY_W:choose("part_"+str(posmod(part_id-1,Systems.LABELS.size())))
				KEY_DOWN,KEY_S:choose("part_"+str((part_id+1)%Systems.LABELS.size()))
				KEY_LEFT,KEY_A:browse_hits(-1)
				KEY_RIGHT,KEY_D:browse_hits(1)
				KEY_TAB:
					if previous==Page.HOME:choose("garage")
			return
		if k==KEY_X and page in [Page.HOME,Page.PAUSED,Page.RESULTS]:
			choose("inspect")
			return
		if page==Page.BATTLE:
			if k==KEY_M:
				toggle_map()
				return
			if show_map:
				if k==KEY_SPACE:map_focus=_bound_chart(Field.flat(active.player.position))
				return
			match k:
				KEY_Q:ask_smoke=true
				KEY_SHIFT:sight.scope(1 if sight.zoom==0 else 0,active)
				KEY_H:show_hints=not show_hints
				KEY_X:status_panel=not status_panel
				KEY_Z:
					if status_panel:profile_view=not profile_view
				KEY_E:
					if active.player.gear.repairs.is_empty():note("Ремонт не требуется",Color("e9ddbe"),1.2)
					else:service_orders.service=true
				KEY_F:
					if active.player.gear.fire_left<=0.:note("Пожара нет",Color("e9ddbe"),1.)
					elif active.player.gear.bottles<=0:note("Огнетушители пусты",Color("ed987a"),1.25)
					else:service_orders.extinguish=true
				KEY_1,KEY_2:
					var which:int=k-KEY_1
					if not active.player.drive.endless and active.player.drive.rounds[which]<=0:note("Снаряды закончились",Color("e8bb7c"),1.4)
					elif active.player.drive.ammo!=which:
						service_orders.ammo=which
						note(Gun.ROUND_NAMES[which],Color("e9ddbe"),1.3)
				KEY_R:
					if selection==Mission.Mode.RANGE:start_mode(selection)
		elif page==Page.HOME:
			match k:
				KEY_TAB:choose("garage")
				KEY_Q:choose("prevarea")
				KEY_E:choose("nextarea")
				KEY_UP,KEY_W,KEY_LEFT:selection=(selection+3)%4
				KEY_DOWN,KEY_S,KEY_RIGHT:selection=(selection+1)%4
				KEY_1,KEY_2,KEY_3,KEY_4:selection=k-KEY_1
				KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:start_mode(selection)
			return
		elif k in [KEY_ENTER,KEY_KP_ENTER]:
			if page==Page.PAUSED:back()
			elif page==Page.RESULTS:start_mode(selection,active.stage if has_reserve() else 0)
			else:back()
			return
	if page==Page.BATTLE:
		if show_map:
			_map_input(event)
			return
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:block_shot=false
		if event is InputEventKey and event.physical_keycode==KEY_C:sight.set_free(event.pressed)
		if event is InputEventMouseMotion:
			if not show_map:sight.look(event.relative)
		elif event is InputEventMouseButton and event.pressed and not show_map:
			match event.button_index:
				MOUSE_BUTTON_LEFT:ask_fire=not block_shot
				MOUSE_BUTTON_RIGHT:sight.scope(1 if sight.zoom==0 else 0,active)
				MOUSE_BUTTON_WHEEL_UP:sight.wheel(1,active)
				MOUSE_BUTTON_WHEEL_DOWN:sight.wheel(-1,active)
	else:
		if event is InputEventMouseMotion:ui.point_at(event.position)
		if page==Page.INSPECT and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
			var step:=1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1
			choose("part_"+str(posmod(part_id+step,Systems.LABELS.size())))
			return
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
			var item:String=ui.point_at(event.position)
			if not item.is_empty():choose(item)

func note(text:String,col:Color,time:=2.1)->void:
	status=text
	note_total=time
	rec_color=col
	note_t=time

func _key(a:Key,b:Key)->float:
	return float(Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b))

func _physics_process(dt:float)->void:
	if page!=Page.BATTLE or not active:return
	sight.advance(dt,active)
	var cmd:Dictionary={"yaw":sight.aim_yaw,"pitch":sight.aim_pitch}
	if show_map:cmd.brake=true
	elif test:
		cmd.merge(override_input,true)
	else:
		cmd.gas=_key(KEY_W,KEY_UP)-_key(KEY_S,KEY_DOWN)
		cmd.steer=_key(KEY_A,KEY_LEFT)-_key(KEY_D,KEY_RIGHT)
		cmd.brake=Input.is_physical_key_pressed(KEY_SPACE)
		if block_shot and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):block_shot=false
		cmd.fire=not block_shot and (ask_fire or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) and not sight.free_look
		cmd.smoke=ask_smoke
	ask_smoke=false
	ask_fire=false
	cmd.merge(service_orders,true)
	service_orders.clear()
	active.advance(dt,cmd)
	if active.units.size()>cars.size():_spawn(active.units.size())
	for e in active.events:
		fx.event(e)
		match e.type:
			"fire":
				if e.who==0:sight.shake(.97)
			"wave":note(e.text,Color("f5cb78"),3.5)
			"impact":
				if e.get("material","")=="river":land.splash(e.p)
				if e.victim==0:
					sight.shake(.71 if e.critical else .31)
					if e.has("report") and active.player.live():note(Systems.label(e.report),Color("ff9b6e") if e.critical else Color("dddcc9"),1.52)
				if e.who==0 and e.victim>=0 and e.has("report"):
					var message:String=Systems.label(e.report)
					if e.kill:message="Противник покинул танк" if e.report.loss==Systems.Loss.CREW else "Детонация у противника"
					note(message,Color("ffb671") if e.kill else Color("ebe6ce"),1.82)
				elif e.who==0 and e.victim>0 and active.units[e.victim].team==0:note("Союзник на линии огня",Color("a8c7cc"),1.4)
			"service":note(e.text,Color("b3daae"),1.6)
			"burned":
				if e.who==0:note("Машина противника сгорела",Color("ffb671"),2.3)
			"blast_track":
				if e.victim==0:note("Сбита гусеница",Color("ff9467"),1.6)
				elif e.who==0:note("Сбита гусеница противника",Color("ffcf98"),1.6)
			"smoke":note("Завеса поставлена",Color("d1ddde"),1.24)
	active.events.clear()
	if active.state!=Mission.Result.PLAY:
		for v in cars:v.sync(dt,v.model.position.distance_to(camera.position))
		page=Page.RESULTS
		if active.state==Mission.Result.WON:
			level_best[selection]+=1
			_write_options()
		_cursor(false)
		show_map=false
		ui.reset()

func _process(dt:float)->void:
	if not active:return
	dt=minf(dt,.08)
	wall_time+=dt
	if page==Page.HOME or (page in [Page.SETTINGS,Page.HELP] and previous==Page.HOME):
		sight.menu(dt,active)
		land.step(dt,camera.position)
		fx.advance(dt,active,false)
	elif page==Page.BATTLE:
		note_t=maxf(0,note_t-dt)
		for v in cars:
			v.visible=v.model.id!=0 or sight.zoom==0
			v.sync(dt,v.model.position.distance_to(camera.position)/(1. if sight.zoom==0 else 3.45 if sight.zoom==1 else 7.3))
		land.step(dt,camera.position)
		land.contact(active.player)
		land.wear.tracks(active)
		fx.advance(dt,active,true)
	elif page==Page.RESULTS:
		cars[0].visible=true
		sight.aftermath(dt,active)
		land.step(dt,camera.position)
		fx.advance(dt,active,not active.player.live())
	ui.queue_redraw()
