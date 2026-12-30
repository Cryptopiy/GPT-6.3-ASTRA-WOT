extends "res://lab/hud_test.gd"
## Offline integration test. Run with godot --headless --script lab/first_run.gd
## Real Command input, simulation, journal and visor. The provided flat test
## ground replaces river.bin and we never instantiate the presentation assets.

const SIZES:=[Vector2(960,540),Vector2(1280,720),Vector2(1440,900),Vector2(1920,810)]
var garages:=0
var sorties:=0
var practice_hits:=0

# Command.land is typed. Forward the terrain interface to the existing flat
# fixture so task selection and start() run through their normal code paths.
class Ground extends Command.Land:
	var flat:=Flat.new()
	func _init()->void:pass
	func height(p:Vector2)->float:return flat.height(p)
	func wet(p:Vector2)->bool:return flat.wet(p)
	func road(_p:Vector2)->bool:return false
	func traction(p:Vector2)->float:return flat.traction(p)
	func resolve(p:Vector2,r:float)->Vector2:return flat.resolve(p,r)
	func is_free(p:Vector2,r:float=2.)->bool:return flat.is_free(p,r)
	func cast(a:Vector3,b:Vector3,mode:int=0)->Dictionary:return flat.cast(a,b,mode)
	func route(a:Vector2,b:Vector2,avoid:PackedVector2Array=PackedVector2Array())->PackedVector2Array:
		return flat.route(a,b,avoid)
	func rush(p:Vector2,d:Vector2,v:float,h:bool)->void:flat.rush(p,d,v,h)
	func impact(contact:Dictionary,power:float,d:Vector3)->void:flat.impact(contact,power,d)

class Bench extends Command:
	func _mount_showcase()->void:
		gallery_state=sim.pose_for_display(START,PI-.085,.295,.06)
	func _new_squad()->void:pass
	func _sync_models(_dt:float,_conceal:=false)->void:pass

func _set_up()->void:
	app=Bench.new()
	app.qa=true
	app.land=Ground.new()
	app.book=DiagramBook.new()
	app.audio=Command.Sound.new()
	app.section=Command.XRay.new()
	app.effects=Command.Plumes.new()
	app.effects.quality=0
	app.add_child(app.audio)
	app.add_child(app.section)
	app.add_child(app.effects)
	app.camera=Camera3D.new()
	root.add_child(app.camera)
	app.rig=Command.Sight.new(app.camera)
	ui=Command.UI.new()
	app.ui=ui
	ui.game=app
	ui.debug=true
	root.add_child(ui)

func _launch()->void:
	app.cfg=Ops.new()
	app.cfg.initialize(true)
	app.sequence=0
	app.reset_orbit()
	app.yard()
	app.ready_for_input=true

func _bounds(label:String)->Rect2:
	for item in ui.debug_shapes:
		if item.msg==label:return item.rect
	return Rect2()

func _line(low:float,high:float)->String:
	var text:=""
	for item in ui.debug_shapes:
		var y:float=item.rect.get_center().y
		if y>=low and y<high:text+=item.msg
	return text

func _legibility(note:String,minimum:int)->void:
	for item in ui.debug_shapes:
		if item.size<minimum:issues[note+" small "+item.msg]=item.size

func _showroom_clearance()->void:
	# Sample the idle orbit with the real camera and the vehicle's hardpoints.
	# These are geometric checks, independent of the omitted render meshes.
	var s:Dictionary=app.gallery_state
	var points:=[s.muzzle,s.turret.origin,s.gun.origin]
	for part in s.parts.values():points.append(s.pose*part)
	for offset in [-.061,0.,.061]:
		app.rig.showroom(s,app.land,app.garage_yaw+offset,app.garage_el,app.garage_dist,app.garage_dist*.193,0.)
		var clear:=true
		for point in points:
			var px:Vector2=ui.to_screen(point)
			if not px.is_finite() or ui.hit(px*ui.scale_px)!="":clear=false
		test(clear,"garage controls clear of tank at "+str(offset))

func _yard_check(car:int,mode:int,first:bool)->void:
	var note:="garage %d %d %s"%[car,mode,"first" if first else "repeat"]
	var before:=career_totals()
	await draw(M.YARD,note)
	garages+=1
	_legibility(note,14)
	test(app.cfg.mission==mode and app.cfg.model==car,note+" choice")
	test(app.units[0].type==car and app.sim.mode==mode,note+" simulation")
	test(_shown("Первая тренировка" if first else "Тренировка"),note+" visible training route")
	test(_shown("НА ПОЛИГОН" if mode==3 else "В БОЙ") and _shown("ENTER"),note+" drive")
	test(_shown("Другой танк") and _shown("TAB") and _shown("Устройство"),note+" vehicle controls")
	for i in 4:
		var key_box:=_bounds(str(i+1))
		var name_box:=_bounds(Ops.MODES[i])
		var id:="task_"+str(i)
		test(key_box.has_area() and ui.hit(key_box.get_center()*ui.scale_px)==id,note+" numeric shortcut")
		test(name_box.has_area() and ui.hit(name_box.get_center()*ui.scale_px)==id,note+" row")
	test(ui.hit(_bounds("Первая тренировка" if first else "Тренировка").get_center()*ui.scale_px)=="task_3",note+" training hitbox")
	test(ui.hit(ui.size*Vector2(.65,.48))=="",note+" tank remains draggable")
	if first and mode==0:_showroom_clearance()
	var s:Dictionary=app.units[0]
	var cycle:=("%.2f с"%s.cycle).replace(".",",")
	var stock:="Не ограничен" if mode==3 else "%d снарядов"%(s.stock[0]+s.stock[1])
	for value in [cycle,stock,["219 м/с","238 м/с"][car]]:
		var rect:=_bounds(value)
		test(rect.has_area() and ui.hit(rect.get_center()*ui.scale_px)=="change",note+" shown "+value)
		test(rect.position.y>ui.height-150.,note+" data below tank")
	test(before==career_totals(),note+" read-only")
	if not first and mode!=3:test(_shown("×%d"%app.cfg.wins[mode]),note+" wins")
	var anchor:=_bounds(Ops.MODES[mode])
	var other:=Ops.MODES[(mode+1)%4] as String
	var second:=_bounds(other)
	move(button("task_"+str((mode+1)%4)),Vector2.ZERO)
	await draw(M.YARD,"hover")
	test(app.cfg.mission==mode and anchor==_bounds(Ops.MODES[mode]) and second==_bounds(other),note+" stable hover")

func _long_profile()->void:
	var c:Ops=app.cfg
	c.attempts=2_000_000_001
	c.targets=1_111_111_111
	c.hits=1_234_567_890
	c.rounds=2_123_456_789
	c.elapsed=9876543210.
	c.wins=[123456789,543210000,1222222222,0]
	c.best=[60000,987654321,360000,0]
	c.hints=false
	c.colourblind=true
	c.show_fps=true

func _garage_matrix()->void:
	_launch()
	test(app.cfg.mission==0 and app.cfg.model==0,"first launch defaults")
	for visit in 2:
		if visit:
			app.yard()
			await draw(M.YARD,"return before score")
			test(_shown("Тренировка") and not _shown("Первая тренировка"),"return without tally")
			_long_profile()
		for car in 2:
			if app.cfg.model!=car:
				key(KEY_TAB)
				await draw(M.YARD,"model change")
			for m in 4:
				if visit:click("task_"+str(m))
				else:key(KEY_1+m)
				await _yard_check(car,m,visit==0)
				if visit:
					key(KEY_ENTER)
					app._physics_process(1./60.)
					await draw(M.SORTIE,"drive "+str(m))
					sorties+=1
					test(app.sim.model==car and app.sim.mode==m and app.stats.shots==0,"Enter starts current choice")
					app.yard()
					await draw(M.YARD,"after drive")
		key(KEY_F1)
		await draw(M.KEYS,"help")
		_legibility("help",14)
		for key_name in ["W / S","A / D","Esc → X","Ctrl + ЛКМ","Shift + ЛКМ","4 → Enter","F11"]:
			test(_shown(key_name),"guide "+key_name)
		for pair in [["W / S","Выбрать узел или члена экипажа"],["ЛКМ","Нажми для выстрела, удерживай для серии"],
				["C","Удерживай для свободного обзора"],["M","До выезда — план, в бою — карта без паузы"]]:
			var description:=_bounds(pair[1])
			var matched:=false
			for item in ui.debug_shapes:
				if item.msg==pair[0] and absf(item.rect.get_center().y-description.get_center().y)<5.:
					matched=item.rect.end.x<description.position.x
			test(description.has_area() and matched,"key paired with "+pair[1])
		key(KEY_ESCAPE)
		await draw(M.YARD,"after guide")
		click("service")
		await draw(M.RECORD,"journal")
		_legibility("journal",14)
		if visit:test(_shown("1234567890 / 2123456789"),"uncropped hit ratio")
		key(KEY_ESCAPE)
		await draw(M.YARD,"after journal")

func _ticks(frames:int)->void:
	for frame in frames:app._physics_process(1./60.)

func _navigation()->void:
	_launch()
	app.cfg.cfg.set_value("sortie","area",0)
	await draw(M.YARD,"saved settings, no completed battles")
	test(_shown("Тренировка") and _shown("4"),"returning shortcut")
	click("change")
	await draw(M.YARD,"switch via figures")
	test(app.cfg.model==1,"figures select other vehicle")
	var center:Vector2=ui.size*Vector2(.65,.48)
	mouse(center,MOUSE_BUTTON_LEFT,true)
	move(center+Vector2(180.,0.),Vector2(180.,0.))
	mouse(center,MOUSE_BUTTON_LEFT,false)
	await draw(M.YARD,"orbit")
	test(_shown("Исходный вид") and app.garage_moved>0.,"drag rotates")
	key(KEY_C)
	key(KEY_S)
	test(app.cfg.mission==1 and app.garage_moved==0.,"S and reset view")
	key(KEY_W)
	key(KEY_M)
	await draw(M.BRIEF,"plan first")
	var box:Rect2=ui.chart_box()
	var a:Vector2=app.chart.project(box,Vector2(0.,135.))*ui.scale_px
	var b:Vector2=app.chart.project(box,Vector2(0.,-56.))*ui.scale_px
	tap(a)
	tap(b,2)
	tap(a,1)
	test(app.chart.stops.size()==2 and app.stats.order.is_finite(),"path, Ctrl point and Shift order")
	tap(a,0,MOUSE_BUTTON_WHEEL_UP)
	mouse(a,MOUSE_BUTTON_LEFT,true)
	move(a+Vector2(30.,0.),Vector2(30.,0.))
	mouse(a+Vector2(30.,0.),MOUSE_BUTTON_LEFT,false)
	test(app.chart.zoom==1 and app.chart.stops.size()==2,"zoom and drag without placing")
	key(KEY_SPACE)
	key(KEY_ENTER)
	_ticks(1)
	await draw(M.SORTIE,"from briefing")
	test("Карта без паузы" in _line(ui.height-42.,ui.height),"map warning in controls")
	key(KEY_M)
	await draw(M.SORTIE,"live map")
	var clock0:float=app.stats.clock
	tap(a,0,MOUSE_BUTTON_RIGHT)
	_ticks(3)
	test(app.planning and app.stats.clock>clock0 and app.chart.stops.is_empty() and not app.stats.order.is_finite(),"map runs, right click cancels")
	key(KEY_M)
	key(KEY_SHIFT)
	key(KEY_SHIFT,false)
	test(app.rig.scope==1,"tap for scope")
	await draw(M.SORTIE,"scope bindings")
	test("Удерживай для обзора" in _line(ui.height-42.,ui.height),"hold C hint")
	key(KEY_C)
	tap(center)
	await draw(M.SORTIE,"free look")
	test("Отпусти C" in _line(ui.height-42.,ui.height),"free look release cue")
	test(app.rig.free and not app._controls().trigger,"hold C blocks fire")
	key(KEY_C,false)
	test(not app.rig.free,"release C")

func _round(at:Vector3,expected:int)->void:
	_look(at,1)
	_ticks(maxi(92,ceili(app.units[0].loading*60.)+20))
	var prior:int=app.stats.shots
	test(app.sim.trace().victim==expected,"aim for "+str(expected))
	tap(ui.size*.5)
	_ticks(1)
	test(app.stats.shots==prior+1 and not app.sim.shells.is_empty(),"tap fires one shell")
	test(app.sim.shells[0].launch==[219.,238.][app.cfg.model],"displayed muzzle speed in flight")
	await range_page("in flight")
	test(not _shown("Мимо. Дай орудию навестись."),"no premature miss")
	_ticks(86)
	test(app.stats.shots==prior+1,"released trigger")

func _tutorial(car:int)->void:
	_launch()
	if car:key(KEY_TAB)
	await draw(M.YARD,"first choice")
	var before:=career_totals()
	if car:tap(_bounds("Первая тренировка").get_center()*ui.scale_px)
	else:key(KEY_4)
	await draw(M.YARD,"selected range")
	test(app.cfg.mission==3 and app.stats.clock==0.,"4 selects only")
	key(KEY_ENTER)
	await range_page("begin")
	test(_shown("ПКМ   Прицел    ·    ЛКМ   Выстрел"),"initial fire controls")
	await _round(Vector3(350,0,262),-1)
	await range_page("miss")
	test(app.stats.hits==0 and _shown("Мимо. Дай орудию навестись."),"settled miss")
	var spot:Vector3=app.units[1].pose*Vector3(.45,1.17,0.)
	await _round(spot,1)
	await range_page("review available")
	test(app.stats.hits==1 and app.book.outgoing.size()==1,"actual recorded hit")
	if app.stats.hits==1:practice_hits+=1
	test(_shown("Разбери попадание через паузу") and _shown("Выбор узла в разборе"),"contextual review")
	key(KEY_H)
	app.cfg.colourblind=true
	await range_page("review hidden")
	test(not _shown("Выбор узла в разборе") and not _shown("Разбери попадание через паузу"),"H hides optional guidance")
	key(KEY_ESCAPE)
	await draw(M.BREAK,"review in pause")
	test(_shown("Затем выбери вкладку «По целям»"),"review remains discoverable")
	key(KEY_X)
	await draw(M.MECHANIC,"open review")
	key(KEY_TAB)
	await draw(M.MECHANIC,"select outgoing")
	test(app.book.type==2 and app.book.current().id==1,"review actual outgoing hit")
	var part:int=app.book.part
	key(KEY_S)
	test(app.book.part==(part+1)%13,"S next part")
	key(KEY_W)
	test(app.book.part==part,"W previous part")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	key(KEY_H)
	_ticks(275)
	await range_page("after review")
	test(_shown("Удерживай ЛКМ для серии выстрелов") and not _shown("Выбор узла в разборе"),"card expired")
	var prior:int=app.stats.shots
	app.scripted={"trigger":true}
	_ticks(ceili(app.units[0].cycle*60.)+10)
	app.scripted={}
	test(app.stats.shots==prior+2,"held trigger fires again after reload")
	key(KEY_ESCAPE)
	await draw(M.BREAK,"leave training")
	click("home")
	key(KEY_ENTER)
	await draw(M.YARD,"unscored return")
	test(career_totals()==before and _shown("Тренировка"),"career and return")

func _emergency(car:int)->void:
	_launch()
	if car:key(KEY_TAB)
	key(KEY_2)
	key(KEY_ENTER)
	var ally:Vector3=app.units[1].pose*Vector3(0.,1.1,0.)
	_look(ally,1)
	var me=app.sim.vehicles[0]
	me.faults={"right":15.3,"motor":9.}
	me.blaze=10.1
	app.cfg.show_fps=true
	app.cfg.colourblind=car==1
	_ticks(1)
	app.notify_driver("Пожар! Задействуйте огнетушитель",app.WARNING)
	await _warning(true,"fire with ally")
	var row:=_line(ui.height-149.,ui.height-108.)
	test("ПОЖАР" in row and "F" in row and "Потушить" in row,"priority fire")
	test(not _shown(app.message) and "ремонт" not in row,"no stale or duplicate instruction")
	var anchor:=_bounds("Потушить")
	key(KEY_H)
	key(KEY_X)
	_ticks(10)
	app.notify_driver("Последняя атака · мост, запад и восток")
	await _warning(true,"fire and orders")
	test(_bounds("Потушить")==anchor and _shown(app.message),"countdown stable, orders visible")
	test(_bounds(app.message).position.y>ui.mid.y+173. and _bounds(app.message).end.y<ui.height-149.,"message clears sight and alert")
	test(_line(ui.height-42.,ui.height).is_empty(),"optional tips off")
	key(KEY_F)
	_ticks(1)
	await _warning(true,"fire out")
	test(me.blaze==0. and me.bottles==1 and _shown("Начать ремонт"),"F extinguishes, R now available")
	key(KEY_X)
	me.speed=3.
	_ticks(1)
	await draw(M.SORTIE,"moving with faults")
	test(_shown("Остановись и нажми R"),"moving repair advice")
	key(KEY_R)
	_ticks(1)
	await draw(M.SORTIE,"braking")
	test(me.fixing and _shown("ОСТАНОВКА") and _shown("Отменить ремонт"),"repair waits for stop")
	_ticks(40)
	await draw(M.SORTIE,"under repair")
	test(_shown("РЕМОНТ") and _shown("Отменить ремонт"),"repair countdown")
	me.bottles=0
	me.smoke=0
	me.smoke_wait=12.
	me.blaze=8.
	_ticks(1)
	key(KEY_F)
	await draw(M.SORTIE,"no bottles")
	row=_line(ui.height-149.,ui.height-108.)
	test("Нет огнетушителей" in row and "ПОЖАР" in row and "F" not in row,"no false action while burning")
	test(not _shown("Отменить ремонт") and not _shown("Тушить"),"fire overrides repair")
	test(_shown("Дымовые шашки") and not _shown("Q") and not _shown("12 с"),"no cooldown after last smoke")
	me.blaze=0.
	key(KEY_R)
	_ticks(1)
	await draw(M.SORTIE,"repair canceled")
	test(not me.fixing and _shown("Начать ремонт"),"R cancels")
	me.faults.clear()
	me.seats_wait=2.
	me.stun=3.
	_ticks(1)
	await draw(M.SORTIE,"crew change")
	test(_shown("СМЕНА МЕСТ") and not _shown("ОГЛУШЕНИЕ"),"one condition at a time")
	_ticks(125)
	await draw(M.SORTIE,"stunned")
	test(_shown("ОГЛУШЕНИЕ") and _shown("Огонь недоступен"),"stunned state")

func _long_numbers()->void:
	_launch()
	key(KEY_4)
	key(KEY_ENTER)
	app.cfg.show_fps=true
	app.sim.shots=2_123_456_789
	app.sim.hits=1_234_567_890
	app.sim.kills=1_111_111_111
	app.stats=app.sim.status()
	var original:Font=ui.strong
	ui.strong=ui._system(["DejaVu Sans","Arial"],650)
	await range_page("ten digits")
	ui.strong=original
	key(KEY_ESCAPE)
	app.yard()
	key(KEY_3)
	key(KEY_ENTER)
	app.sim.shots=2_123_456_789
	app.sim.hits=1_234_567_890
	app.sim.kills=1_111_111_111
	app.sim.clock=9876543210.
	app.book.distance=2012345678.5
	app.sim.wreck(app.sim.vehicles[0],2,"Машина потеряна")
	_ticks(1)
	await draw(M.RESULT,"long outcome")
	result_columns()
	_legibility("long outcome",14)
	test(_shown("2012345679 м") and _shown(Ops.clock_text(app.stats.clock)),"time and distance")

func run()->void:
	_set_up()
	for view in SIZES:
		await size_at(view)
		await _garage_matrix()
		await _navigation()
		for car in 2:
			await _tutorial(car)
			await _emergency(car)
		await _long_numbers()
		print("FIRST RUN ",view," garages=",garages," starts=",sorties," pages=",pages," failures=",failures)
	print("FIRST RUN LABEL REVIEW ",issues.size())
	for problem in issues.keys().slice(0,25):prints(problem,issues[problem])
	test(issues.is_empty(),"bounds, font sizes and intersections")
	test(garages==SIZES.size()*16 and sorties==SIZES.size()*8,"complete garage and launch matrix")
	test(practice_hits==SIZES.size()*2,"training hit for both vehicles at every size")
	print("FIRST RUN ",checks-failures,"/",checks)
	ui.queue_free()
	app.camera.queue_free()
	app.free()
	await process_frame
	quit(1 if failures>0 else 0)
