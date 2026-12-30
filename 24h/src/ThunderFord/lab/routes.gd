extends "res://lab/markers.gd"
## godot --headless --audio-driver Dummy --fixed-fps 60 --path . --script res://lab/routes.gd
## Add -- --markers-only to run the original marker checks on the same light setup.
## Add -- --survey to include 2,000 more clicks on the valley.
const Flat=preload("res://forces/lab/flat.gd")
const DT:=1./60.

# Command, UI, simulation and navigation stay real. TF2E omits model and cloud banks.
class Bench extends Command:
	func _mount_showcase()->void:
		gallery_state=sim.pose_for_display(START,PI-.085,.295,.06)
	func _new_squad()->void:pass

class Valley extends Command.Land:
	var requests:=0
	func route(a:Vector2,b:Vector2,avoid:PackedVector2Array=PackedVector2Array())->PackedVector2Array:
		requests+=1
		return super.route(a,b,avoid)

func _setup()->void:
	app=Bench.new()
	app.qa=true
	app.cfg.initialize(true)
	app.land=Valley.new()
	app.chart.setup(app.land)
	app.audio=Command.Sound.new()
	app.add_child(app.audio)
	app.army=Node3D.new()
	root.add_child(app.army)
	app.effects=Command.Plumes.new()
	app.effects.quality=0
	root.add_child(app.effects)
	app.camera=Camera3D.new()
	root.add_child(app.camera)
	app.rig=Command.Sight.new(app.camera)
	ui=TimedView.new()
	app.ui=ui
	ui.game=app
	ui.debug=true
	root.add_child(ui)
	test(app.chart.map!=null and not app.land.props.is_empty(),"map resource and valley")

# Two deterministic ways to fail a leg, with a bend that can already have
# been passed when a later edit fails.
class Gate extends Flat:
	var closed:=Vector2.INF
	var partial:=false
	var calls:=0
	var samples:=0
	var bodies:=PackedVector2Array()
	func known()->PackedVector2Array:
		samples+=1
		return bodies
	func route(a:Vector2,b:Vector2,avoid:PackedVector2Array=PackedVector2Array())->PackedVector2Array:
		calls+=1
		var corner:=(a+b)*.5+Vector2(0.,12.)
		if b==closed or avoid.has(b):
			return PackedVector2Array([a,corner]) if partial else PackedVector2Array()
		return PackedVector2Array([a,corner,b])

func _route_state(a:Atlas)->Array:
	return [a.stops.duplicate(),a.path.duplicate(),a.marker,a.left,a.unsafe,a.version,a.last_count,a.next_plan]

func _plan(a:Atlas)->Array:
	return _route_state(a)+[a.last_order,a.order_tip]

func _pose(at:Vector2)->Transform3D:
	return Transform3D(Basis.IDENTITY,Vector3(at.x,0.,at.y))

func _length(path:PackedVector2Array)->float:
	var distance:=0.
	for i in range(1,path.size()):distance+=path[i-1].distance_to(path[i])
	return distance

func _valid(a:Atlas,at:Vector2,goals:PackedVector2Array)->bool:
	if a.unsafe or goals.is_empty() or a.stops!=goals or a.marker!=goals[0]:return false
	if a.path.is_empty() or a.path[0]!=at or a.path[-1]!=goals[-1]:return false
	var i:=0
	for point in a.path:
		if i<goals.size() and point==goals[i]:i+=1
	return i==goals.size() and absf(a.left-_length(a.path))<.001

func _empty(a:Atlas)->bool:
	return a.stops.is_empty() and a.path.is_empty() and not a.marker.is_finite() and a.left==0. and not a.unsafe

func _gate()->void:
	var land:=Gate.new()
	var a:=Atlas.new()
	a.known=land.known
	var b:=Command.Fight.new(land,0,0)
	var u:=b.sample().duplicate(true)
	var first:=Vector2(100,260)
	var second:=Vector2(200,260)
	var flag:=Vector2(0,140)
	var turn:=Vector2(50,272)
	land.closed=second
	for mode in [0,2]:
		u[0].pose=_pose(Vector2(0,260))
		a.place(first,0,b,land,u)
		a.place(flag,1,b,land,u)
		u[0].pose=_pose(turn)
		a.step(.3,land,u,b.order_at)
		test(_valid(a,turn,PackedVector2Array([first])) and a.path.size()==2,"passed bend")
		var saved:=_plan(a)
		var count:=land.calls
		var msg:=a.place(second,mode,b,land,u)
		print("REFUSE mode=",mode," calls=",land.calls-count," unchanged=",saved==_plan(a)," ",msg)
		test(msg=="Проезд не найден" and _plan(a)==saved and b.order_at==flag,"atomic refusal "+str(mode))
		test(land.calls-count==1,"no extra search on refusal "+str(mode))
	land.partial=true
	var old:=_plan(a)
	test(a.place(second,2,b,land,u)=="Проезд не найден" and _plan(a)==old,"partial leg rejected")
	land.closed=Vector2.INF
	land.partial=false
	a.place(first,0,b,land,u)
	a.place(second,2,b,land,u)
	var goals:=PackedVector2Array([first,second])
	test(_valid(a,turn,goals),"two complete legs")
	land.closed=second
	land.rev+=1
	var at:=land.calls
	var samples:=land.samples
	a.step(DT,land,u,b.order_at)
	print("BLOCK last leg path=",a.path," left=",a.left," unsafe=",a.unsafe)
	test(a.unsafe and a.path.is_empty() and a.left==0. and a.marker==first and a.stops==goals,"no partial distance")
	test(land.calls-at==2 and land.samples-samples==1,"one pass for changed terrain")
	old=_plan(a)
	test(a.place(Vector2(265,260),2,b,land,u)=="Проезд не найден" and old==_plan(a),"blocked append preserves intent")
	old=_plan(a)
	var near:=a.place(second+Vector2(2,0),2,b,land,u)
	test(not near.contains("Путь до") and not near.contains("0 м") and old==_plan(a),"near blocked stop cannot promise a route")
	land.closed=Vector2.INF
	land.rev+=1
	at=land.calls
	a.step(DT,land,u,b.order_at)
	test(land.calls-at==2 and _valid(a,turn,goals) and a.last_order==flag,"whole route restored on revision")
	at=land.calls
	var stable:=a.path.duplicate()
	for i in 600:a.step(DT,land,u,b.order_at)
	print("IDLE frames=600 calls=",land.calls-at)
	test(land.calls==at and stable==a.path,"stationary plan needs no new search")
	land.bodies.append(first)
	at=land.calls
	samples=land.samples
	a.step(DT,land,u,b.order_at)
	test(a.unsafe and a.left==0. and a.path.is_empty() and a.stops==goals,"known obstacle blocks first leg")
	test(land.calls==at+1 and land.samples==samples+1,"new obstacle sampled once")
	land.bodies[0]=Vector2(400,0)
	at=land.calls
	for i in 90:a.step(DT,land,u,b.order_at)
	test(_valid(a,turn,goals) and land.calls-at==2,"same obstacle count, new position")
	u[0].pose=_pose(first+Vector2(10,0))
	var advance:=a.step(DT,land,u,b.order_at)
	test(advance.ends_with(Atlas.cell(second)) and _valid(a,first+Vector2(10,0),PackedVector2Array([second])),"next marker at 10 m")
	u[0].pose=_pose(second)
	test(a.step(DT,land,u,b.order_at)=="Маршрут завершён" and _empty(a) and a.last_order==flag,"arrival keeps order")
	at=land.calls
	samples=land.samples
	for i in 100:a.step(DT,land,u,b.order_at)
	test(at==land.calls and samples==land.samples,"empty plan never polls")

func _valley_clicks()->void:
	var land:Valley=app.land
	var b:=Command.Fight.new(land,0,0)
	var u:=b.sample()
	var a:=Atlas.new()
	a.known=b.obstacles
	var player:Vector2=u[0].p
	var first:=Vector2(-1,135)
	var goals:=PackedVector2Array([first])
	var msg:=a.place(first,0,b,land,u)
	test(_valid(a,player,goals) and msg=="Путь до Е8  ·  125 м","first point on west side of grid")
	for x in [-1.,1.,4.]:
		var before:=_plan(a)
		var n:=land.requests
		msg=a.place(Vector2(x,135),2,b,land,u)
		print("NEAR delta=",x+1.," m calls=",land.requests-n," ",msg)
		test(before==_plan(a) and land.requests==n,"no change within 5 m, x="+str(x))
		test(msg.contains("Е8") and not msg.contains("Ж8"),"acknowledge actual cell, x="+str(x))
	var begin:=land.requests
	for p in [Vector2(4.01,135),Vector2(0,-56),Vector2(330,-215)]:
		goals.append(p)
		msg=a.place(p,2,b,land,u)
		test(_valid(a,player,goals) and msg=="Путь до %s  ·  %d м"%[Atlas.cell(p),roundi(a.left)],"accepted endpoint "+str(p))
	print("CHAIN legs=4 extra searches for 3 appends=",land.requests-begin," left=",a.left)
	test(land.requests-begin==3,"append only new legs on unchanged terrain")
	var old:=_plan(a)
	var count:=land.requests
	test(a.place(Vector2(0,280),2,b,land,u)=="В маршруте уже четыре точки" and _plan(a)==old and land.requests==count,"fifth refused")
	var nav:=_route_state(a)
	msg=a.place(Vector2(200,-42),1,b,land,u)
	var flag:=b.order_at
	print("SNAP order И6 -> ",flag," ",msg)
	test(flag.is_finite() and flag==a.last_order and land.is_free(flag,2.6) and msg=="Союзник направлен в З6","order at adjusted point")
	test(nav==_route_state(a) and land.requests==count,"order independent of full route")
	var blocked:=Vector2(184,-22)
	old=_plan(a)
	for mode in [0,1]:
		test(a.place(blocked,mode,b,land,u)=="Место непроходимо" and _plan(a)==old and b.order_at==flag,"water refuses "+str(mode))
	var dead_end:=Vector2(-34,-232)
	var short:=land.route(player,dead_end,b.obstacles())
	test(land.is_free(dead_end,2.6) and not short.is_empty() and short[-1]!=dead_end,"real valley partial route fixture")
	msg=a.place(dead_end,0,b,land,u)
	print("PARTIAL end=",short[-1]," requested=",dead_end," ",msg)
	test(msg=="Проезд не найден" and _plan(a)==old and b.order_at==flag,"do not draw through final obstacle")
	var offset:=Vector2(46,-258)
	var other:=u.duplicate(true)
	other[0].p=offset
	other[0].pose=_pose(offset)
	var dest:=Vector2(0,-215)
	var cut:=land.route(offset,dest,b.obstacles())
	test(not cut.is_empty() and cut[0]!=offset and cut[-1]==dest and not land._line_free(offset,cut[0],b.obstacles()),"start on far side of obstacle")
	var fresh:=Atlas.new()
	fresh.known=b.obstacles
	msg=fresh.place(dest,0,b,land,other)
	print("PARTIAL start=",offset," first=",cut[0]," ",msg)
	test(_empty(fresh) and msg=="Проезд не найден","do not invent a missing start")
	var raw:=Vector2(300,0)
	msg=a.place(raw,0,b,land,u)
	var q:=a.marker
	test(_valid(a,player,PackedVector2Array([q])) and q!=raw and q.distance_to(raw)<20.001 and land.is_free(q,2.6),"free bank replaces water")
	test(Atlas.cell(raw)=="К7" and msg=="Путь до И6  ·  %d м"%roundi(a.left) and flag==a.last_order and b.order_at==flag,"snapped cell, order unchanged")
	old=_plan(a)
	test(a.place(raw,2,b,land,u).contains("И6") and old==_plan(a),"near test is after snapping")
	a.step(.5,land,u,b.order_at)
	old=_plan(a)
	b.result=1
	msg=a.place(Vector2(120,360),1,b,land,u)
	print("ORDER rejected actual=",b.order_at," flag=",a.last_order," ",msg)
	test(msg=="Приказ не принят" and _plan(a)==old and b.order_at==flag,"finished battle refuses changed order")
	test(a.place(flag,1,b,land,u)=="Приказ не принят" and _plan(a)==old,"finished battle refuses same pin too")
	b.result=0
	var keep:=_route_state(a)
	var lost:=u.duplicate(true)
	lost[1].active=false
	a.step(DT,land,lost,flag)
	test(not a.last_order.is_finite() and a.order_tip==0.,"inactive wing beats stale status")
	test(a.place(Vector2.ZERO,1,b,land,lost)=="Союзник недоступен" and b.order_at==flag,"inactive wing cannot receive order")
	a.step(DT,land,u,flag)
	test(a.last_order==flag,"synchronise active order")
	b.wreck(b.vehicles[1],2,"test")
	a.step(DT,land,b.sample(),b.order_at)
	test(not a.last_order.is_finite() and a.order_tip==0. and not b.order_at.is_finite(),"destroyed wing clears order")
	test(a.stops==keep[0] and a.path==keep[1] and a.marker==keep[2] and a.left==keep[3],"losing ally keeps player route")
	a.clear(b)
	test(_empty(a) and not a.last_order.is_finite(),"clear after loss")

func _wall()->void:
	var land:Valley=app.land
	var wall:=land.props[61]
	var start:=wall.p+wall.v*22.
	var end:=wall.p-wall.v*22.
	var u:=[{"pose":_pose(start),"live":true,"team":0,"id":0}]
	var a:=Atlas.new()
	a.place(end,0,null,land,u)
	var goals:=PackedVector2Array([end])
	var before:=a.path.duplicate()
	var distance:=a.left
	var rev:=land.rev
	var n:=land.requests
	var hit:={"id":wall.id,"p":Vector3(wall.p.x,wall.y,wall.p.y),"n":Vector3.UP,"kind":"stone"}
	test(wall.kind==Command.Land.S.WALL and _valid(a,start,goals) and before.size()>2,"detour around wall 61")
	land.impact(hit,1.,Vector3.FORWARD)
	a.step(DT,land,u,Vector2.INF)
	test(not wall.down and rev==land.rev and n==land.requests and a.path==before,"nonfatal hit no replan")
	land.impact(hit,1.,Vector3.FORWARD)
	a.step(DT,land,u,Vector2.INF)
	print("WALL id=61 before=",distance," after=",a.left," calls=",land.requests-n)
	test(wall.down and land.rev==rev+1 and land.requests==n+1,"one search on destruction")
	test(_valid(a,start,goals) and a.path.size()==2 and is_equal_approx(a.left,44.),"open wall shortcut")
	land.reset()
	a.step(DT,land,u,Vector2.INF)
	test(not wall.down and land.requests==n+2 and a.path==before and a.left==distance,"wall restored on reset")

func _wreck()->void:
	var land:Valley=app.land
	var b:=Command.Fight.new(land,0,0)
	var a:=Atlas.new()
	a.known=b.obstacles
	var origin:Vector2=b.sample()[0].p
	var dest:=Vector2(0,-56)
	var target:=Vector2(0,135)
	var foe:=b.vehicles[2]
	var goals:=PackedVector2Array([dest])
	a.place(dest,0,b,land,b.sample())
	a.place(Vector2(-100,224),1,b,land,b.sample())
	var path:=a.path.duplicate()
	var distance:=a.left
	var n:=land.requests
	var flag:=a.last_order
	foe.p=target
	foe.seen=false
	foe.age=2.
	foe.last_seen=Vector2(-75,149)
	b.wreck(foe,0,"test")
	var u:=b.sample()
	for i in 100:a.step(DT,land,u,b.order_at)
	test(not foe.wreck_known and b.obstacles().size()==3 and a.path==path and a.left==distance,"unknown wreck has no effect")
	test(land.requests==n,"no search for hidden wreck")
	var fallback:=Atlas.new()
	var shadow:Dictionary=u[2].duplicate(true)
	shadow.pose=_pose(target)
	test(fallback.wrecks([shadow]).is_empty(),"memory alone is not an obstacle")
	shadow.wreck_known=true
	test(fallback.wrecks([shadow])==PackedVector2Array([foe.last_seen]),"use last fix without provider")
	shadow.active=false
	test(fallback.wrecks([shadow]).is_empty(),"ignore inactive vehicles")
	var blocked:=Atlas.new()
	blocked.known=b.obstacles
	blocked.place(target,0,b,land,u)
	test(blocked.marker==target,"unknown hull cannot deflect a click")
	foe.last_seen=target
	foe.wreck_known=true
	n=land.requests
	a.step(DT,land,u,b.order_at)
	var gap:=INF
	for i in range(1,a.path.size()):
		for obstacle in b.obstacles():
			gap=minf(gap,obstacle.distance_to(Geometry2D.get_closest_point_to_segment(obstacle,a.path[i-1],a.path[i])))
	print("WRECK detour=",a.left," old=",distance," clearance=",gap," calls=",land.requests-n)
	test(land.requests==n+1 and gap>=4.2 and a.left>distance and a.last_order==flag and _valid(a,origin,goals),"confirmed hull diverts route")
	blocked.step(DT,land,u,b.order_at)
	print("WRECK on stop unsafe=",blocked.unsafe," left=",blocked.left," path=",blocked.path)
	test(blocked.unsafe and blocked.path.is_empty() and blocked.left==0. and blocked.marker==target,"wreck occupies stop")
	n=land.requests
	for i in 120:blocked.step(DT,land,u,b.order_at)
	test(land.requests==n,"stable blockage, no retry loop")
	foe.active=false
	blocked.step(DT,land,u,b.order_at)
	a.step(DT,land,u,b.order_at)
	test(_valid(blocked,origin,PackedVector2Array([target])) and a.path==path and a.left==distance and a.last_order==flag,"obstacle removed without losing route")

func _click_world(at:Vector2,mode:=0,button_id:=MOUSE_BUTTON_LEFT)->void:
	tap(app.chart.project(ui.chart_box(),at)*ui.scale_px,mode,button_id)

func _display()->void:
	ui.queue_redraw()
	await process_frame
	await process_frame

func _has_label(label:String)->bool:
	for item in ui.debug_shapes:
		if item.msg==label:return true
	return false

func _controls()->void:
	app.reset_orbit()
	app.yard()
	app.ready_for_input=true
	var a:Atlas=app.chart
	var runs:=0
	for model in 2:
		if model!=app.cfg.model:key(KEY_TAB)
		for mode in 4:
			key(KEY_1+mode)
			key(KEY_M)
			await size_at([Vector2(1440,810),Vector2(960,540),Vector2(1440,900),Vector2(1680,720)][mode])
			await _display()
			var label:=" model=%d mission=%d"%[model,mode]
			test(app.screen==M.BRIEF and app.cfg.model==model and app.sim.mode==mode and _empty(a),"fresh plan"+label)
			var origin:Vector2=app.units[0].p
			var dir:=Vector2.DOWN if mode==1 else Vector2.UP
			if mode==0:
				_click_world(Vector2(-1.,135.))
				_click_world(Vector2(1.,135.),2)
				await _display()
				test(a.stops.size()==1 and Atlas.cell(a.marker)=="Е8" and app.message.contains("Е8") and _has_label(app.message),"cross-cell Ctrl click visible"+label)
				test(_has_label("До Е8   ·   125 м   /   Точек  1"),"actual route on large map")
			_click_world(origin+dir*52.)
			_click_world(origin+dir*96.,2)
			var goals:=a.stops.duplicate()
			var plan:=_route_state(a)
			_click_world(origin+dir*54.+Vector2(13,0),1)
			var order:=a.last_order
			test(_route_state(a)==plan and goals.size()==2 and _valid(a,origin,goals),"Ctrl and Shift independent"+label)
			test(app.stats.order==order and order.is_finite()==(mode!=3),"wing availability"+label)
			if mode==3:test(app.message=="Союзник недоступен","range feedback"+label)
			var seq:int=app.sequence
			key(KEY_ENTER)
			test(app.sequence==seq+1 and app.screen==M.SORTIE and _valid(a,origin,goals) and a.last_order==order and app.stats.order==order,"plan to battle"+label)
			key(KEY_M)
			await _display()
			test(app.planning and _find(K.STOP)!=null and _find(K.STOP).world==goals[0] and (_find(K.ORDER)!=null)==(mode!=3),"draw first marker and flag"+label)
			var at:Vector2=ui.chart_box().get_center()*ui.scale_px
			mouse(at,MOUSE_BUTTON_LEFT,true)
			move(at+Vector2(40,0),Vector2(40,0))
			mouse(at+Vector2(40,0),MOUSE_BUTTON_LEFT,false)
			_click_world(origin,2,MOUSE_BUTTON_RIGHT)
			step(2,{"trigger":true})
			test(app.stats.shots==0 and _empty(a) and a.order_tip==0. and not a.last_order.is_finite() and not app.stats.order.is_finite(),"clear both, no fire"+label)
			_click_world(origin+dir*55.,2)
			_click_world(origin+dir*84.,1)
			test(a.stops.size()==1 and a.marker==a.stops[0] and a.last_order.is_finite()==(mode!=3),"Ctrl first point after clear"+label)
			key(KEY_M)
			key(KEY_ESCAPE)
			app.act("retry")
			key(KEY_ENTER)
			test(app.sequence==seq+2 and app.screen==M.SORTIE and _empty(a) and not a.last_order.is_finite() and not app.stats.order.is_finite(),"retry clears all"+label)
			app.yard()
			runs+=1
	print("COMMAND plan/start/clear/retry=",runs," practice=2")

func _turn()->void:
	# First turn is only sqrt(13) m from the player. Skipping it cuts into a wall.
	var land:Valley=app.land
	var a:=Atlas.new()
	var start:=Vector2(46,-171)
	var end:=Vector2(86,-155)
	var u:=[{"pose":_pose(start),"live":true,"id":0,"team":0}]
	a.place(end,0,null,land,u)
	var line:=a.path.duplicate()
	var n:=land.requests
	test(line.size()==3 and line[1]==Vector2(48,-168) and not land._line_free(start,end,PackedVector2Array()),"necessary nearby turn")
	for i in 100:a.step(DT,land,u,Vector2.INF)
	print("TURN stationary ",line," -> ",a.path)
	test(a.path==line and a.left==_length(line) and land.requests==n,"no corner cut while stopped")
	u[0].pose=_pose(start.lerp(Vector2(48,-168),.1))
	a.step(DT,land,u,Vector2.INF)
	test(a.path.size()==3,"no jump before reaching turn")
	u[0].pose=_pose(Vector2(48,-168))
	a.step(DT,land,u,Vector2.INF)
	test(a.path==PackedVector2Array([Vector2(48,-168),end]) and a.left==_length(a.path),"trim reached turn")
	u[0].pose=_pose(start)
	n=land.requests
	for i in 90:a.step(DT,land,u,Vector2.INF)
	test(a.path==line and land.requests-n==1,"reverse back across the turn before the next plan")

func _short_leg()->void:
	var land:=Gate.new()
	var a:=Atlas.new()
	var u:=[{"pose":_pose(Vector2(50,40)),"live":true,"id":0,"team":0}]
	var end:=Vector2(50,-3)
	land.wall=0.
	land.closed=end
	a.place(Vector2(50,3),0,null,land,u)
	var old:=_plan(a)
	var msg:=a.place(end,2,null,land,u)
	print("SHORT blocked 6 m ",msg)
	test(msg=="Проезд не найден" and _plan(a)==old,"empty route across a solid wall is not a short cut")
	land.wall=-INF
	land.closed=Vector2.INF
	land.rev+=1
	a.place(end,2,null,land,u)
	test(_valid(a,Vector2(50,40),PackedVector2Array([Vector2(50,3),end])),"6 m open leg allowed")

func _block_display()->void:
	app.cfg.mission=0
	app.start(false)
	key(KEY_M)
	await size_at(Vector2(1440,810))
	await _display()
	_click_world(Vector2(0,135))
	var a:Atlas=app.chart
	var initial:String=app.message
	var target:=a.marker
	var foe=app.sim.vehicles[2]
	foe.p=target
	foe.ground(app.land,true)
	foe.seen=true
	foe.last_seen=target
	app.sim.wreck(foe,0,"test")
	app._physics_process(DT)
	await _display()
	print("BLOCK display=",app.message," unsafe=",a.unsafe," old toast=",_has_label(initial))
	test(a.unsafe and a.marker==target and _has_label("Проезд перекрыт") and not _has_label(initial),"full map retires old success on a block")
	var time:float=app.message_time
	app._physics_process(DT)
	test(app.message_time<time,"no repeated blockage notification")
	key(KEY_M)
	await _display()
	print("MINI unsafe=",a.unsafe," shows zero=",_has_label("0 м"))
	key(KEY_M)
	foe.active=false
	app._physics_process(DT)
	await _display()
	test(not a.unsafe and a.marker==target and app.message==initial and _has_label(initial) and not _has_label("Проезд перекрыт"),"recovery shows accepted destination")
	app.yard()

func _pointer_limit()->void:
	# Real MouseButton -> UI.anchor -> Atlas.lift, with fractional pixels.
	var pairs:=[[Vector2(-1,135),Vector2(4,135)],[Vector2(0,99),Vector2(0,104)],[Vector2(-2,139),Vector2(1,135)]]
	var a:Atlas=app.chart
	key(KEY_M)
	var kept:=0
	var fits:=0
	var outside:=0
	var worst:=0.
	for view in VIEWS:
		await size_at(view)
		await _display()
		var area:Rect2=ui.chart_box()
		for z in Atlas.RANGE.size():
			a.zoom=z
			for pair in pairs:
				var p:Vector2=pair[0]
				var q:Vector2=pair[1]
				a.center(p)
				_click_world(p)
				var exact:=a.marker
				var read:=a.map_to_world(area,ui.anchor(a.project(area,q)*ui.scale_px))
				worst=maxf(worst,absf(read.distance_to(exact)-5.))
				var n:int=app.land.requests
				_click_world(q,2)
				if a.stops.size()==1 and a.marker==exact:
					kept+=1
					if app.message.contains(Atlas.cell(p)) and n==app.land.requests:fits+=1
				_click_world(p)
				_click_world(q+p.direction_to(q)*.001,2)
				if a.stops.size()==2 and a.marker==exact and app.message.contains(Atlas.cell(q)):outside+=1
	var total:=VIEWS.size()*Atlas.RANGE.size()*pairs.size()
	print("POINTER 5 m kept=",kept,"/",total," correct and no search=",fits,"/",total," 5.001 m added=",outside,"/",total," max error=",worst)
	test(kept==total and worst<.0005,"projected 5 m at every view and zoom")
	test(fits==total,"5 m feedback without redundant searches")
	test(outside==total,"5.001 m accepted across cell lines")
	var b:=Command.Fight.new(app.land,0,0)
	a.reset()
	a.known=b.obstacles
	a.place(Vector2(-1,135),0,b,app.land,b.sample())
	a.place(Vector2(4.0001,135),2,b,app.land,b.sample())
	test(a.stops.size()==2,"unprojected world input keeps strict 5 m limit")

func _moving()->void:
	var land:=Gate.new()
	var a:=Atlas.new()
	var u:=[{"pose":_pose(Vector2.ZERO),"live":true,"id":0,"team":0}]
	var goals:=PackedVector2Array([Vector2(150,0),Vector2(150,-80),Vector2(150,0),Vector2(220,0)])
	for i in goals.size():a.place(goals[i],0 if i==0 else 2,null,land,u)
	var fixed:=a.path.slice(2)
	var n:=land.calls
	var good:=true
	for i in 600:
		var p:=Vector2((i+1)*.1,0)
		u[0].pose=_pose(p)
		a.step(DT,land,u,Vector2.INF)
		good=good and _valid(a,p,goals) and a.path.slice(2)==fixed
	print("MOVING frames=600 stationary legs=3 calls=",land.calls-n)
	test(good and land.calls-n==7,"motion refreshes only the moving leg of a looping route")
	land.closed=goals[-1]
	land.rev+=1
	n=land.calls
	a.step(DT,land,u,Vector2.INF)
	test(a.unsafe and land.calls==n+4 and a.left==0. and a.path.is_empty(),"invalidate fixed legs when the world changes")
	u[0].pose=_pose(goals[0])
	var msg:=a.step(DT,land,u,Vector2.INF)
	test(a.unsafe and a.marker==goals[1] and msg.contains("проезда") and not msg.contains("Дальше"),"advance does not announce a blocked path")
	land.closed=Vector2.INF
	land.rev+=1
	a.step(DT,land,u,Vector2.INF)
	test(_valid(a,goals[0],goals.slice(1)),"recover after advancing with a blocked tail")

func _order_reply()->void:
	var land:=Gate.new()
	var a:=Atlas.new()
	var b:=Command.Fight.new(land,0,0)
	var u:=b.sample()
	a.place(Vector2(0,140),0,b,land,u)
	var route:=_route_state(a)
	var radio:=Receiver.new()
	var msg:=a.place(Vector2(-1,135),1,radio,land,u)
	print("ORDER adjusted ",msg," actual=",radio.order_at)
	test(msg=="Союзник направлен в Ж8" and a.last_order==radio.order_at and route==_route_state(a),"use receiver's final coordinates")
	radio.busy=true
	a.step(.7,land,u,radio.order_at)
	var old:=_plan(a)
	msg=a.place(Vector2(-200,-150),1,radio,land,u)
	test(msg=="Приказ не принят" and _plan(a)==old and a.last_order==radio.order_at,"silent order refusal leaves old pin and timer")
	radio.busy=false
	a.clear(radio)
	test(_empty(a) and not a.last_order.is_finite() and not radio.order_at.is_finite(),"clear both on command")

class Receiver:
	var busy:=false
	var order_at:=Vector2.INF
	func order(p:Vector2)->void:
		if not busy:order_at=p+Vector2(2,0) if p.is_finite() else Vector2.INF

func _range_respawn()->void:
	# Let the actual practice mission replace a wreck. No manual removal.
	var land:Valley=app.land
	var b:=Command.Fight.new(land,3,0)
	var a:=Atlas.new()
	a.known=b.obstacles
	var dummy:=b.vehicles[1]
	dummy.seen=true
	dummy.last_seen=dummy.p
	dummy.age=0.
	var msg:=a.place(dummy.p,0,b,land,b.sample())
	var original:=a.path.duplicate()
	var distance:=a.left
	var calls:=land.requests
	b.wreck(dummy,0,"test")
	var closed:=0
	var stable:=true
	var notices:PackedStringArray=[]
	for i in 660:
		b.step(DT,{})
		var note:=a.step(DT,land,b.sample(),b.order_at)
		if not note.is_empty():notices.append(note)
		if a.unsafe:closed+=1
		stable=stable and a.marker==dummy.p and a.unsafe==(b.vehicles[1]==dummy)
	print("RANGE frames=660 blocked=",closed," calls=",land.requests-calls," notices=",notices)
	test(stable and closed==539 and b.vehicles[1]!=dummy,"practice wreck and automatic replacement at 9 s")
	test(notices.size()==2 and notices[-1]==msg and land.requests-calls==2,"only transitions trigger search and feedback")
	test(a.path==original and a.left==distance and not a.last_order.is_finite() and _valid(a,Vector2(350,300),PackedVector2Array([dummy.p])),"practice path restored exactly")

func _survey()->void:
	# Optional deterministic comparison against an independent Land.route call.
	var land:Valley=app.land
	var b:=Command.Fight.new(land,0,0)
	var u:=b.sample()
	var origin:Vector2=u[0].p
	var a:=Atlas.new()
	a.known=b.obstacles
	var rng:=RandomNumberGenerator.new()
	rng.seed=8429
	var moved:=0
	var refused:=0
	var start:=failures
	a.place(Vector2(0,135),1,b,land,u)
	var flag:=a.last_order
	for i in 2000:
		var p:=Vector2(rng.randf_range(-598.,598.),rng.randf_range(-598.,598.))
		var bodies:=b.obstacles()
		var q:=a.snap_to(land,p,bodies)
		if q.is_finite() and p!=q:moved+=1
		var proof:=land.route(origin,q,bodies) if q.is_finite() else PackedVector2Array()
		var old:=_plan(a)
		var msg:=a.place(p,0,b,land,u)
		var ok:=flag==a.last_order and b.order_at==flag
		if proof.is_empty() or proof[0]!=origin or proof[-1]!=q:
			refused+=1
			ok=ok and _plan(a)==old and not msg.contains("Путь до")
		else:
			ok=ok and _valid(a,origin,PackedVector2Array([q])) and msg=="Путь до %s  ·  %d м"%[Atlas.cell(q),roundi(a.left)]
		test(ok,"survey "+str(i)+" at "+str(p))
	print("SURVEY seed=",rng.seed," n=2000 snapped=",moved," incomplete=",refused," failures=",failures-start)

func run()->void:
	if "--markers-only" in OS.get_cmdline_user_args():
		await super.run()
		return
	_setup()
	_gate()
	_valley_clicks()
	_order_reply()
	_wall()
	_wreck()
	_range_respawn()
	_turn()
	_moving()
	_short_leg()
	await _controls()
	await _block_display()
	await _pointer_limit()
	if "--survey" in OS.get_cmdline_user_args():_survey()
	app.effects.free()
	app.army.free()
	ui.free()
	app.camera.free()
	app.free()
	print("ROUTES ",checks-failures,"/",checks," failures=",failures)
	quit(1 if failures else 0)
