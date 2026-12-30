extends "res://lab/engage.gd"
## godot --headless --audio-driver Dummy --fixed-fps 60 --path . --script res://lab/input_test.gd -- --qa --test-logic
## Run deployment.tscn inside a private viewport. Feed it real events, not
## action names or a scripted trigger. The OS and the player's profile stay out.
const RU:={KEY_W:"Ц",KEY_S:"Ы",KEY_A:"Ф",KEY_D:"В",KEY_M:"Ь",KEY_X:"Ч",
	KEY_Z:"Я",KEY_C:"С",KEY_Q:"Й",KEY_H:"Р",KEY_G:"П",KEY_V:"М"}
const L:=MOUSE_BUTTON_LEFT
const R:=MOUSE_BUTTON_RIGHT
const UP:=MOUSE_BUTTON_WHEEL_UP
const DOWN:=MOUSE_BUTTON_WHEEL_DOWN
var panel:=SubViewport.new()
var held:=false
var sends:=0
var echoes:=0
var repeated:=0
var layouts:=0
var blurs:=0
var completed:=0
var records:=0
var endings:=0
var suite:="setup"
var errors:={}

func test(value:bool,label:String)->void:
	checks+=1
	if value:return
	failures+=1
	if not errors.has(label):print("FAILED ",suite," / ",label)
	errors[label]=errors.get(label,0)+1

func _send(event:InputEvent)->void:
	panel.push_input(event,true)
	sends+=1

func _key_event(k:int,down:bool,repeat:=false,alt:=false)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=k
	e.keycode=RU[k].unicode_at(0) if RU.has(k) else k
	if RU.has(k):
		e.unicode=RU[k].to_lower().unicode_at(0)
		layouts+=1
	e.alt_pressed=alt
	e.pressed=down
	e.echo=repeat
	if repeat:echoes+=1
	_send(e)

func _selection()->Array:
	return [app.screen,app.previous,app.prompt,app.planning,app.field_panel,app.sequence,
		app.cfg.mission,app.cfg.model,app.cfg.show_fps,app.option,app.book.type,
		app.book.pointer,app.book.part,app.book.spatial,app.book.profile]

func _press(k:int)->void:
	_key_event(k,true)
	# Check each echo. Two unwanted toggles could mask each other.
	var once:=_selection()
	for i in 2:
		_key_event(k,true,true)
		if _selection()!=once:
			repeated+=1
			print("Repeated action ",suite," key=",k," echo=",i+1)
	_key_event(k,false)

# Also used by the existing tap(), click() and range aiming helpers.
func mouse(at:Vector2,b:int,down:bool,m:=0)->void:
	var e:=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.button_index=b
	e.pressed=down
	e.ctrl_pressed=m==2
	e.shift_pressed=m==1
	e.canceled=m==-1
	if b==L:held=down
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	if down:e.button_mask|=1 << (b-1)
	_send(e)

func move(at:Vector2,rel:Vector2)->void:
	var e:=InputEventMouseMotion.new()
	e.position=at
	e.global_position=at
	e.relative=rel
	e.screen_relative=rel
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	_send(e)

func _page(want:int)->void:
	test(app.screen==want,"expected "+str(want)+" got "+str(app.screen))
	ui.queue_redraw()
	await process_frame
	await process_frame
	pages+=1
	test(not ui.debug_shapes.is_empty(),"visible interface")
	test(app.qa and app.cfg.in_memory and app.ready_for_input,"QA stayed isolated")

func _blur()->void:
	var model:int=app.cfg.model
	_key_event(KEY_TAB,true,false,true)
	_key_event(KEY_TAB,false,false,true)
	test(app.cfg.model==model,"Alt+Tab is not a model switch")
	app._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	test(not app.focused,"focus loss reaches the controller")
	var fps:bool=app.cfg.show_fps
	_press(KEY_F3)
	test(app.cfg.show_fps==fps,"ignore keys while unfocused")
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	app._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	test(app.focused,"focus restored")
	blurs+=1

func _garage()->void:
	suite="garage"
	await _page(M.YARD)
	var p:Vector2=ui.size*Vector2(.71,.41)
	var dist:float=app.garage_dist
	tap(button("drive"),0,UP)
	test(app.garage_dist==dist,"wheel over launch button")
	dist=app.garage_dist
	tap(Vector2(-12.,-12.),0,DOWN)
	test(app.garage_dist==dist,"wheel outside garage")
	_press(KEY_C)
	dist=app.garage_dist
	tap(p,0,UP)
	test(app.garage_dist<dist,"showroom wheel")
	mouse(p,L,true)
	move(p+Vector2(50,5),Vector2(50,5))
	test(app.orbit and app.garage_moved>0.,"start garage turn")
	_press(KEY_TAB)
	var yaw:float=app.garage_yaw
	move(p,Vector2(-50,-5))
	test(not app.orbit and app.garage_yaw==yaw,"model switch ends orbit")
	mouse(p,L,false)
	_press(KEY_TAB)
	_press(KEY_C)
	mouse(p,L,true)
	_press(KEY_S)
	move(p,Vector2(15,0))
	test(not app.orbit and app.garage_moved==0.,"task switch ends orbit")
	mouse(p,L,false)
	_press(KEY_W)
	test(app.cfg.mission==0 and app.cfg.model==0,"physical W/S and Tab")
	mouse(p,L,true)
	_press(KEY_F1)
	await _page(M.KEYS)
	_press(KEY_ESCAPE)
	await _page(M.YARD)
	yaw=app.garage_yaw
	move(p,Vector2(26,0))
	test(not app.orbit and app.garage_yaw==yaw,"help releases garage turn")
	mouse(p,L,false)
	click("settings")
	await _page(M.OPTIONS)
	_press(KEY_S)
	test(app.option==1,"one settings step per press")
	_press(KEY_ESCAPE)
	await _page(M.YARD)
	click("service")
	await _page(M.RECORD)
	_press(KEY_KP_ENTER)
	await _page(M.YARD)

func _planning()->void:
	suite="plan"
	_press(KEY_M)
	await _page(M.BRIEF)
	var a=app.chart
	var p:Vector2=a.project(ui.chart_box(),Vector2(0,135))*ui.scale_px
	mouse(p,L,true)
	mouse(p,L,false,-1)
	test(a.stops.is_empty() and not a.drag_at.is_finite(),"cancelled release places no point")
	tap(p,0,R)
	mouse(p,L,true)
	_blur()
	mouse(p,L,false)
	test(a.stops.is_empty() and app.screen==M.BRIEF,"late release after blur places no point")
	tap(p,0,R)
	tap(button("back"),0,UP)
	test(a.zoom==0,"wheel outside plan")
	tap(p,0,UP)
	mouse(p,L,true)
	move(p+Vector2(45,0),Vector2(45,0))
	var focus:Vector2=a.focus
	test(a.dragging and a.zoom==1,"live pan")
	_blur()
	move(p+Vector2(125,0),Vector2(80,0))
	test(a.focus==focus and not a.drag_at.is_finite() and not a.dragging,"no pan after refocus")
	mouse(p,L,false)
	mouse(p,L,true)
	move(p+Vector2(22,0),Vector2(22,0))
	mouse(p+Vector2(22,0),L,false)
	test(not a.dragging and not a.drag_at.is_finite() and a.stops.is_empty(),"pan release ends gesture")
	mouse(p,L,true)
	move(p+Vector2(26,0),Vector2(26,0))
	_press(KEY_ESCAPE)
	test(not a.drag_at.is_finite() and not a.dragging,"close plan during drag")
	mouse(p,L,false)
	await _page(M.YARD)

func _cutaway()->void:
	suite="inspection"
	_press(KEY_X)
	await _page(M.MECHANIC)
	var view=app.section
	var pane:Rect2=ui.xray_box()
	var p:Vector2=pane.get_center()*ui.scale_px
	var title:Vector2=(pane.position+Vector2(51,21))*ui.scale_px
	var overview:=button("overview")
	var original:float=view.heading
	var part:int=app.book.part
	tap(Vector2(5,5),0,UP)
	test(app.book.part==part,"dead margin cannot cycle parts")
	part=app.book.part
	tap(button("partnext"),0,DOWN)
	test(app.book.part==posmod(part+1,13),"wheel over active component controls")
	tap(button("partnext"),0,UP)
	test(app.book.part==part,"wheel returns to component")
	tap(title,0,UP)
	test(view.zoom==1.,"title is not the 3D lens")
	tap(p,0,R)
	step(1)
	tap(p,0,UP)
	test(view.zoom>1.,"wheel over 3D model")
	mouse(overview,L,true)
	move(overview+Vector2(8,0),Vector2(8,0))
	mouse(overview+Vector2(8,0),L,false)
	step(1)
	test(view.zoom==1. and is_equal_approx(view.heading,original),"overview wins over orbit inside button")
	tap(p,0,UP)
	tap(overview,0,R)
	step(1)
	test(view.zoom==1.,"right click on overview")
	mouse(p,L,true)
	move(p+Vector2(20,0),Vector2(20,0))
	var yaw:float=view.heading
	test(view.drag_now and not is_equal_approx(original,yaw),"rotate model")
	_blur()
	move(p+Vector2(60,0),Vector2(40,0))
	test(view.heading==yaw and not view.drag_now,"no 3D turn after blur")
	mouse(p,L,false)
	click("part_5")
	step(1)
	var on_part:Vector2=view.project(view.anchors[2],pane)*ui.scale_px
	mouse(on_part,L,true)
	mouse(on_part,L,false,-1)
	test(app.book.part==5 and not view.drag_now,"cancelled pick keeps part")
	mouse(p,L,true)
	_press(KEY_G)
	test(not app.book.spatial and not view.drag_now and not view.enabled,"diagram releases 3D")
	mouse(p,L,false)
	await _page(M.MECHANIC)
	click("part_8")
	test(app.book.part==8,"diagram button")
	_press(KEY_G)
	await _page(M.MECHANIC)
	mouse(p,L,true)
	_press(KEY_X)
	test(not view.drag_now and not view.enabled,"close 3D during turn")
	mouse(p,L,false)
	await _page(M.YARD)

func _launch(car:int,mission:int)->void:
	await _page(M.YARD)
	if app.cfg.model!=car:
		_press(KEY_TAB)
		await _page(M.YARD)
	if car:click("task_"+str(mission))
	else:_press(KEY_1+mission)
	await _page(M.YARD)
	test(app.cfg.model==car and app.units[0].type==car and app.cfg.mission==mission,"garage selection")
	if car:click("plan")
	else:_press(KEY_M)
	await _page(M.BRIEF)
	var a=app.chart
	var box:Rect2=ui.chart_box()
	var me:Vector2=app.units[0].p
	var dir:=Vector2.DOWN if mission==1 else Vector2.UP
	tap(a.project(box,me+dir*52.)*ui.scale_px)
	tap(a.project(box,me+dir*96.)*ui.scale_px,2)
	tap(a.project(box,me+dir*54.+Vector2(13,0))*ui.scale_px,1)
	var stops:PackedVector2Array=a.stops.duplicate()
	var order:Vector2=a.last_order
	test(stops.size()==2 and order.is_finite()==(mission!=3),"plan and independent wing order")
	var serial:int=app.sequence
	var go:=button("drive")
	if car:mouse(go,L,true)
	else:_press(KEY_ENTER)
	await _page(M.SORTIE)
	step(3)
	if car:mouse(go,L,false)
	test(app.sequence==serial+1 and app.sim.model==car and app.sim.mode==mission,"one start")
	test(app.stats.shots==0 and app.models.size()==app.units.size(),"start press cannot fire")
	test(a.stops==stops and a.last_order==order,"plan survives start")

func _live_panels()->void:
	var p:Vector2=ui.size*.5
	var a=app.chart
	var now:float=app.stats.clock
	var profile:bool=app.book.profile
	_press(KEY_X)
	_press(KEY_Z)
	step(3)
	test(app.screen==M.SORTIE and app.field_panel and app.book.profile!=profile and app.stats.clock>now,"X and Z stay live")
	_press(KEY_X)
	test(not app.field_panel,"X closes status")
	var before:float=app.stats.clock
	mouse(p,L,true)
	_press(KEY_M)
	await _page(M.SORTIE)
	step(3)
	test(app.planning and app.stats.clock>before and app.stats.shots==0,"map keeps time and drops queued shot")
	mouse(p,L,false)
	var center:Vector2=ui.chart_box().get_center()*ui.scale_px
	tap(center,0,R)
	test(a.stops.is_empty() and not a.last_order.is_finite(),"map clears plan and order")
	var arm:float=app.rig.arm
	tap(button("fold"),0,UP)
	test(a.zoom==0 and app.rig.arm==arm,"inactive wheel cannot affect map or camera")
	tap(center,0,UP)
	mouse(center,L,true)
	move(center+Vector2(32,0),Vector2(32,0))
	test(a.dragging and a.focus.x<0.,"pan active map")
	_press(KEY_ESCAPE)
	step(3)
	test(not app.planning and app.screen==M.SORTIE and app.stats.shots==0,"Esc folds held map without firing")
	test(not a.dragging and not a.drag_at.is_finite(),"fold clears pan")
	mouse(center,L,false)
	_press(KEY_M)
	await _page(M.SORTIE)
	var fold:=button("fold")
	mouse(fold,L,true)
	step(2)
	mouse(fold,L,false)
	step(2)
	test(not app.planning and app.stats.shots==0 and not app.fire_once,"fold button does not fire")
	var smoke:int=app.units[0].smoke
	mouse(p,L,true)
	_press(KEY_Q)
	_press(KEY_F1)
	await _page(M.KEYS)
	now=app.stats.clock
	step(5)
	_press(KEY_ESCAPE)
	await _page(M.BREAK)
	_press(KEY_ESCAPE)
	step(3)
	mouse(p,L,false)
	test(app.screen==M.SORTIE and is_equal_approx(app.stats.clock-now,3./60.),"help via battle returns to pause")
	test(app.stats.shots==0 and app.units[0].smoke==smoke and app.edge.is_empty(),"held fire and queued Q cleared")
	_key_event(KEY_C,true)
	mouse(p,L,true)
	_blur()
	var paused:float=app.stats.clock
	step(4)
	test(app.screen==M.BREAK and app.stats.clock==paused and not app.rig.free,"focus does not resume battle")
	_key_event(KEY_C,false)
	if app.screen==M.BREAK:_press(KEY_ESCAPE)
	step(3)
	mouse(p,L,false)
	test(app.stats.shots==0,"held mouse after refocus")
	_press(KEY_ESCAPE)
	await _page(M.BREAK)
	click("settings")
	await _page(M.OPTIONS)
	_press(KEY_ESCAPE)
	await _page(M.BREAK)
	click("help")
	await _page(M.KEYS)
	_press(KEY_F1)
	await _page(M.BREAK)
	var resume:=button("back")
	mouse(resume,L,true)
	step(3)
	mouse(resume,L,false)
	step(1)
	test(app.screen==M.SORTIE and app.stats.shots==0,"held resume button cannot shoot")
	mouse(p,L,true)
	mouse(p,L,false,-1)
	step(2)
	test(app.stats.shots==0,"cancelled trigger before physics")
	tap(p)
	step(3)
	test(app.stats.shots==1 and not app.fire_once,"fresh quick click shoots once")
	_press(KEY_ESCAPE)
	await _page(M.BREAK)
	var frozen:float=app.stats.clock
	_press(KEY_X)
	await _page(M.MECHANIC)
	var lens:Vector2=ui.xray_box().get_center()*ui.scale_px
	mouse(lens,L,true)
	move(lens+Vector2(35,6),Vector2(35,6))
	_press(KEY_ESCAPE)
	mouse(lens,L,false)
	await _page(M.BREAK)
	step(5)
	test(app.stats.clock==frozen and not app.section.drag_now,"inspection returns to frozen pause")

func _focus_map()->void:
	# Lose focus with a real pan in progress. A release while unfocused must
	# neither commit the order nor be required to enable the next fresh click.
	_press(KEY_M)
	await _page(M.SORTIE)
	var p:Vector2=ui.chart_box().get_center()*ui.scale_px
	tap(p,0,UP)
	mouse(p,L,true,2)
	move(p+Vector2(28.,0.),Vector2(28.,0.))
	var before:float=app.stats.clock
	var route:PackedVector2Array=app.chart.stops.duplicate()
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	mouse(p,L,false)
	_press(KEY_ESCAPE)
	step(4)
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	blurs+=1
	test(app.screen==M.BREAK and not app.planning and app.stats.clock==before,"blur during combat map pauses")
	test(not app.chart.drag_at.is_finite() and not app.chart.dragging and app.chart.stops==route,"blur discards pending map gesture")
	if app.screen==M.BREAK:_press(KEY_ESCAPE)
	step(2)
	test(app.screen==M.SORTIE and app.stats.shots==0,"safe combat return")

func _retry(by_mouse:bool)->void:
	var serial:int=app.sequence
	var clock:float=app.stats.clock
	for name in ["exit","home","retry"]:
		click(name)
		await _page(M.BREAK)
		test(app.prompt==name and ui.zones.size()==2,"exclusive "+name+" dialog")
		tap(Vector2(22,22))
		_press(KEY_X)
		test(app.screen==M.BREAK and app.prompt==name,"modal blocks commands")
		if name=="home":click("no")
		else:_press(KEY_ESCAPE)
		await _page(M.BREAK)
		test(app.prompt.is_empty() and app.sequence==serial and app.stats.clock==clock,"cancel "+name)
	click("exit")
	await _page(M.BREAK)
	_press(KEY_ENTER)
	await _page(M.BREAK)
	test(app.prompt.is_empty() and button("retry").x>0. and app.stats.clock==clock,"QA exit leaves usable pause")
	if not app.prompt.is_empty():_press(KEY_ESCAPE)
	await _page(M.BREAK)
	click("retry")
	await _page(M.BREAK)
	var yes:=button("yes")
	if by_mouse:mouse(yes,L,true)
	else:_press(KEY_KP_ENTER)
	await _page(M.SORTIE)
	step(3)
	if by_mouse:mouse(yes,L,false)
	test(app.sequence==serial+1 and app.prompt.is_empty() and app.stats.clock<.06,"single restart")
	test(app.stats.shots==0 and not app.planning and not app.field_panel and app.edge.is_empty(),"restart clears inputs")
	test(app.chart.stops.is_empty() and not app.chart.last_order.is_finite() and app.book.outgoing.is_empty(),"restart clears plan and journal")

func _journal()->void:
	# Use the physical sight direction and ordinary clicks for two independent
	# range hits. No edits to the targets, clocks or journal.
	for id in [1,2]:
		var spot:Vector3=app.units[id].pose*Vector3(.04,1.17,0.)
		point(spot)
		step(104)
		var limit:=540
		while not app.units[0].ready and limit>0:
			step(1)
			limit-=1
		point(spot)
		step(12)
		test(limit>0 and app.rig.impact_pred.victim==id,"target in sight")
		tap(ui.size*.5)
		step(90)
		test(app.stats.hits==id and app.book.outgoing.size()==id,"actual hit "+str(id))
	if app.book.outgoing.size()<2:return
	records+=app.book.outgoing.size()
	_press(KEY_ESCAPE)
	_press(KEY_X)
	await _page(M.MECHANIC)
	click("book_2")
	await _page(M.MECHANIC)
	var b=app.book
	var view=app.section
	var p:Vector2=ui.xray_box().get_center()*ui.scale_px
	test(b.type==2 and b.pointer==0,"latest outgoing")
	tap(button("back"),0,DOWN)
	test(b.pointer==0,"wheel on back cannot change hit")
	# Select the same starting record independently of the preceding assertion.
	click("book_2")
	await _page(M.MECHANIC)
	tap(p,0,UP)
	mouse(p,L,true)
	move(p+Vector2(24,0),Vector2(24,0))
	test(view.drag_now and view.zoom>1.,"inspecting hit")
	tap(button("older"),0,DOWN)
	test(b.pointer==1 and not view.drag_now and view.zoom==1. and is_same(view.surface,b.current().hit.frame),"wheel switches record before next motion")
	mouse(p,L,false)
	step(1)
	tap(button("newer"),0,UP)
	test(b.pointer==0,"wheel over newer")
	step(1)
	mouse(p,L,true)
	_press(KEY_D)
	test(b.pointer==1 and not view.drag_now and is_same(view.surface,b.current().hit.frame),"physical D during rotation")
	mouse(p,L,false)
	_press(KEY_A)
	test(b.pointer==0,"physical A")
	_press(KEY_SPACE)
	test(b.replay_time==0.,"replay")
	mouse(p,L,true)
	_press(KEY_TAB)
	test(b.type==0 and not view.drag_now,"tab cancels rotation")
	mouse(p,L,false)
	_press(KEY_X)
	_press(KEY_ESCAPE)
	await _page(M.SORTIE)

func _sustained_fire()->void:
	# Wait a full reload in each state, so an empty chamber cannot conceal
	# a leaked trigger. The controls never feed a scripted simulation command.
	var p:Vector2=ui.size*.5
	var cycle:=ceili(app.units[0].cycle*60.)+4
	step(cycle)
	var before:int=app.stats.shots
	mouse(p,L,true)
	step(1)
	test(app.stats.shots==before+1,"first round of held press")
	step(cycle)
	test(app.stats.shots==before+2,"same press fires again after reload")
	var live:int=app.stats.shots
	_press(KEY_M)
	_press(KEY_M)
	step(cycle)
	test(app.units[0].ready and app.stats.shots==live,"held across map stays silent after reload")
	mouse(p,L,false)
	mouse(p,L,true)
	step(1)
	test(app.stats.shots==live+1,"fire rearmed after map release")
	_press(KEY_ESCAPE)
	_press(KEY_X)
	_press(KEY_ESCAPE)
	_press(KEY_ESCAPE)
	step(cycle)
	test(app.units[0].ready and app.stats.shots==live+1,"held across pause and review stays silent")
	mouse(p,L,false)
	tap(p)
	step(1)
	test(app.stats.shots==live+2,"fresh tap after review")
	step(cycle)
	test(app.stats.shots==live+2,"released tap never repeats")
	print("TRIGGER ",suite," reload_ticks=",cycle," shots=",app.stats.shots-before)

func _result()->void:
	# Let the real defence finish without changing the victory condition.
	var limit:=9150
	while app.screen==M.SORTIE and limit>0:
		app._physics_process(1./60.)
		limit-=1
	test(app.screen==M.RESULT and not app.book.incoming.is_empty(),"natural defence result")
	if app.screen!=M.RESULT:return
	endings+=1
	await _page(M.RESULT)
	var total:int=app.cfg.attempts
	_press(KEY_X)
	await _page(M.MECHANIC)
	_press(KEY_ESCAPE)
	await _page(M.RESULT)
	var serial:int=app.sequence
	_press(KEY_ENTER)
	await _page(M.SORTIE)
	test(app.cfg.attempts==total and app.sequence==serial+1 and app.stats.shots==0 and app.book.incoming.is_empty(),"result retry only once")

func _home()->void:
	_press(KEY_ESCAPE)
	await _page(M.BREAK)
	click("home")
	await _page(M.BREAK)
	click("yes")
	await _page(M.YARD)
	test(app.prompt.is_empty() and app.stats.clock==0. and not app.planning and not app.orbit,"return to garage")

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not ("--qa" in args and "--test-logic" in args):
		printerr("Use --headless --audio-driver Dummy and -- --qa --test-logic")
		quit(2)
		return
	var mode:=Input.mouse_mode
	var initial:=root.size
	panel.size=Vector2i(1440,810)
	panel.handle_input_locally=true
	root.add_child(panel)
	app=load("res://deployment.tscn").instantiate()
	panel.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	ui=app.ui
	ui.debug=true
	test(app.ready_for_input and app.qa and app.cfg.in_memory and app.no_land_render and not app.stage,"full logic scene")
	test(app.audio.bank.size()==24 and app.effects.bank.size()==4 and app.chart.map!=null and app.gallery_model!=null,"supplied resources")
	await _garage()
	await _planning()
	await _cutaway()
	for car in 2:
		for mission in 4:
			suite=Ops.VEHICLES[car]+" / "+Ops.MODES[mission]
			panel.size=[Vector2i(1440,810),Vector2i(960,540),Vector2i(1280,960),Vector2i(1680,720)][mission]
			var prior:=failures
			await _launch(car,mission)
			await _focus_map()
			await _live_panels()
			await _retry(car==1)
			if mission==3:
				await _journal()
				await _sustained_fire()
			if mission==1:await _result()
			await _home()
			completed+=1
			print("CHAIN ",suite," size=",panel.size," failures=",failures-prior)
	suite="exit"
	_press(KEY_ESCAPE)
	await _page(M.YARD)
	test(app.prompt=="exit","garage exit prompt")
	click("yes")
	await _page(M.YARD)
	test(app.prompt.is_empty() and button("drive").x>0.,"QA exit acknowledgement leaves usable garage")
	test(completed==8 and records==4 and endings==2 and blurs==19 and layouts>0,"all chains complete")
	test(echoes>0 and repeated==0,"one action per held transition key")
	test(initial==root.size and mode==Input.mouse_mode and app.qa and app.cfg.in_memory,"no window or profile changes")
	print("INPUT ",checks-failures,"/",checks," chains=",completed," events=",sends," echoes=",echoes," Cyrillic=",layouts," blurs=",blurs," hits=",records," results=",endings," pages=",pages," failures=",failures)
	if failures:print("BY CASE ",errors)
	panel.queue_free()
	await process_frame
	quit(1 if failures else 0)
