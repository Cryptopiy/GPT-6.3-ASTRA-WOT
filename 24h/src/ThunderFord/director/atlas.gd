extends RefCounted
const Ops=preload("res://director/operation.gd")
const RANGE:=[1200.,675.,375.,215.]
const ABC:="АБВГДЕЖЗИКЛМ"
const MEMORY_SECONDS:=5.
enum Mark { NONE, PLAYER, ALLY, ENEMY, MEMORY, WRECK, GOAL, STOP, ORDER }
enum _Plan { REBUILD, EDIT, MOVE }
var needed:=false
var map:Texture2D
var drag_at:=Vector2.INF
var down:=Vector2.ZERO
var dragging:=false
var intention:=0
var zoom:=0
var focus:=Vector2.ZERO
var stops:=PackedVector2Array()
var path:=PackedVector2Array()
var left:=0.
var marker:=Vector2.INF
var unsafe:=false
var next_plan:=-1.
var version:=-1
var last_count:=-1
var _planned_from:=Vector2.INF
var _planned_bodies:=PackedVector2Array()
var known:Callable
var to_go:=0.
var order_tip:=0.
var last_order:=Vector2.INF
var labels:=true

func setup(land)->void:
	var atlas:Image=land.atlas()
	if atlas==null or atlas.is_empty():return
	if not atlas.has_mipmaps():atlas.generate_mipmaps()
	map=ImageTexture.create_from_image(atlas)

func reset()->void:
	focus=Vector2.ZERO
	zoom=0
	dragging=false
	clear(null)
	to_go=0.

func start()->void:
	zoom=0
	focus=Vector2.ZERO
	drag_at=Vector2.INF
	dragging=false

func span()->float:return RANGE[zoom]
func center(p:Vector2)->void:
	var edge:=Vector2.ONE*(600.-.5*span())
	focus=p.clamp(-edge,edge)

func map_to_world(rect:Rect2,point:Vector2)->Vector2:
	return focus+(point-rect.get_center())*span()/rect.size.x

func project(rect:Rect2,p:Vector2)->Vector2:
	return rect.get_center()+(p-focus)*rect.size.x/span()

func nudge(delta:Vector2,rect:Rect2)->void:
	center(focus-delta*span()/rect.size.x)

func enlarge(step:int,rect:Rect2,pointer:Vector2)->void:
	var q:=map_to_world(rect,pointer)
	zoom=clampi(zoom+step,0,RANGE.size()-1)
	center(q-(pointer-rect.get_center())*span()/rect.size.x)

func move(p:Vector2,area:Rect2)->void:
	if not drag_at.is_finite():return
	if p.distance_squared_to(down)>19.:dragging=true
	if dragging:
		nudge(p-drag_at,area)
		drag_at=p

func begin(p:Vector2,mode:int)->void:
	drag_at=p
	down=p
	intention=mode
	dragging=false

func lift(p:Vector2,area:Rect2,battle,land,units:Array)->String:
	if not drag_at.is_finite():return ""
	move(p,area)
	drag_at=Vector2.INF
	if dragging or not area.has_point(p):return ""
	# A pair of float32 screen projections can add a fraction of a millimetre
	# to exactly 5 m. Only pointer input needs this rounding allowance.
	return _place(map_to_world(area,p),intention,battle,land,units,.0005)

static func cell(v:Vector2)->String:
	var grid:=Vector2i(((v+Vector2.ONE*600.)/100.).floor())
	return ABC[clampi(grid.x,0,11)]+str(clampi(grid.y+1,1,12))

static func available(vehicles:Array)->bool:
	for v in vehicles:
		if v.team==0 and v.id>0 and v.live and v.get("active",true):return true
	return false

static func contact(s:Dictionary,brief:bool,battle)->int:
	# Decide visibility before projection, picking or reserving label space.
	# A previously spotted enemy may be lost behind cover. Even its death
	# is private until the team identifies the wreck.
	if not s.active:return Mark.NONE
	if s.id==0:return Mark.PLAYER
	if s.team==0:return Mark.ALLY if s.live else Mark.WRECK
	if brief:return Mark.NONE
	if s.seen:return Mark.ENEMY if s.live else Mark.WRECK
	if s.age<0. or not s.last_seen.is_finite():return Mark.NONE
	if not s.live:
		if s.get("wreck_known",false):return Mark.WRECK
		# Vehicle.snapshot omits wreck_known. Use the same confirmation
		# as Battle.obstacles, without consulting the vehicle's position.
		if battle and "vehicles" in battle and s.id>=0 and s.id<battle.vehicles.size():
			var vehicle=battle.vehicles[s.id]
			if vehicle and not vehicle.live and vehicle.get("wreck_known"):return Mark.WRECK
	return Mark.MEMORY if s.age<=MEMORY_SECONDS else Mark.NONE

static func contact_point(s:Dictionary,kind:int)->Vector2:
	if kind==Mark.NONE:return Vector2.INF
	if kind==Mark.MEMORY or (kind==Mark.WRECK and s.team!=0 and not s.seen):
		return s.last_seen
	return s.p

func wrecks(units:Array)->PackedVector2Array:
	if known.is_valid():return known.call()
	var out:=PackedVector2Array()
	for s in units:
		if s.live or not s.get("active",true):continue
		if s.get("team",0)==0 or s.get("seen",false):
			out.append(Ops.xz(s.pose.origin))
		elif s.get("wreck_known",false) and s.get("last_seen",Vector2.INF).is_finite():
			out.append(s.last_seen)
	return out

func snap_to(land,p:Vector2,walls:PackedVector2Array)->Vector2:
	for band in range(0,11):
		var n:=maxi(1,band*6)
		for i in n:
			var test:=p+Vector2.from_angle(TAU*i/n)*(2.*band)
			if maxf(absf(test.x),absf(test.y))>596. or not land.is_free(test,2.6):continue
			var valid:=true
			for r in walls:
				if test.distance_squared_to(r)<24.:
					valid=false
					break
			if valid:return test
	return Vector2.INF

func place(dest:Vector2,mode:int,battle,land,units:Array)->String:
	return _place(dest,mode,battle,land,units,0.)

func _place(dest:Vector2,mode:int,battle,land,units:Array,rounding:float)->String:
	if mode==1 and not available(units):return "Союзник недоступен"
	if mode==2 and stops.size()>=4:return "В маршруте уже четыре точки"
	var bodies:=wrecks(units)
	var safe:=snap_to(land,dest,bodies)
	if not safe.is_finite():return "Место непроходимо"
	if mode==1:
		# Battle.order returns void and may ignore the request. Read back the
		# accepted destination before changing either the flag or its timer.
		if "result" in battle and battle.result!=0:return "Приказ не принят"
		var reports:bool="order_at" in battle
		var prior:Vector2=battle.order_at if reports else last_order
		battle.order(safe)
		var accepted:Vector2=battle.order_at if reports else safe
		if not accepted.is_finite() or (accepted==prior and accepted!=safe):return "Приказ не принят"
		last_order=accepted
		order_tip=3.5
		return "Союзник направлен в "+cell(last_order)
	if mode==2 and not stops.is_empty() and stops[-1].distance_to(safe)<=5.+rounding:
		return "Слишком близко  ·  последняя точка в "+cell(stops[-1])
	var goals:=stops.duplicate() if mode==2 else PackedVector2Array()
	goals.append(safe)
	if not _plan(land,units[0],goals,bodies,_Plan.EDIT):return "Проезд не найден"
	return _route_text()

func _route_text()->String:
	if unsafe:return "Нет проезда  ·  точки сохранены"
	return "Путь до %s  ·  %d м"%[cell(stops[-1]),roundi(left)]

func clear(battle)->void:
	stops.clear()
	path.clear()
	marker=Vector2.INF
	last_order=Vector2.INF
	left=0.
	order_tip=0.
	drag_at=Vector2.INF
	unsafe=false
	last_count=-1
	next_plan=-1.
	version=-1
	_planned_from=Vector2.INF
	_planned_bodies.clear()
	if battle:battle.order(Vector2.INF)

func rebuild(land,units:Array)->void:
	_plan(land,units[0],stops,wrecks(units))

func _plan(land,player:Dictionary,goals:PackedVector2Array,bodies:PackedVector2Array,reason:=_Plan.REBUILD)->bool:
	var p:=Ops.xz(player.pose.origin)
	# Append to the current, already trimmed line only on the same terrain.
	# Keep its scheduled refresh if the player has moved since the last search.
	var extend:bool=(reason==_Plan.EDIT and goals.size()>1 and not path.is_empty()
		and path[0]==p and version==land.rev and bodies==_planned_bodies)
	var line:=path.duplicate() if extend else PackedVector2Array()
	if not extend and not goals.is_empty():line.append(p)
	for i in range(stops.size() if extend else 0,goals.size()):
		var start:=line[-1]
		var end:=goals[i]
		var segment:PackedVector2Array=land.route(start,end,bodies)
		# Land may return a partial A* path. Never draw the missing leg.
		# A refused edit leaves the entire live plan alone. On a world change
		# retain the stops for recovery, but no misleading prefix or distance.
		if segment.is_empty() or segment[0]!=start or segment[-1]!=end:
			if reason==_Plan.EDIT:return false
			line.clear()
			break
		for v in segment:
			if v.distance_to(start)<1.25 or end.distance_to(v)<1.25:continue
			line.append(v)
		line.append(end)
		# Only the first leg changes when just the player moves. All later
		# legs still join the same stops on the same obstacle snapshot.
		if reason==_Plan.MOVE and i==0 and goals.size()>1 and not path.is_empty():
			var first:=path.find(end,1)
			if first>0:
				line.append_array(path.slice(first+1))
				break
	stops=goals
	marker=stops[0] if not stops.is_empty() else Vector2.INF
	path=line
	unsafe=not stops.is_empty() and path.is_empty()
	if not extend:
		version=land.rev
		last_count=bodies.size()
		_planned_from=p
		_planned_bodies=bodies.duplicate()
		next_plan=1.4
	measure(player)
	return true

func measure(s:Dictionary)->void:
	left=0.
	if path.is_empty():return
	path[0]=Ops.xz(s.pose.origin)
	for j in range(1,path.size()):left+=path[j].distance_to(path[j-1])

func step(dt:float,land,units:Array,orders:Vector2)->String:
	last_order=orders if orders.is_finite() and available(units) else Vector2.INF
	order_tip=maxf(.0,order_tip-dt) if last_order.is_finite() else 0.
	if stops.is_empty():return ""
	var p:=Ops.xz(units[0].pose.origin)
	if p.distance_squared_to(stops[0])<=100.:
		stops.remove_at(0)
		rebuild(land,units)
		if unsafe:return _route_text()
		return "Маршрут завершён" if stops.is_empty() else "Дальше  ·  "+cell(marker)
	next_plan-=dt
	var bodies:=wrecks(units)
	# A new hull or changed cover is urgent. Check motion at the normal
	# planning interval, without rerunning identical searches at rest.
	if land.rev!=version or last_count!=bodies.size() or next_plan<=.0:
		var same_world:bool=land.rev==version and bodies==_planned_bodies
		if same_world and p==_planned_from:next_plan=1.4
		else:
			var blocked:=unsafe
			_plan(land,units[0],stops,bodies,_Plan.MOVE if same_world else _Plan.REBUILD)
			if unsafe!=blocked:return _route_text()
	if path.is_empty() or path[0]==p:return ""
	# A nearby corner may be the only way around a wall. Wait until we
	# reach its outgoing side before trimming it from the displayed line.
	if path.size()>2 and p.distance_squared_to(path[1])<23. and (p-path[1]).dot(path[2]-path[1])>=0.:
		path.remove_at(1)
		_planned_from=Vector2.INF # Even returning to the old origin now needs a fresh leg.
	measure(units[0])
	return ""
