extends "res://lab/flow.gd"
## Check actual map text rectangles without disclosing unseen contacts.
var names:Dictionary={}
var draws:=0
var labels:=0
var west:=Vector2(-345.,-59.)
var target

func read_labels(label:String)->Dictionary:
	ui.queue_redraw()
	await process_frame
	await process_frame
	draws+=1
	var panel:Rect2=ui.chart_box()
	var result:={}
	for item in ui.debug_shapes:
		if not names.has(item.msg) or not panel.has_point(item.rect.get_center()):continue
		test(panel.grow(-1.).encloses(item.rect),label+" clipped "+item.msg)
		for previous in result.values():
			test(not previous.intersects(item.rect),label+" overlap of place names")
		result[item.msg]=item.rect
		labels+=1
	return result

func disjoint(layout:Dictionary,point:Vector2,r:float,note:String)->void:
	var hit:=Rect2(point-Vector2.ONE*r,Vector2.ONE*2.*r)
	for name in layout:
		test(not layout[name].intersects(hit),note+" covered "+name)

func sweep(view:Vector2)->void:
	await size_at(view)
	app.chart.reset()
	app.chart.labels=true
	app.units[0].p=Vector2(-329.,258.)
	app.units[1].p=Vector2(-350.,289.)
	for i in range(2,app.units.size()):app.units[i].active=false
	target=app.units[2]
	target.active=true
	target.live=true
	target.seen=false
	target.age=-1.
	target.last_seen=Vector2.INF
	target.p=west
	var empty:=await read_labels("default")
	test(empty.size()==names.size(),"all default labels")
	target.p=Vector2(332.,-55.)
	var hidden:=await read_labels("unseen")
	test(empty==hidden,"unknown contact does not move labels")
	var panel:Rect2=ui.chart_box()
	for z in 4:
		app.chart.zoom=z
		app.chart.center(west)
		var at:Vector2=app.chart.project(panel,west)
		target.p=west
		target.seen=true
		target.age=0.
		var contact:=await read_labels("visible")
		test(contact.has("Западный брод"),"keep west ford visible at zoom "+str(z))
		disjoint(contact,at,9.,"visible marker")
		var repeat:=await read_labels("stable")
		test(contact==repeat,"label placement stable on redraw")
		target.seen=false
		target.age=2.
		target.last_seen=west
		target.p=west+Vector2(0,140)
		var ghost:=await read_labels("ghost")
		disjoint(ghost,at,8.,"last contact marker")
		target.p=Vector2(100.,175.)
		test(ghost==await read_labels("ghost2"),"last contact cannot track a hidden tank")
		target.age=8.
		target.last_seen=Vector2.INF
		app.units[0].p=west
		var own:=await read_labels("player")
		disjoint(own,at,17.,"player arrow")
		app.units[0].p=Vector2(-329,258)
		app.units[1].p=west
		disjoint(await read_labels("wing"),at,9.,"wing")
		app.units[1].p=Vector2(-350.,289.)
		app.chart.last_order=west
		var order:=await read_labels("order")
		disjoint(order,at+Vector2(6,-9),9.,"command flag")
		app.chart.last_order=Vector2.INF
		app.chart.stops=PackedVector2Array([west])
		disjoint(await read_labels("route"),at,11.,"route marker")
		app.chart.stops.clear()
		app.chart.path=PackedVector2Array([west+Vector2.UP*85.,west+Vector2.DOWN*85.])
		var route:=await read_labels("path")
		for r in route.values():
			test(ui.crop_line(r.grow(2.),app.chart.project(panel,app.chart.path[0]),app.chart.project(panel,app.chart.path[1])).is_empty(),"route crosses text")
		app.chart.path.clear()
		app.sim.clouds.append({"p":Vector3(west.x,0.,west.y),"r":5.})
		disjoint(await read_labels("smoke"),at,maxf(4.,5.*panel.size.x/app.chart.span()),"smoke")
		app.sim.clouds.clear()
		for x in range(-70,71,10):
			target.p=west+Vector2(x,0.)*(app.chart.span()/panel.size.x)
			target.seen=true
			target.age=0.
			var traffic:=await read_labels("moving")
			test(traffic.has("Западный брод"),"do not erase the crossing")
			disjoint(traffic,at+Vector2(x,0.),9.,"moving contact")
		target.seen=false
		target.age=-1.
		if z>0:
			for edge in [Vector2(600,600),Vector2(-600,600),Vector2(600,-600),Vector2(-600,-600)]:
				app.chart.center(edge)
				await read_labels("edge")
	app.chart.labels=false
	test((await read_labels("disabled")).is_empty(),"toggle off")
	app.chart.labels=true

func run()->void:
	app=load("res://deployment.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	ui=app.ui
	ui.debug=true
	for pair in Ops.MAP_LABELS:names[pair[0]]=true
	key(KEY_3)
	key(KEY_ENTER)
	key(KEY_M)
	test(app.planning,"map during sortie")
	for size in [Vector2(960,540),Vector2(1280,720),Vector2(1440,900),Vector2(1920,810)]:
		await sweep(size)
	print("PLACES ",checks-failures,"/",checks," pages=",draws," names=",labels," failures=",failures)
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)
