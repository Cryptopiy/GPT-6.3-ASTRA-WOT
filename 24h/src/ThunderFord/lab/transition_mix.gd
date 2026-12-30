extends SceneTree
## Local viewport only. Exit 0 on success, 1 on regression, 2 on unsafe setup.
## godot --headless --audio-driver Dummy --fixed-fps 60 --path . --script res://lab/transition_mix.gd -- --qa --test-logic
const Command=preload("res://command.gd")
const M=Command.Mode
const DT:=1./60.
const MID:=Vector2(720,405)
const CUTS:=["free","return","home","queued","order","append","fold","review","resume","retry","yes","yard"]
const WM:=[Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT,Node.NOTIFICATION_WM_WINDOW_FOCUS_IN]
const APP:=[Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_FOCUS_IN]

# Omit the unavailable display models and banks. The input, page transitions,
# journal, camera and entire fixed step (including gun and ammo) are inherited.
class Session extends Command:
	var triggers:=0
	func _ready()->void:
		set_process(false)
		set_physics_process(false)
		qa=true
		cfg.initialize(true)
		land=Land.new()
		chart.setup(land)
		camera=Camera3D.new()
		section=XRay.new()
		audio=Sound.new()
		effects=Plumes.new()
		effects.quality=0
		ui=UI.new()
		ui.game=self
		for node in [camera,section,audio,effects,ui]:add_child(node)
		ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		rig=Sight.new(camera)
		reset_orbit()
		ready_for_input=true
	func _mount_showcase()->void:
		gallery_state=sim.pose_for_display(START,PI-.085,.295,.06)
	func _new_squad()->void:pass
	func _sync_models(_dt:float,_conceal:=false)->void:pass
	func _controls()->Dictionary:
		var cmd:=super._controls()
		if cmd.trigger:triggers+=1
		return cmd

var view:=SubViewport.new()
var g:=Session.new()
var label:="setup"
var held:=false
var checks:=0
var failures:=0
var cases:=0
var restarts:=0
var shots:=0

func check(ok:bool,what:String)->void:
	checks+=1
	if ok:return
	failures+=1
	if failures<=15:printerr("FAIL ",label," / ",what," screen=",g.screen," shots=",g.stats.get("shots",-1))

func ticks(n:int)->void:
	for i in n:g._physics_process(DT)

func key(k:int,down:=true,echo:=false)->void:
	var e:=InputEventKey.new()
	e.keycode=k
	e.physical_keycode=k
	e.pressed=down
	e.echo=echo
	view.push_input(e,true)

func tap(k:int)->void:
	key(k)
	key(k,false)

func left(p:Vector2,down:bool,mod:=0)->void:
	var e:=InputEventMouseButton.new()
	e.position=p
	e.global_position=p
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed=down
	e.shift_pressed=mod==KEY_SHIFT
	e.ctrl_pressed=mod==KEY_CTRL
	held=down
	view.push_input(e,true)

func motion(p:Vector2)->void:
	var e:=InputEventMouseMotion.new()
	e.position=p+Vector2(37,8)
	e.global_position=e.position
	e.relative=Vector2(37,8)
	e.screen_relative=e.relative
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	view.push_input(e,true)

func press(id:String)->Vector2:
	g.ui.queue_redraw()
	await process_frame
	await process_frame
	for z in g.ui.zones:
		if z.id!=id:continue
		var p:Vector2=z.rect.get_center()*g.ui.scale_px
		check(g.ui.hit(p)==id,"button "+id)
		left(p,true)
		return p
	check(false,"missing button "+id)
	return Vector2.ZERO

func map_point(q:Vector2)->Vector2:
	return g.chart.project(g.ui.chart_box(),q)*g.ui.scale_px

func prepare(cut:String)->Vector2:
	if cut=="yard":
		g.yard()
		left(MID,true)
		motion(MID)
		check(g.orbit and g.garage_moved>0.,"yard rotation began")
		return MID
	g.start(false)
	tap(KEY_SHIFT)
	key(KEY_C)
	motion(MID)
	ticks(1)
	tap(KEY_SHIFT)
	check(g.rig.free and g.rig.scope==1 and g.units[0].ready,"loaded, C blocks Shift")
	match cut:
		"free","return","home":
			left(MID,true)
			if cut=="return":
				key(KEY_C,false)
				ticks(1)
				check(g.rig.easing>.08,"return in progress")
			if cut=="home":
				tap(KEY_HOME)
				check(not g.rig.free and g.rig.easing==0.,"Home canceled C")
		"queued":
			tap(KEY_HOME)
			tap(KEY_SHIFT)
			tap(KEY_2)
			tap(KEY_Q)
			left(MID,true)
			check(g.fire_once and g.edge.has("smoke") and g.edge.has("ammo"),"pending fire, smoke and ammo")
		"order","append","fold":
			tap(KEY_M)
			var p:=map_point(Vector2(0,200))
			left(p,true)
			left(p,false)
			p=map_point(Vector2(15,185))
			left(p,true,KEY_SHIFT)
			left(p,false,KEY_SHIFT)
			check(g.planning and g.chart.stops.size()==1 and g.sim.order_at.is_finite(),"real route and wing order")
			if cut=="fold":return await press("fold")
			var mod:=KEY_SHIFT if cut=="order" else KEY_CTRL
			key(mod)
			p=map_point(Vector2(40,145))
			left(p,true,mod)
			check(g.chart.drag_at.is_finite() and g.chart.intention==(1 if cut=="order" else 2),"pending map edit")
			return p
		"review","resume","retry","yes":
			tap(KEY_ESCAPE)
			if cut=="review":
				tap(KEY_X)
				var p:=g.ui.xray_box().get_center()*g.ui.scale_px
				left(p,true)
				motion(p)
				check(g.section.acquired and g.section.drag_now and g.section.moved,"cutaway rotation began")
				return p
			if cut=="resume":return await press("back")
			var retry:=await press("retry")
			check(g.prompt=="retry","retry confirmation active")
			if cut=="retry":return retry
			left(retry,false)
			return await press("yes")
	return MID

func clean()->bool:
	return not (g._left_down or g.prevent_fire or g.fire_once or g.rig.free or g.rig.easing>0. or
		g.orbit or g.section.drag_now or g.section.moved or g.chart.dragging or
		g.chart.drag_at.is_finite() or g.chart.intention!=0 or not g.edge.is_empty())

func fresh_shot()->void:
	var prior:=g.triggers
	left(MID,true)
	left(MID,false)
	ticks(1)
	var fired:=0
	for e in g.sim.events:
		if e.kind=="fire" and e.id==0:fired+=1
	ticks(2)
	check(fired==1 and g.triggers==prior+1 and g.stats.shots==1 and clean(),"one fresh shot")
	shots+=fired

func trial(cut:String,signals:Array,timing:int)->void:
	var prior:=g.triggers
	var serial:=g.sequence
	var p:=await prepare(cut)
	var want:=M.MECHANIC if cut=="review" else (M.YARD if cut=="yard" else M.BREAK)
	var pending:="retry" if cut=="retry" else ""
	var scope:=g.rig.scope
	var order:=g.sim.order_at
	var route:=g.chart.stops.duplicate()
	var angles:=Vector2(g.garage_yaw,g.section.heading)
	var time:=g.sim.clock
	var seq:=g.sequence
	check(seq==serial+(2 if cut=="yes" else 1) and g._left_down and g.triggers==prior,"armed boundary")
	if cut in ["fold","resume","yes"]:
		check(g.screen==M.SORTIE and not g.planning and g.prevent_fire,"button actually switched to live view")
	var bearing:=g.rig.held_view if g.rig.free or g.rig.easing>0. else Vector2(g.rig.pan,g.rig.tilt)
	for pair in signals:g.notification(pair[0])
	check(not g.focused and clean(),"focus loss clears gestures")
	# The release arrives while away (0), is delivered to another window
	# entirely (1), or reaches a new screen after the return (2).
	if timing==0:
		left(p,false)
		for k in [KEY_C,KEY_SHIFT,KEY_CTRL]:key(k,false)
	if timing==1:held=false
	motion(p)
	for k in [KEY_ESCAPE,KEY_ENTER,KEY_M,KEY_SHIFT,KEY_HOME]:tap(k)
	ticks(3)
	for i in range(signals.size()-1,-1,-1):g.notification(signals[i][1])
	motion(p)
	ticks(2)
	check(g.focused and g.screen==want and g.prompt==pending and not g.planning,"return to expected page")
	check(g.sim.clock==time and g.sequence==seq and g.rig.scope==scope and clean(),"frozen, no command leakage")
	check(angles==Vector2(g.garage_yaw,g.section.heading),"no residual turn")
	check(Vector2(g.rig.pan,g.rig.tilt).distance_to(bearing)<.00001,"free look restored")
	if cut=="review" or cut=="retry":tap(KEY_ESCAPE)
	if cut=="yard":tap(KEY_ENTER)
	else:tap(KEY_ESCAPE)
	key(KEY_C,true,true)
	key(KEY_SHIFT,true,true)
	if timing==2:
		for k in [KEY_C,KEY_SHIFT,KEY_CTRL]:key(k,false)
	check(g.screen==M.SORTIE and not g.rig.free and g.rig.scope==scope,"resume, no retrigger by echoes")
	tap(KEY_HOME)
	var s:Dictionary=g.units[0]
	var pitch:float=s.lift-(.086 if scope==0 else 0.)
	check(absf(angle_difference(g.rig.pan,s.yaw+s.turn))<.00001 and absf(g.rig.tilt-pitch)<.00001,"Home after refocus")
	tap(KEY_SHIFT)
	ticks(22)
	check(g.rig.scope==1-scope and absf(g.sim.clock-time-22.*DT)<.00001,"fresh Shift and live clock")
	if cut in ["order","append"]:tap(KEY_M)
	if timing==2:left(p,false)
	if cut in ["order","append"]:tap(KEY_ESCAPE)
	ticks(1)
	check(g.chart.stops==route and g.sim.order_at==order and g.chart.last_order==order,"no late map commit")
	check(clean() and g.units[0].ready and g.stats.shots==0 and g.triggers==prior and
		g.units[0].smoke==3 and g.units[0].ammo==0,"no stale trigger or edge")
	fresh_shot()
	# Accept a restart by keyboard while the retry button is still held.
	prior=g.triggers
	tap(KEY_ESCAPE)
	var old:=g.sim
	serial=g.sequence
	p=await press("retry")
	tap(KEY_ENTER)
	check(g.sim!=old and g.sequence==serial+1 and g.screen==M.SORTIE and g.sim.clock==0.,"real restart")
	check(g.chart.stops.is_empty() and not g.sim.order_at.is_finite() and g.rig.scope==0,"fresh route and sight")
	key(KEY_C)
	check(g.rig.free,"new C after restart")
	tap(KEY_HOME)
	key(KEY_C,false)
	tap(KEY_SHIFT)
	ticks(22)
	check(g.prevent_fire and g.triggers==prior and g.stats.shots==0 and g.units[0].ready,"held dialog after restart")
	left(p,false)
	check(clean(),"dialog released")
	fresh_shot()
	if old!=g.sim:restarts+=1
	cases+=1

func holds()->void:
	# Control pair. Only the timing of LMB-up differs at Home. Also cross
	# release of C without Home, then interrupt a real reload by focus loss.
	g.cfg.mission=3
	for mode in ["released","held","ease"]:
		label="tank=%d control=%s"%[g.cfg.model,mode]
		g.start(false)
		var prior:=g.triggers
		key(KEY_C)
		left(MID,true)
		ticks(4)
		check(g.triggers==prior and g.stats.shots==0 and g.rig.free,"no fire in C")
		if mode=="released":left(MID,false)
		if mode!="ease":tap(KEY_HOME)
		key(KEY_C,false)
		var first:=0
		for i in 22:
			ticks(1)
			if first==0 and g.stats.shots>0:first=i+1
			if g.rig.easing>.08:check(g.triggers==prior,"return blocks trigger")
		print("CONTROL ",label," first_tick=",first," shots=",g.stats.shots)
		if mode=="released":
			check(first==0 and g.triggers==prior,"released in C stays silent")
			continue
		check(first>0 and g.stats.shots==1 and held,"unbroken same-view hold")
		tap(KEY_SHIFT)
		var cycle:=ceili(g.units[0].cycle/DT)+3
		ticks(cycle)
		check(g.stats.shots==2,"one repeat while still held")
		prior=g.triggers
		g.notification(APP[0])
		g.notification(APP[1])
		tap(KEY_ESCAPE)
		ticks(cycle)
		check(g.units[0].ready and g.stats.shots==2 and g.triggers==prior,"no repeat after focus break")
		left(MID,false)
		print("RELOAD ",label," ticks=",cycle," after_focus=",g.stats.shots)

func _initialize()->void:call_deferred("run")

func run()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("Use --headless --audio-driver Dummy")
		g.free()
		view.free()
		quit(2)
		return
	view.size=Vector2i(1440,810)
	view.handle_input_locally=true
	root.add_child(view)
	view.add_child(g)
	check(g.cfg.in_memory and g.scripted.is_empty() and g.chart.map!=null,"private QA scene")
	for tank in 2:
		g.cfg.model=tank
		g.cfg.mission=0
		for cut in CUTS:
			for focus in ["window","app","both"]:
				var signals:Array={"window":[WM],"app":[APP],"both":[WM,APP]}[focus]
				for timing in 3:
					label="tank=%d cut=%s focus=%s release=%s"%[tank,cut,focus,["away","lost","late"][timing]]
					await trial(cut,signals,timing)
		holds()
		print("TANK ",tank," cumulative cases=",cases," failures=",failures)
	label="summary"
	check(cases==2*CUTS.size()*3*3 and restarts==cases and shots==2*cases,"complete matrix")
	print("MIX ",checks-failures,"/",checks," cases=",cases," restarts=",restarts," new_shots=",shots," failures=",failures)
	view.queue_free()
	await process_frame
	quit(1 if failures else 0)
