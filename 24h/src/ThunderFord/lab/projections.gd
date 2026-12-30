extends "res://lab/flow.gd"
## Exercise the normal controller, journal, UI and two lenses without starting
## a valley or loading a sound bank. Only the supplied flat range is needed.
const Battle=preload("res://forces/battle.gd")
const Flight=preload("res://forces/trajectory.gd")
const Flat=preload("res://forces/lab/flat.gd")
const Book=preload("res://director/logbook.gd")
const Slice=preload("res://director/slice.gd")
const DT:=1./60.
const SIDES:=[Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK,Vector3.LEFT]
var view:Slice
var rounds:=0
var edge_frames:=0
var comparisons:=0
var control_runs:=0

func audit(note:String)->void:
	super.audit(note)
	if app.screen!=M.MECHANIC:return
	# Even a small overlap of two font boxes is worth checking here,
	# especially the model title, small key labels and the entry pointer.
	for i in ui.debug_shapes.size():
		var item:Dictionary=ui.debug_shapes[i]
		var rect:Rect2=item.rect
		for j in i:
			var other:Dictionary=ui.debug_shapes[j]
			if rect.intersects(other.rect):issues[note+" overlap "+item.msg+" / "+other.msg]=rect.intersection(other.rect)
		if not ui.trace_marks.is_empty() and item.msg!="ВХОД" and rect.intersects(ui.trace_marks.marker):
			issues[note+" obscured entry "+item.msg]=rect

func _setup()->void:
	# Leave the controller off-tree to avoid its unrelated world bootstrap.
	app=load("res://deployment.tscn").instantiate()
	app.qa=true
	app.cfg.initialize(true)
	app.audio=app.Sound.new()
	app.add_child(app.audio)
	app.camera=Camera3D.new()
	root.add_child(app.camera)
	app.rig=app.Sight.new(app.camera)
	view=Slice.new()
	app.section=view
	root.add_child(view)
	ui=app.UI.new()
	app.ui=ui
	ui.game=app
	ui.debug=true
	root.add_child(ui)
	app.screen=M.BREAK

func _shot(model:int,own:bool,side:int,ammo:=0)->Dictionary:
	var ground:=Flat.new()
	ground.rise=Vector2(.023,-.017)
	var sim:=Battle.new(ground,3,model,1,172+side)
	sim.vehicles.resize(2)
	sim.vehicles[1]=Battle.Vehicle.new(1,model,1,Vector2.ZERO,0.,"guard",1)
	var victim:=0 if own else 1
	var target:=sim.vehicles[victim]
	var shooter:=sim.vehicles[1-victim]
	target.p=Vector2(17.,-31.)
	target.yaw=.57
	target.turn=[.71,PI*.5,-1.85,-.39][side]
	target.lift=.13
	target.kick=.45
	target.ground(ground,true)
	target.articulate()
	var axis:Vector3=target.pose.basis*SIDES[side]
	shooter.p=target.p+Ops.xz(axis)*(119.+side*23.)
	shooter.yaw=atan2(axis.x,axis.z)
	shooter.ground(ground,true)
	shooter.articulate()
	shooter.ammo=ammo
	var aim:=sim.solution(target.pose*Vector3(.43,1.07,.16),Vector3.ZERO,shooter.id)
	test(aim.in_range,"range solution")
	for i in 180+side*60:
		sim.clock+=DT
		shooter.aim(DT,aim)
	var before:=target.snapshot().duplicate(true)
	Flight.launch(sim,shooter)
	for i in 160:
		sim.clock+=DT
		Flight.advance(sim,DT)
		if sim.events.size()>1 or sim.shells.is_empty():break
	app.sim=sim
	app.units=sim.sample()
	app.stats=sim.status()
	for e in sim.events:
		if e.kind!="hit" or e.victim!=victim:continue
		rounds+=1
		app.book.remember(e,app.units,sim.clock)
		var rec:Dictionary=app.book.incoming[0] if own else app.book.outgoing[0]
		test(rec.own==own and rec.time==sim.clock and rec.id==victim,"event identity")
		test(rec.hit.frame==before and rec.unit==app.units[victim],"before / after")
		test(rec.hit.entry.distance_to(before.pose.affine_inverse()*e.p)<.001,"entry space")
		test(rec.ray.dot(SIDES[side])<-.95 and (before.pose.basis*rec.ray).distance_to(e.dir)<.001,"direction")
		test((before.pose.basis*rec.normal).distance_to(e.n)<.001,"normal")
		test(rec.hit.parts==e.damage.parts and rec.hit.spots==e.damage.spots,"damage")
		test(ui._approach(rec.ray)==["спереди","справа","сзади","слева"][side],"hull bearing")
		print("HIT ",Ops.VEHICLES[model]," ",["out","in"][int(own)]," ",side," ",rec.time," ",rec.hit.result," ",rec.hit.parts)
		var saved:=rec.duplicate(true)
		target.turn+=.9
		target.lift=-.1
		target.articulate()
		target.faults.clear()
		target.crew[0]=-1
		e.damage.parts.clear()
		e.damage.frame.crew[3]=-1
		test(rec==saved,"journal independent of live vehicle and event")
		return rec
	test(false,"missing vehicle hit")
	return {}

func _state()->Array:
	var sim:Battle=app.sim
	var state:=[sim.status(),sim.rng.state,sim.shells,sim.events,app.units,app.book.incoming,app.book.outgoing]
	for v in sim.vehicles:state.append(v.snapshot())
	return state.duplicate(true)

func _project(p:Vector3)->Vector2:
	# Compute the projection independently from the public camera transform.
	if not app.book.spatial:
		var q:=Vector2(p.z,-p.y) if app.book.profile else Vector2(p.x,p.z)
		return ui.datum+q*ui.ruler
	var pane:Rect2=ui.xray_box()
	var local:=view.camera.transform.affine_inverse()*p
	var scale:=Vector2(pane.size.x/Vector2(Slice.LENGTH).aspect(),pane.size.y)/view.camera.size
	return pane.get_center()+Vector2(local.x,-local.y)*scale

func _lenses(on:bool)->void:
	test(root.get_camera_3d()==app.camera,"main camera retained")
	test(view.enabled==on and view.acquired==on,"review active")
	test(view.shell.get_camera_3d()==(view.camera if on else null),"armour camera")
	test(view.organs.get_camera_3d()==(view.inside if on else null),"interior camera")
	if on:
		test(view.camera.transform==view.inside.transform and view.camera.size==view.inside.size,"matched lenses")
	else:
		test(not view.drag_now and not view.camera.current and not view.inside.current,"release drag and cameras")
		for v in [view.shell,view.organs]:test(v.render_target_update_mode==SubViewport.UPDATE_DISABLED,"viewport stopped")

func _marker(t:Dictionary,clip:Rect2)->void:
	test(clip.grow(.01).encloses(t.marker),"entry stays inside plot")
	test(ui.nameplate.has_area() and clip.encloses(ui.nameplate),"visible selection caption")
	test(not ui.nameplate.intersects(t.marker),"entry clear of selection")
	test(not ui._crosses_path(ui.nameplate,t),"caption clear of path")
	if t.edge:
		edge_frames+=1
		test(not clip.grow(-12.).has_point(t.entry),"edge pointer only when needed")
		test(t.direction.dot(clip.get_center().direction_to(t.entry))>.9999,"outward bearing")
	else:
		test(t.marker.get_center().distance_to(t.entry)<.01,"bullseye at exact entry")

func _compare(rec:Dictionary,age:float)->void:
	var book:Book=app.book
	var d:Dictionary=rec.hit
	var t:Dictionary=ui.trace_marks
	var clip:Rect2=ui._plot(ui.xray_box()) if book.spatial else ui.board.grow(-3.)
	var fraction:=clampf((age-.38)/.84,0.,1.)
	var start:Vector3=d.entry-rec.ray*2.
	var finish:Vector3=d.end
	if d.ricochet:finish=d.entry+rec.ray.bounce(rec.normal)*1.92
	test(book.current()==rec and book.replay_time==age,"record / time preserved")
	test(t.entry.distance_to(_project(d.entry))<.01 and t.start.distance_to(_project(start))<.01,"incident line")
	test(t.incoming.distance_to(_project(start.lerp(d.entry,clampf(age/.38,0.,1.))))<.01,"approach time")
	test(t.tip.distance_to(_project(d.entry.lerp(finish,fraction)))<.01,"internal / bounce time")
	test(t.spots.size()==d.parts.size() and t.arrived==(age>=.38),"contact count and instant")
	for i in d.parts.size():
		var expected:Vector3=d.spots[i]
		test(t.spots[i].distance_to(_project(expected))<.01,"contact "+d.parts[i])
		if age<.38 or age>=1.22:test(t.contacts.has(i)==(age>=1.22),"contact visibility")
	_marker(t,clip)
	var messages:=PackedStringArray()
	for shape in ui.debug_shapes:messages.append(shape.msg)
	test(messages.has(Ops.clock_text(rec.time)) and messages.has(d.result),"timestamp / result")
	test(messages.has("До удара") and messages.has("После удара"),"both status rows")
	test(messages.has(ui._part_state(d.frame,book.part)) and messages.has(ui._part_state(rec.unit,book.part)),"status from record")
	test(messages.has("ВХОД")==t.edge,"edge label")
	_lenses(book.spatial)
	if book.spatial:
		test(view.selected==book.part and view.surface==d.frame,"fitted pre-impact specimen")
		var local:Transform3D=d.frame.pose.affine_inverse()
		test(view.bits[1].basis.is_equal_approx(local.basis*d.frame.turret.basis),"turret basis")
		test(view.bits[10].basis.is_equal_approx(local.basis*d.frame.gun.basis),"trunnion")
		test(view.anchors[10].distance_to(local*(d.frame.gun.origin.lerp(d.frame.muzzle,.62)))<.001,"recoiling muzzle")
		if view.rig:
			test(view.rig.muzzle().distance_to(local*d.frame.muzzle)<.001,"armour muzzle")
			test(view.rig._dead==(not rec.unit.live) and (view.rig._fire>0.)==(rec.unit.blaze>0.),"recorded hull loss and fire")
			for side in 2:
				var key:String=["left","right"][side]
				test(view.rig._gear._failure[side]==rec.unit.faults.has(key),"recorded track "+key)
				if rec.unit.faults.has(key):
					test(is_equal_approx(view.rig._gear._lock[side],d.frame.belts[side]),"belt locked at impact")
		for i in 13:
			test((view.coatings[i].next_pass!=null)==(i==book.part),"unique foreground")
			if d.parts.has(Ops.CELL_NAMES[i]):
				test(view.bits[i].visible and view.coatings[i].albedo_color.r>view.coatings[i].albedo_color.g,"damage tint")
	else:
		test(messages.has("БАШНЯ %03d°"%posmod(roundi(-rad_to_deg(d.frame.turn)),360)),"turret angle label")
		test(ui.station.turret==d.frame.turret and ui.station.gun==d.frame.gun and ui.station.muzzle==d.frame.muzzle,"diagram pose")
		test(ui.station.crew==rec.unit.crew and ui.station.faults==rec.unit.faults and ui.station.blaze==rec.unit.blaze,"diagram damage")
		test(ui.station.stock==rec.unit.stock and ui.station.seats_wait==rec.unit.seats_wait,"diagram stores and crew timer")
		for key_name in d.parts:test(ui._gear_color(ui.station,key_name)==ui.FAULT,"damaged "+key_name)
		for i in 13:
			var p:Vector2=ui.tank_part_points[i]
			test(ui.hit(p*ui.scale_px)=="part_"+str(i),"pick diagram "+str(i))
			for j in i:test(p.distance_to(ui.tank_part_points[j])>30.,"separate station targets")
			if i<4:
				var badge:=Rect2(p-Vector2.ONE*17.,Vector2.ONE*34.)
				test(not ui._crosses_path(badge,t) and not badge.intersects(ui.nameplate),"clear crew badge")
		ui.hit(Vector2(-50,-50))
	comparisons+=1

func _projections(rec:Dictionary)->void:
	var book:Book=app.book
	var seen:={}
	for mode in 3:
		if mode>0:key(KEY_Z)
		test(book.spatial==(mode==0) and book.profile==(mode==1),"projection switch")
		key(KEY_SPACE)
		test(book.replay_time==0.,"replay starts immediately")
		var label:=Rect2()
		for age in [0.,.38,.74,1.35]:
			book.replay_time=age
			await draw(M.MECHANIC,"projection "+str(mode))
			_compare(rec,age)
			if mode==0:seen[age]=ui.trace_marks.contacts
			else:test(seen[age]==ui.trace_marks.contacts,"same contacts at same time")
			if age==0.:label=ui.nameplate
			else:test(ui.nameplate==label,"caption stable through replay")
	key(KEY_G)
	_lenses(true)

func _key_position(label:String)->Vector2:
	# Aim at the visible key, not just the centre of an action rectangle.
	for item in ui.debug_shapes:
		if item.msg==label:return item.rect.get_center()*ui.scale_px
	test(false,"missing key "+label)
	return Vector2(-1,-1)

func _shortcuts(rec:Dictionary)->void:
	var book:Book=app.book
	var initial:=_state()
	var kind:=book.type
	var index:=book.pointer
	var part:=book.part
	var panel:Rect2=ui.xray_box()
	await draw(M.MECHANIC,"shortcuts")
	var prev:=_key_position("W ↑")
	var next:=_key_position("S ↓")
	# Two input events can precede a redraw. Both must operate on the
	# current part, without turning a hover into a committed selection.
	move(prev,Vector2.ZERO)
	test(ui.focus_part()==part,"hovering a key is not a part preview")
	tap(prev)
	tap(prev)
	test(book.part==posmod(part-2,Ops.CELL_NAMES.size()),"two previous clicks")
	tap(next)
	tap(next)
	test(book.part==part,"two next clicks")
	for code in [KEY_UP,KEY_W,KEY_DOWN,KEY_S]:
		var prior:=book.part
		key(code)
		step(1)
		var dir:=-1 if code in [KEY_UP,KEY_W] else 1
		test(book.part==posmod(prior+dir,Ops.CELL_NAMES.size()) and view.selected==book.part,"part keys")
	book.replay_time=Book.APPROACH+Book.PASSAGE
	tap(_key_position("ПРОБЕЛ"))
	test(book.replay_time==0. and is_same(book.current(),rec),"replay keycap")
	var newer:=_key_position("A ←")
	var older:=_key_position("D →")
	tap(newer)
	test(book.pointer==index-1 and is_same(view.surface,book.current().hit.frame),"newer keycap")
	tap(older)
	test(book.pointer==index and is_same(book.current(),rec),"older keycap")
	var center:Vector2=panel.get_center()*ui.scale_px
	tap(center,0,MOUSE_BUTTON_WHEEL_UP)
	mouse(center,MOUSE_BUTTON_LEFT,true)
	key(KEY_LEFT)
	test(book.pointer==index-1 and not view.drag_now and view.zoom==1.,"switch during orbit")
	mouse(center,MOUSE_BUTTON_LEFT,false)
	key(KEY_RIGHT)
	test(is_same(book.current(),rec) and book.part==part,"arrow navigation")
	tap(newer,0,MOUSE_BUTTON_WHEEL_UP)
	test(book.pointer==index-1 and view.zoom==1.,"wheel outside lens")
	tap(newer,0,MOUSE_BUTTON_WHEEL_DOWN)
	test(is_same(book.current(),rec),"wheel return")
	tap(_key_position("G"))
	_lenses(false)
	for side in [false,true]:
		await draw(M.MECHANIC,"diagram controls")
		test(not book.spatial and book.profile==side,"diagram keycaps")
		for i in Ops.CELL_NAMES.size():
			tap(ui.tank_part_points[i]*ui.scale_px)
			test(book.part==i and ui.focus_part()==i,"click station "+str(i))
		tap(_key_position("Z"))
	await draw(M.MECHANIC,"back to plan")
	tap(_key_position("G"))
	_lenses(true)
	await draw(M.MECHANIC,"tab click")
	tap(_key_position("TAB"))
	test(book.type==posmod(kind+1,3),"click next tab")
	await draw(M.MECHANIC,"tab return")
	click("book_"+str(kind))
	key(KEY_A)
	test(is_same(book.current(),rec) and book.part==part,"direct tab and wrap")
	step(1)
	await draw(M.MECHANIC,"controls restored")
	test(_state()==initial,"input left simulation and records intact")
	control_runs+=1

func _controls(rec:Dictionary)->void:
	var book:Book=app.book
	var pane:Rect2=ui.xray_box()
	var center:Vector2=pane.get_center()*ui.scale_px
	var basis:=view.camera.transform
	var start_size:=view.camera.size
	var focus:=book.part
	for n in 9:tap(center,0,MOUSE_BUTTON_WHEEL_UP)
	mouse(center,MOUSE_BUTTON_LEFT,true)
	var shift:Vector2=Vector2(83.,47.)*ui.scale_px
	move(center+shift,shift)
	mouse(center+shift,MOUSE_BUTTON_LEFT,false)
	step(6)
	test(view.moved and view.zoom==2.6 and view.camera.transform!=basis and book.part==focus,"orbit and zoom without picking")
	key(KEY_SPACE)
	await draw(M.MECHANIC,"close up")
	_compare(rec,0.)
	click("overview")
	step(2)
	test(view.zoom==1. and view.camera.transform.is_equal_approx(basis) and is_equal_approx(start_size,view.camera.size),"left click overview")
	test(book.current()==rec and book.part==focus,"overview preserves focus")
	for p in view.extent:test(ui._plot(pane).has_point(_project(p)),"whole hull and muzzle fit")
	for n in 4:tap(center,0,MOUSE_BUTTON_WHEEL_DOWN)
	step(2)
	test(view.zoom==.71,"lower zoom limit")
	tap(center,0,MOUSE_BUTTON_RIGHT)
	step(2)
	test(view.camera.transform.is_equal_approx(basis) and view.zoom==1.,"right click overview")
	move(button("part_11"),Vector2.ZERO)
	step(1)
	test(view.selected==11 and book.part==focus,"preview without commit")
	click("part_11")
	key(KEY_S)
	step(1)
	test(view.selected==12 and book.part==12,"keyboard supersedes hover")
	var s:Dictionary=rec.hit.frame
	var muzzle:Vector3=s.pose.affine_inverse()*s.muzzle
	var barrel:=_project(muzzle.lerp(view.anchors[10],.1))
	test(barrel.distance_to(_project(view.anchors[10]))>28.,"barrel beyond centre pick radius")
	tap(barrel*ui.scale_px)
	step(1)
	test(book.part==10 and view.selected==10,"pick actual barrel mesh")
	for i in 13:test(view.pick(_project(view.anchors[i]),pane)==i,"3D centre "+str(i))

func _edges(rec:Dictionary)->void:
	var seen:={}
	var pane:Rect2=ui.xray_box()
	var clip:=view.plot_box(pane)
	app.book.part=7
	view.zoom_by(8)
	for tilt in [-.135,.46,1.519]:
		for j in 16:
			view.heading=TAU*j/16.
			view.elevation=tilt
			view.dirty=true
			step(2)
			key(KEY_SPACE)
			var age:float=[0.,.18,.38,.71,1.3][j%5]
			app.book.replay_time=age
			await draw(M.MECHANIC,"edge")
			_compare(rec,age)
			var t:Dictionary=ui.trace_marks
			if t.edge:
				var delta:Vector2=t.marker.get_center()-clip.get_center()
				seen[posmod(roundi(delta.angle()*4./PI),8)]=true
	test(seen.size()==8,"edge pointers in all eight directions")
	click("overview")
	step(1)
	await draw(M.MECHANIC,"overview")
	test(not ui.trace_marks.edge,"overview recovers the entry ring")

func _paired(own:bool)->void:
	# Two HE rounds cross opposite tracks within the same tick. When the
	# victim is an enemy only the player's (first) hit goes in the book.
	var sim:=Battle.new(Flat.new(),1,0)
	sim.vehicles.resize(3)
	var victim:=0 if own else 1
	sim.vehicles[victim]=Battle.Vehicle.new(victim,0,victim,Vector2.ZERO,0.,"guard",1)
	var target:=sim.vehicles[victim]
	target.ground(sim.land,true)
	target.articulate()
	for i in [2,1-victim]:
		var k:=1. if i==2 else -1.
		var gunner:=Battle.Vehicle.new(i,0,1-victim,Vector2(k*85.,k*1.7),k*PI*.5,"guard",1)
		sim.vehicles[i]=gunner
		gunner.ammo=1
		gunner.ground(sim.land,true)
		gunner.articulate()
		var aim:=sim.solution(Vector3(k*1.26,.56,k*1.7),Vector3.ZERO,i)
		for n in 120:gunner.aim(DT,aim)
		Flight.launch(sim,gunner)
	for i in 75:
		sim.clock+=DT
		Flight.advance(sim,DT)
		if sim.events.size()>2:break
	app.sim=sim
	app.units=sim.sample()
	app.stats=sim.status()
	app.book.reset(Vector3.ZERO)
	var hits:Array[Dictionary]=[]
	for e in sim.events:
		if e.kind=="hit" and e.victim==victim:hits.append(e)
		app.book.remember(e,app.units,sim.clock)
	var records:Array[Dictionary]=app.book.incoming if own else app.book.outgoing
	test(hits.size()==2 and records.size()==(2 if own else 1),"simultaneous impacts")
	if hits.size()!=2 or records.is_empty():return
	rounds+=2
	var first:=records[-1]
	test(first.hit.parts==hits[0].damage.parts and hits[1].id==2,"order of impacts")
	test(first.unit==hits[1].damage.frame and first.unit.faults.size()==1 and target.faults.size()==2,"separate damage states")
	var initial:=_state()
	key(KEY_X)
	key(KEY_TAB)
	if own:
		var latest:=records[0]
		test(latest.time==first.time and latest.id==first.id and latest.unit.faults.size()==2,"same stamp")
		await _projections(latest)
		key(KEY_D)
		test(is_same(view.surface,first.hit.frame),"fresh view at equal timestamp")
	await _projections(first)
	key(KEY_ESCAPE)
	_lenses(false)
	test(_state()==initial,"same-tick navigation frozen")

func run()->void:
	_setup()
	await size_at(Vector2(1440,810))
	app.ready_for_input=true
	for model in 2:
		app.book.reset(Vector3.ZERO)
		for own in [false,true]:
			for side in 4:_shot(model,own,side)
		test(app.book.outgoing.size()==4 and app.book.incoming.size()==4,"both hit lists")
		var initial:=_state()
		key(KEY_X)
		step(1)
		await draw(M.MECHANIC,"own vehicle")
		test(app.book.type==0 and ui.trace_marks.is_empty(),"no phantom shot")
		test((view.rig!=null)==FileAccess.file_exists(Slice.Tank.FILES[model]),"use the available armour payload")
		for kind in [1,2]:
			var sizes:=[Vector2(1440,810),Vector2(1280,960),Vector2(960,540),Vector2(1920,810)]
			await size_at(sizes[model*2+kind-1])
			key(KEY_TAB)
			test(app.book.type==kind,"tab")
			for n in 4:
				if n>0:key(KEY_D)
				test(app.book.pointer==n,"older record")
				var rec:Dictionary=app.book.current()
				await _projections(rec)
				if n==3:
					await _shortcuts(rec)
					await _controls(rec)
					if kind==1:await _edges(rec)
			key(KEY_A)
			test(app.book.pointer==2,"newer record")
		if model==0:
			mouse(ui.xray_box().get_center()*ui.scale_px,MOUSE_BUTTON_LEFT,true)
			test(view.drag_now,"closing during drag")
			key(KEY_ESCAPE)
		else:
			key(KEY_Z)
			_lenses(false)
			key(KEY_X)
		_lenses(false)
		test(app.screen==M.BREAK and _state()==initial,"simulation and all recordings frozen")
	await _paired(true)
	await _paired(false)
	test(rounds==20 and comparisons==328 and edge_frames>0 and control_runs==4,"all projection cases completed")
	print("PROJECTIONS ",checks-failures,"/",checks," hits=",rounds," samples=",comparisons," edge=",edge_frames," controls=",control_runs," issues=",issues)
	ui.free()
	view.free()
	app.camera.free()
	app.free()
	quit(1 if failures or not issues.is_empty() else 0)
