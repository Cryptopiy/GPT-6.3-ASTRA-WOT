extends "res://lab/flow.gd"
## Full and miniature maps. Run with:
## godot --headless --fixed-fps 60 --path . --script res://lab/markers.gd
const Command=preload("res://command.gd")
const Atlas=preload("res://director/atlas.gd")
const K=Atlas.Mark
const VIEWS:=[Vector2(1280,960),Vector2(1440,810),Vector2(1680,720),Vector2(1440,900),Vector2(960,540)]
const EDGES:=[Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]
var arrows:=0
var clusters:=0
var invariants:=0
var symbols:=0
var small:=0

class TimedView extends Command.UI:
	var timing:=false
	var draws:=0
	var samples:Array[int]=[]
	func _table(box:Rect2,focus:Vector2,span:float,large:bool)->void:
		draws+=1
		var start:=Time.get_ticks_usec() if timing else 0
		super._table(box,focus,span,large)
		if timing:samples.append(Time.get_ticks_usec()-start)

func _setup()->void:
	# Use Command and the shipped land, atlas, models and input dispatch,
	# leaving only the unrelated scenery and audio bank uninitialised.
	app=Command.new()
	app.qa=true
	app.cfg.initialize(true)
	app.land=Command.Land.new()
	app.chart.setup(app.land)
	app.audio=Command.Sound.new()
	app.add_child(app.audio)
	app.army=Node3D.new()
	root.add_child(app.army)
	app.effects=Command.Plumes.new()
	root.add_child(app.effects)
	app.effects.build(app.cfg.quality)
	app.camera=Camera3D.new()
	root.add_child(app.camera)
	app.rig=Command.Sight.new(app.camera)
	ui=TimedView.new()
	app.ui=ui
	ui.game=app
	ui.debug=true
	root.add_child(ui)
	test(app.chart.map!=null and not app.land.props.is_empty(),"map resource and valley")

func _load_map(mission:int)->void:
	app.cfg.mission=mission
	app.start(false)
	app.ready_for_input=true
	# Positions for deliberate coincidences below belong to a test copy.
	app.units=app.units.duplicate(true)
	app.stats=app.stats.duplicate(true)

func _find(kind:int,index:=0):
	for mark in ui._pins:
		if mark.kind==kind and mark.index==index:return mark
	return null

func _printed(msg:String,where:Rect2)->bool:
	for item in ui.debug_shapes:
		if item.msg==msg and where.grow(.5).encloses(item.rect):return true
	return false

func _state()->Array:
	var a:Atlas=app.chart
	return [app.units,app.stats,a.focus,a.zoom,a.stops,a.path,a.left,a.marker,a.last_order,app.sim.rng.state,app.sim.clock].duplicate(true)

func _signature()->Array:
	var values:=[ui.debug_shapes.duplicate(true),ui._occupied.duplicate(),ui._leaders.duplicate()]
	for pin in ui._pins:
		values.append([pin.kind,pin.index,pin.world,pin.anchor,pin.bounds,pin.center,pin.edge,pin.yaw,pin.ink,pin.text,pin.tag])
	return values

func _refresh_map(big:bool,brief:=false)->void:
	app.screen=M.BRIEF if brief else M.SORTIE
	app.planning=big and not brief
	var before:=_state()
	var count:int=ui.draws
	ui.queue_redraw()
	await process_frame
	await process_frame
	test(ui.draws>count,"map drawn this frame")
	test(before==_state(),"drawing cannot change navigation or simulation")
	pages+=1
	if not big:small+=1
	var area:Rect2=ui.chart_box() if big else ui.mini_box()
	var focus:Vector2=app.chart.focus if big else app.units[0].p.clamp(Vector2(-431,-431),Vector2(431,431))
	var span:float=app.chart.span() if big else 338.
	var rects:Array[Rect2]=[]
	var captions:Dictionary={}
	var note:="panel "+str(pages)+" "+str(area.size)+" z"+str(app.chart.zoom)
	for pin in ui._pins:
		var raw:Vector2=area.get_center()+(pin.world-focus)*area.size.x/span
		test(pin.anchor.distance_to(raw)<.002,"true anchor "+note)
		test(area.grow(-1.).encloses(pin.bounds),"icon outside "+note)
		test(pin.bounds.get_center().distance_to(pin.center)<.002,"symbol at reserved position")
		if pin.edge!=Vector2.ZERO:
			arrows+=1
			test(pin.kind in [K.PLAYER,K.GOAL,K.STOP,K.ORDER] and not area.has_point(raw),"only navigation marks at edge")
			test(pin.edge.dot(area.get_center().direction_to(raw))>.9999,"true off-map bearing")
			var clearance:Vector2=(area.size-pin.bounds.size)*.5-(pin.center-area.get_center()).abs()
			test(minf(clearance.x,clearance.y)<3.,"arrow at boundary "+note)
		else:test(area.grow(.002).has_point(raw),"outside icon without pointer")
		for box in [pin.bounds,pin.tag]:
			if not box.has_area():continue
			test(area.grow(-1.).encloses(box),"label outside "+note)
			for blocked in rects:test(not box.intersects(blocked),"mark collision "+note)
			rects.append(box)
		if pin.kind==K.STOP:
			captions[pin.bounds]=Atlas.ABC[pin.index]
			test(_printed(Atlas.ABC[pin.index],pin.bounds),"waypoint letter "+note)
		if pin.kind==K.GOAL:
			captions[pin.bounds]=str(pin.index+1)
			test(_printed(str(pin.index+1),pin.bounds),"objective numeral "+note)
		if not pin.text.is_empty():
			captions[pin.tag]=pin.text
			test(pin.tag.has_area(),"missing caption "+pin.text+" "+note)
			test(_printed(pin.text,pin.tag),"tag text "+pin.text)
		symbols+=1
	# Compare actual font boxes, including cartographic labels, with icons
	# and one another. This is independent of the placement solver.
	var labels:Array[Rect2]=[]
	for item in ui.debug_shapes:
		var r:Rect2=item.rect
		if not area.has_point(r.get_center()):continue
		test(area.encloses(r) and item.size>=12,"readable text "+item.msg+" "+note)
		for other in labels:test(not r.intersects(other),"overlapping text "+item.msg+" "+note)
		for box in rects:
			if captions.get(box)==item.msg and box.grow(.5).encloses(r):continue
			test(not box.intersects(r),"covered caption "+item.msg+" "+note)
		labels.append(r)
	for zone in ui.zones:test(not area.intersects(zone.rect),"map symbols do not capture clicks")
	test(_find(K.PLAYER)!=null,"player visible")
	test((_find(K.GOAL,app.stats.step)!=null)==(app.cfg.mission!=3),"active number except practice")

func _crowd(big:bool,brief:bool,delta:Vector2)->void:
	var pos:Vector2=app.stats.objective
	var a:Atlas=app.chart
	app.units[0].p=pos
	app.units[1].p=pos+delta
	var foe:Dictionary=app.units[2]
	foe.p=pos-delta
	foe.seen=true
	var old:Dictionary=app.units[3]
	old.seen=false
	old.age=2.4
	old.last_seen=pos+delta.orthogonal()
	old.p=pos+Vector2(60,65)
	a.last_order=pos+delta
	a.stops=PackedVector2Array([pos,pos+Vector2(0,8),pos+Vector2(8,8),pos+Vector2(8,0)])
	a.path=a.stops.duplicate()
	a.marker=a.stops[0]
	app.sim.clouds=[{"p":Vector3(pos.x,0,pos.y),"r":10.}]
	await _refresh_map(big,brief)
	test(_find(K.PLAYER).world==pos and _find(K.ALLY,1).world==app.units[1].p,"coincident player and wing")
	test(_find(K.GOAL).world==pos and _find(K.ORDER).world==a.last_order,"objective and order")
	test(_find(K.ORDER).text.ends_with(Atlas.cell(a.last_order)),"order cell")
	for i in 4:test(_find(K.STOP,i)!=null and _find(K.STOP,i).world==a.stops[i],"all four stops")
	test((_find(K.ENEMY,2)!=null)==(not brief) and (_find(K.MEMORY,3)!=null)==(not brief),"brief hides enemy and memory")
	if not brief:
		test(_find(K.MEMORY,3).world==old.last_seen and _find(K.MEMORY,3).text=="2 с","last fix and elapsed time")
	var once:=_signature()
	await _refresh_map(big,brief)
	test(_signature()==once,"stable cluster on repeat")
	clusters+=1

func _edges(big:bool,brief:=false)->void:
	var a:Atlas=app.chart
	a.center(Vector2.ZERO)
	var half:float=a.span()*.5 if big else 169.
	app.units[0].p=Vector2.ZERO
	app.units[1].p=Vector2(25.,10.)
	app.units[2].seen=true
	app.units[3].age=-1.
	app.sim.clouds.clear()
	a.path.clear()
	app.stats.progress=.57
	for direction in EDGES:
		for ratio in [.995,1.22]:
			if big and a.zoom==0 and ratio>1.:continue
			var target:Vector2=direction*half*ratio
			app.units[0].p=target if big else Vector2.ZERO
			app.units[2].p=target
			a.last_order=target
			a.stops=PackedVector2Array([target])
			a.marker=target
			app.stats.objective=target
			app.stats.goals[0]=target
			app.sim.clouds=[{"p":Vector3(target.x,0.,target.y),"r":10.}]
			await _refresh_map(big,brief)
			test((_find(K.ENEMY,2)!=null)==(ratio<1. and not brief),"enemy only in actual viewport")
			for kind in [K.GOAL,K.STOP,K.ORDER]:
				var pin=_find(kind)
				test(pin!=null and (pin.edge!=Vector2.ZERO)==(ratio>1.),"shared boundary "+str(kind))

func _privacy(big:bool,brief:bool)->void:
	var a:Atlas=app.chart
	a.reset()
	if big:a.zoom=Atlas.RANGE.size()-1
	app.sim.clouds.clear()
	app.units[0].p=Vector2.ZERO
	app.units[1].p=Vector2(24,18)
	var target:Dictionary=app.units[2]
	var fix:=Vector2(0,54)
	var hidden:=Vector2(-60,18)
	var remote:=Vector2(510,-530)
	for mode in ["unknown","recent","expired","unconfirmed wreck","unseen wreck","outside"]:
		target.live=not mode.ends_with("wreck")
		target.age=-1. if mode in ["unknown","unseen wreck"] else (5.01 if mode=="expired" else 2.)
		target.last_seen=Vector2.INF if target.age<0. else (remote if mode=="outside" else fix)
		target.seen=false
		target.p=hidden
		target.yaw=0.
		await _refresh_map(big,brief)
		var expected:bool=not brief and mode in ["recent","unconfirmed wreck"]
		test((_find(K.MEMORY,2)!=null)==expected,mode+" memory")
		test((_find(K.ENEMY,2)==null and _find(K.WRECK,2)==null),mode+" hidden unit")
		test((ui._pick_label(fix)=="Последний контакт")==expected,"hover over last fix "+mode)
		var original:=_signature()
		var hint:String=ui._pick_label(hidden)
		test(not hint in ["Противник","Подбитый танк"],"hover cannot identify "+mode)
		for p in [fix,Vector2.ZERO,remote]:
			target.p=p
			target.yaw=PI
			await _refresh_map(big,brief)
			test(ui._pick_label(hidden)==hint and original==_signature(),"no position leak "+mode)
			invariants+=1
	target.live=false
	target.seen=true
	target.p=fix
	target.last_seen=fix
	target.age=0.
	await _refresh_map(big,brief)
	test((_find(K.WRECK,2)!=null)==(not brief),"reported wreck")
	target.seen=false
	target.wreck_known=true
	target.age=7.
	target.p=remote
	await _refresh_map(big,brief)
	test(brief or (_find(K.WRECK,2)!=null and _find(K.WRECK,2).world==fix),"confirmed wreck stays at reported fix")
	target.erase("wreck_known")

func _simulation_wreck()->void:
	_load_map(2)
	var guard=app.sim.vehicles[3]
	guard.seen=true
	guard.last_seen=guard.p
	guard.age=0.
	app.sim.wreck(guard,0,"test")
	guard.seen=false
	guard.age=8.
	app.units=app.sim.sample().duplicate(true)
	test(not app.units[3].has("wreck_known") and guard.wreck_known,"confirmation belongs to the simulation")
	await _refresh_map(true)
	var known=_find(K.WRECK,3)
	test(known!=null and known.world==guard.last_seen,"confirmed wreck after memory timeout")
	var visible:=_signature()
	app.units[3].p=Vector2(390.,315.)
	await _refresh_map(true)
	test(visible==_signature() and ui._pick_label(guard.last_seen)=="Подбитый танк","no move after confirmation")
	app.chart.last_order=guard.last_seen
	app.units[1].live=false
	await _refresh_map(true)
	test(_find(K.ORDER)==null,"wing lost, no stale order")

func _offset(rng:RandomNumberGenerator)->Vector2:
	return Vector2(rng.randf_range(-1.,1.),rng.randf_range(-1.,1.))

func _scatter()->void:
	# Additional stress, including several simultaneous contact captions.
	# Never consume the battle's random stream or move its real vehicles.
	var rng:=RandomNumberGenerator.new()
	rng.seed=735927
	_load_map(2)
	var a:Atlas=app.chart
	var start:=pages
	var first:=symbols
	for i in 1400:
		var big:=i%2==1
		var brief:=big and i%7==0
		a.zoom=rng.randi_range(0,3)
		var half:=a.span()*.5 if big else 169.
		a.center(_offset(rng)*(600.-half))
		if not big:app.units[0].p=_offset(rng)*596.
		var centre:Vector2=a.focus if big else app.units[0].p.clamp(-Vector2.ONE*431.,Vector2.ONE*431.)
		var cluster:=centre+_offset(rng)*half*1.04
		if i%5==0:cluster=centre+EDGES[rng.randi()%8]*half*.99
		if i%5==1:cluster=centre
		if i%5==2 and not big:cluster=app.units[0].p
		var spread:float=[0.,2.,8.,16.,32.,75.,135.][rng.randi()%7]
		app.stats.objective=cluster
		app.stats.goals[0]=cluster
		app.stats.progress=rng.randf()
		app.stats.contested=i%11==0
		a.last_order=cluster+_offset(rng)*spread
		a.stops.clear()
		for j in rng.randi_range(1,4):a.stops.append(cluster+_offset(rng)*maxf(spread,8.))
		for s in app.units:
			if s.id==0 and not big:continue
			s.active=true
			s.live=true
			s.seen=s.id<2 or rng.randf()>.5
			s.p=cluster+_offset(rng)*spread
			s.yaw=rng.randf()*TAU
			s.age=rng.randf_range(0.,5.)
			s.last_seen=s.p
		a.marker=a.stops[0]
		a.path=a.stops.duplicate()
		a.path.insert(0,app.units[0].p)
		ui.cursor=ui.chart_box().get_center()
		await _refresh_map(big,brief)
		test(_find(K.ORDER)!=null and _find(K.STOP)!=null,"active navigation survives dense layout")
		for s in app.units:
			if s.id<2 or brief:continue
			var in_view:=Rect2(centre-Vector2.ONE*half,Vector2.ONE*half*2.).has_point(s.p)
			test((_find(K.ENEMY if s.seen else K.MEMORY,s.id)!=null)==in_view,"all contacts in viewport")
	test(pages-start==1400,"scatter sweep completed")
	print("SCATTER seed=",rng.seed," pages=",pages-start," pins=",symbols-first," failures=",failures)

func _heading()->void:
	var original:=[ui.f,ui.strong,ui.head,ui.numeric]
	for font in ["default","DejaVu"]:
		if font=="DejaVu":
			ui.f=ui._system(["DejaVu Sans"],430)
			ui.strong=ui._system(["DejaVu Sans"],650)
			ui.head=ui._system(["DejaVu Sans"],680)
			ui.numeric=ui._system(["DejaVu Sans Mono"],630)
		for pos in [Vector2(0,260),Vector2(0,480),Vector2(596,596),Vector2(-596,-596)]:
			app.units[0].p=pos
			await _refresh_map(false)
			var box:Rect2=ui.mini_box()
			var code:=Rect2()
			var title:=Rect2()
			for item in ui.debug_shapes:
				if item.msg.begins_with("M ") and item.msg.ends_with(Atlas.cell(pos)):code=item.rect
				if item.msg=="Северный съезд" and item.rect.position.x>=box.position.x:title=item.rect
			test(code.has_area() and title.has_area(),"both header fields "+font)
			var gap:=title.position.x-code.end.x
			test(code.position.x>=box.position.x-1. and title.end.x<=box.end.x+1. and gap>=8.,"header gap "+font)
			if ui.size==Vector2(1440,900):print("HEADER ",font," ",Atlas.cell(pos)," gap=",gap)
	ui.f=original[0]
	ui.strong=original[1]
	ui.head=original[2]
	ui.numeric=original[3]

func _controls_and_fire()->void:
	_load_map(0)
	key(KEY_M)
	test(app.planning,"M opens map")
	await _refresh_map(true)
	var panel:Rect2=ui.chart_box()
	var a:Atlas=app.chart
	for p in [Vector2(-345.,0.),Vector2(-330.,-225.),Vector2(0.,-215.),Vector2(330.,-215.)]:
		tap(a.project(panel,p)*ui.scale_px,0 if a.stops.is_empty() else 2)
	var planned:=a.stops.duplicate()
	test(planned.size()==4 and a.path.size()>4,"route through real terrain")
	tap(a.project(panel,Vector2(0,135))*ui.scale_px,2)
	test(a.stops==planned,"fifth stop refused")
	tap(a.project(panel,Vector2(-21.,122.))*ui.scale_px,1)
	test(a.stops==planned and a.last_order.is_finite() and app.stats.order.is_finite(),"independent ally order")
	var origin:Vector2=panel.get_center()*ui.scale_px
	tap(origin,0,MOUSE_BUTTON_WHEEL_UP)
	mouse(origin,MOUSE_BUTTON_LEFT,true)
	move(origin+Vector2(30,0),Vector2(30,0))
	mouse(origin+Vector2(30,0),MOUSE_BUTTON_LEFT,false)
	step(2,{"trigger":true})
	test(a.zoom==1 and a.focus.x<0. and a.stops==planned and app.stats.shots==0,"map gestures never fire")
	key(KEY_SPACE)
	test(a.focus.distance_to(app.units[0].p)<.01 and a.stops==planned,"space recentres on player")
	await _refresh_map(true)
	tap(origin,0,MOUSE_BUTTON_RIGHT)
	await _refresh_map(true)
	test(not a.last_order.is_finite() and a.stops.is_empty() and not _find(K.ORDER) and not _find(K.STOP),"clearing removes flags")
	key(KEY_M)
	test(not app.planning,"fold map")
	_load_map(3)
	step(100)
	test(app.units[0].ready,"range gun ready")
	await _refresh_map(false)
	var at:Vector2=ui.mini_box().get_center()*ui.scale_px
	tap(at)
	step(1)
	test(app.stats.shots==1 and app.chart.stops.is_empty(),"click through miniature fires once")
	step(4)
	test(app.stats.shots==1,"no repeat after release")

func _timing(big:bool)->void:
	ui.debug=false
	app.planning=big
	ui.samples.clear()
	ui.timing=true
	for j in 72:
		app.rig.pan=.01*j
		app.units[0].p.x=sin(app.rig.pan)*8.
		ui.queue_redraw()
		await process_frame
	await process_frame
	ui.timing=false
	ui.debug=true
	var values:Array=ui.samples.slice(8)
	test(values.size()>=60,"timed redraws")
	if values.is_empty():return
	values.sort()
	print("TABLE_US large=",big," frames=",values.size()," median=",values[values.size()/2]," p95=",values[floori(.95*values.size())])

func _blocked_distance()->void:
	# A route can lose its final segment when a wreck closes a lane.
	# The detailed routing tests exercise the solver. Here we present its
	# unavailable / restored / cleared states to the actual display.
	_load_map(0)
	var chart:Atlas=app.chart
	var origin:Vector2=app.units[0].p
	chart.marker=origin+Vector2(2.,-118.)
	chart.stops=PackedVector2Array([chart.marker])
	chart.path=PackedVector2Array([origin])
	chart.left=0.
	chart.unsafe=true
	await _refresh_map(false)
	var box:Rect2=ui.mini_box()
	var bar:=Rect2(box.position-Vector2(0.,39.),Vector2(box.size.x,38.))
	test(_printed("Нет пути",bar) and not _printed("0 м",bar),"blocked route does not claim arrival")
	await _refresh_map(true)
	test(_printed("Проезд перекрыт",ui.page),"blocked route on large map")
	chart.unsafe=false
	chart.path.append(chart.marker)
	chart.measure(app.units[0])
	await _refresh_map(false)
	test(_printed("118 м",bar) and not _printed("Нет пути",bar),"route distance after reopening")
	chart.clear(app.sim)
	await _refresh_map(false)
	test(not _printed("118 м",bar) and not _printed("Нет пути",bar),"clearing a plan clears its label")

func run()->void:
	_setup()
	for view in VIEWS:
		await size_at(view)
		await _blocked_distance()
		_load_map(0)
		await _heading()
		_load_map(2)
		app.units[3].seen=true
		await _refresh_map(true,true)
		test(not _find(K.ENEMY,3),"guard hidden during planning")
		await _refresh_map(true)
		var orchard=_find(K.GOAL)
		var guard=_find(K.ENEMY,3)
		test(orchard!=null and orchard.world==app.stats.goals[0],"orchard objective")
		test(guard!=null and guard.world==app.sim.vehicles[3].p and not guard.bounds.intersects(orchard.bounds),"orchard guard and number")
		for z in Atlas.RANGE.size():
			app.chart.zoom=z
			app.chart.center(app.stats.objective)
			for brief in [true,false]:
				await _crowd(true,brief,Vector2.ZERO)
				await _crowd(true,brief,Vector2(6,-4))
		_load_map(1)
		await _refresh_map(false)
		test(_find(K.ALLY,1)!=null and _find(K.GOAL)!=null,"village miniature")
		for offset in [Vector2.ZERO,Vector2(6,-4)]:await _crowd(false,false,offset)
		for z in Atlas.RANGE.size():
			app.chart.zoom=z
			await _edges(true,true)
			await _edges(true)
		await _edges(false)
		await _privacy(false,false)
		await _privacy(true,false)
		await _privacy(true,true)
		print("VIEW ",view," cumulative pages=",pages," failures=",failures)
	await size_at(Vector2(1440,900))
	await _scatter()
	await _simulation_wreck()
	await _controls_and_fire()
	_load_map(1)
	await _timing(false)
	await _timing(true)
	test(clusters==VIEWS.size()*(Atlas.RANGE.size()*4+2) and invariants==VIEWS.size()*3*6*3,"all cluster and visibility cases ran")
	print("MARKERS ",checks-failures,"/",checks," pages=",pages," mini=",small," pins=",symbols," groups=",clusters," edge=",arrows," hidden=",invariants," failures=",failures)
	app.effects.free()
	app.army.free()
	ui.free()
	app.camera.free()
	app.free()
	quit(1 if failures else 0)
