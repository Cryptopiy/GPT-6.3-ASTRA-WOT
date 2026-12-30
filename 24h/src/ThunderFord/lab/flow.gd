extends SceneTree
## Test the public scene using synthetic events inside this test process only.
const Ops=preload("res://director/operation.gd")
const M=Ops.Screen
var app
var ui
var checks:=0
var failures:=0
var pages:=0
var views:=0
var issues:={}
var max_labels:=0
var margin:=1.e8
var rendered:=0

func _initialize()->void:call_deferred("run")

func test(value:bool,label:String)->void:
	checks+=1
	if value:return
	failures+=1
	if failures<=25:print("FAILED ",label)

func button(id:String)->Vector2:
	for z in ui.zones:
		if z.id==id:return z.rect.get_center()*ui.scale_px
	return Vector2(-1000,-1000)

func mouse(at:Vector2,b:int,down:bool,m:=0)->void:
	var e:=InputEventMouseButton.new()
	e.position=at
	e.button_index=b
	e.pressed=down
	e.shift_pressed=m==1
	e.ctrl_pressed=m==2
	app._input(e)
	
func tap(at:Vector2,m:=0,b:=MOUSE_BUTTON_LEFT)->void:
	mouse(at,b,true,m)
	mouse(at,b,false,m)

func move(at:Vector2,rel:Vector2)->void:
	var e:=InputEventMouseMotion.new()
	e.position=at
	e.relative=rel
	app._input(e)

func key(k:int,down:=true)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=k
	e.pressed=down
	app._input(e)

func click(id:String)->void:
	var p:=button(id)
	test(p.x>0,"missing "+str(id)+" on "+str(app.screen))
	tap(p)

func step(frames:int,cmd:Dictionary={},show_every:=0)->void:
	app.scripted=cmd
	for i in frames:
		app._physics_process(1./60.)
		if show_every>0 and i%show_every==0:
			app._process(show_every/60.)
			rendered+=1
	app.scripted={}
	app._process(1./60.)
	rendered+=1

func audit(note:String)->void:
	var page:Rect2=ui.page
	max_labels=maxi(max_labels,ui.debug_shapes.size())
	for z in ui.zones:
		test(page.grow(1.).encloses(z.rect),"cropped button "+z.id+" "+note)
		test(ui.hit(button(z.id))==z.id,"occluded "+z.id+" "+note)
	ui.hit(Vector2(-50,-50))
	var markers:bool=app.screen==M.SORTIE and not app.planning
	for i in ui.debug_shapes.size():
		views+=1
		var a:Dictionary=ui.debug_shapes[i]
		var r:Rect2=a.rect
		if not page.grow(4.).encloses(r):
			issues[note+" outside "+a.msg]=str(r)
		if a.size<12:issues[note+" tiny "+a.msg]=a.size
		if app.screen==M.BRIEF or app.planning or not app.prompt.is_empty():continue
		if markers and r.position.y<66.:continue
		for j in i:
			var b:Dictionary=ui.debug_shapes[j]
			var overlap:=r.intersection(b.rect)
			if overlap.size.y<.45*minf(r.size.y,b.rect.size.y) or overlap.size.x<6.:continue
			issues[note+" intersect "+a.msg+" / "+b.msg]=str(overlap)
		
func draw(page:int,note:="")->void:
	test(app.screen==page,"screen "+note+" expected "+str(page)+" got "+str(app.screen))
	ui.queue_redraw()
	await process_frame
	await process_frame
	test(not ui.debug_shapes.is_empty(),"nothing rendered "+note)
	audit(note)
	pages+=1

func size_at(view:Vector2)->void:
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(view)
	ui.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	ui.size=view
	await process_frame

func explore(view:Vector2,full:bool)->void:
	await size_at(view)
	await draw(M.YARD,"yard")
	test(ui.zones.size()>=12,"home buttons")
	var pos:Vector2=Vector2(.65,.48)*ui.size
	mouse(pos,MOUSE_BUTTON_LEFT,true)
	var turn:float=app.garage_yaw
	move(pos+Vector2(180,24),Vector2(180,24))
	mouse(pos+Vector2(180,24),MOUSE_BUTTON_LEFT,false)
	test(absf(turn-app.garage_yaw)>1.,"garage orbit")
	tap(pos,0,MOUSE_BUTTON_WHEEL_UP)
	test(app.garage_dist<11.5,"garage zoom")
	await draw(M.YARD,"orbit")
	click("reset_orbit")
	test(is_equal_approx(app.garage_dist,12.1),"reset orbit")
	click("task_2")
	await draw(M.YARD,"raid")
	test(app.cfg.mission==2,"choose raid")
	click("model")
	await draw(M.YARD,"heavy")
	test(app.cfg.model==1 and app.units[0].type==1,"choose boar")
	click("examine")
	await draw(M.MECHANIC,"exam")
	click("part_11")
	test(app.book.part==11,"selected fuel")
	click("side")
	test(app.book.profile,"toggle profile")
	await draw(M.MECHANIC,"side")
	if full:
		for i in 13:
			click("part_"+str(i))
			await draw(M.MECHANIC,"detail")
			test(app.book.part==i,"select part")
	click("partnext")
	test(app.book.part==(0 if full else 12),"part button")
	key(KEY_TAB)
	test(app.cfg.model==0 and app.gallery_state.type==0,"choose swift")
	key(KEY_ESCAPE)
	await draw(M.YARD,"yard")
	click("service")
	await draw(M.RECORD,"record")
	click("back")
	await draw(M.YARD,"yard")
	click("settings")
	await draw(M.OPTIONS,"options")
	if full:
		for i in 10:
			click("cfg+"+str(i))
			await draw(M.OPTIONS,"options"+str(i))
			test(app.option==i,"option "+str(i))
			click("cfg-"+str(i))
	test(not app.fullscreen and app.cfg.quality==1,"setting reversed")
	click("back")
	await draw(M.YARD,"yard")
	key(KEY_F1)
	await draw(M.KEYS,"help")
	key(KEY_F1)
	await draw(M.YARD,"yard")
	click("exit")
	await draw(M.YARD,"ask_exit")
	test(app.prompt=="exit","quit prompt")
	click("no")
	key(KEY_1)
	key(KEY_M)
	await draw(M.BRIEF,"brief")
	var area:Rect2=ui.chart_box()
	var a:Vector2=app.chart.project(area,Vector2(0,135))*ui.scale_px
	var b:Vector2=app.chart.project(area,Vector2(0,-56))*ui.scale_px
	var order:Vector2=app.chart.project(area,Vector2(-21.,122.))*ui.scale_px
	tap(a)
	tap(b,2)
	tap(order,1)
	test(app.chart.stops.size()==2 and app.chart.left>288.,"chained route")
	test(app.chart.last_order.is_finite() and app.stats.order.is_finite(),"order")
	tap(a,0,MOUSE_BUTTON_WHEEL_UP)
	test(app.chart.zoom==1,"map zoom")
	mouse(a,MOUSE_BUTTON_LEFT,true)
	move(a+Vector2(32.,.0),Vector2(32.,.0))
	mouse(a+Vector2(32.,.0),MOUSE_BUTTON_LEFT,false)
	test(app.chart.stops.size()==2 and app.chart.focus.x<0.,"drag no new stops")
	key(KEY_SPACE)
	await draw(M.BRIEF,"brief_zoom")
	click("drive")
	step(3)
	await draw(M.SORTIE,"battle")
	test(app.stats.shots==0,"no spurious fire")
	test(app.chart.stops.size()==2 and app.stats.order.is_finite(),"plans survive transition")
	var clock0:float=app.stats.clock
	key(KEY_M)
	await draw(M.SORTIE,"map")
	tap(a,0,MOUSE_BUTTON_RIGHT)
	test(app.chart.stops.is_empty() and not app.stats.order.is_finite(),"clear")
	step(6,{"trigger":true,"throttle":1.})
	test(app.stats.clock>clock0 and app.stats.shots==0 and absf(app.units[0].speed)<.1,"map blocks inputs")
	click("fold")
	key(KEY_X)
	key(KEY_Z)
	await draw(M.SORTIE,"crew")
	test(app.field_panel,"crew visible")
	key(KEY_X)
	tap(pos,0,MOUSE_BUTTON_RIGHT)
	step(1)
	await draw(M.SORTIE,"scope")
	test(app.rig.scope==1 and not app.models[0].visible,"hide player while sighting")
	tap(pos,0,MOUSE_BUTTON_WHEEL_UP)
	key(KEY_PAGEUP)
	step(2)
	await draw(M.SORTIE,"scope2")
	test(app.rig.scope==2 and app.rig.zero==250. and not app.cfg.auto_zero,"range")
	key(KEY_PAGEDOWN)
	key(KEY_V)
	key(KEY_SHIFT)
	app._process(.006)
	test(app.camera.global_position.distance_to(app.units[0].pose.origin)>6. and app.models[0].visible,"scope change before physics")
	step(2)
	test(app.models[0].visible and app.rig.scope==0,"return")

	var pan:float=app.rig.pan
	key(KEY_C)
	move(pos,Vector2(325,26))
	tap(pos)
	step(2)
	test(app.rig.free and absf(app.rig.pan-pan)>.42 and app.stats.shots==0,"free look")
	key(KEY_C,false)
	step(23)
	test(absf(app.rig.pan-pan)<.0001,"return pan")
	tap(pos)
	step(3)
	test(app.stats.shots==1,"tap trigger")
	key(KEY_Q)
	step(5)
	await draw(M.SORTIE,"smoke")
	test(not app.sim.clouds.is_empty() and app.smoke_seen,"smoke order")
	key(KEY_2)
	step(1)
	test(app.units[0].ammo==1,"shell switch")
	key(KEY_ESCAPE)
	await draw(M.BREAK,"pause")
	var t:float=app.stats.clock
	step(12,{"throttle":1.})
	test(app.stats.clock==t,"freeze")
	click("examine")
	await draw(M.MECHANIC,"paused_mechanic")
	key(KEY_ESCAPE)
	await draw(M.BREAK,"pause")
	click("settings")
	await draw(M.OPTIONS,"options")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	await draw(M.SORTIE,"resume")
	key(KEY_ESCAPE)
	await draw(M.BREAK,"pause")
	click("retry")
	await draw(M.BREAK,"retry")
	click("yes")
	step(1)
	test(app.stats.clock<.04 and app.stats.shots==0 and app.sim.clouds.is_empty(),"restart clean")
	key(KEY_ESCAPE)
	await draw(M.BREAK,"pause")
	click("home")
	await draw(M.BREAK,"ask_home")
	click("yes")
	await draw(M.YARD,"back")
	test(app.cfg.attempts==0,"no score during practice or abort")

func run()->void:
	app=load("res://deployment.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	test(app.ready_for_input and app.qa and app.cfg.in_memory,"test startup")
	ui=app.ui
	ui.debug=true
	for view in [Vector2(1440,810),Vector2(960,540),Vector2(1280,960),Vector2(1920,810)]:
		await explore(view,view.x==1440)
		print("UI ",view," pages=",pages," checks=",checks," failures=",failures)
		if failures>10:break
	print("LABEL REVIEW ",issues.size()," distinct")
	for s in issues.keys().slice(0,27):print(s," ",issues[s])
	print("FLOW ",checks-failures,"/",checks," pages=",pages," labels=",views," max=",max_labels," frames=",rendered)
	app.queue_free()
	await process_frame
	quit(1 if failures>0 else 0)
