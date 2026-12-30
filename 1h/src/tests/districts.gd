extends SceneTree
const Field=preload("res://sim/field.gd")
const Mission=preload("res://sim/mission.gd")
const Tank=preload("res://sim/unit.gd")
const Valley=Field.Valley
var failed:=0
var checks:=0

func verify(ok:bool,tag:String)->void:
	checks+=1
	if not ok:
		printerr("FAIL ",tag)
		failed+=1

func _init()->void:
	var f:=Field.new()
	print("Survey ",Field.EDGE*2.," m, ",f.pieces.size()," pieces, ",f.props.all.size()," props")
	var rng:=RandomNumberGenerator.new()
	rng.seed=5741
	for j in 500:
		var p:=Vector2(rng.randf_range(-470,470),rng.randf_range(-470,470))
		var r:=rng.randf_range(1.8,5.7)
		var expected:=true
		for ob in f.pieces:
			var q:=Field.local(p,ob)
			if q.distance_squared_to(q.clamp(-ob.foot,ob.foot))<r*r:
				expected=false
				break
		verify(expected==f.free_at(p,r),"bin "+str(p))
		var b:=Vector2(rng.randf_range(-469,469),rng.randf_range(-469,469))
		var available:=f.corridor(p,b)
		var missing:=false
		for ob in f.pieces:
			var close:=Geometry2D.get_closest_point_to_segment(ob.origin,p,b)
			if close.distance_to(ob.origin)<=ob.radius and not available.has(ob):
				missing=true
				break
		verify(not missing,"segment "+str(p))
	for k in 5:
		for mode in 4:
			var game:=Mission.new(mode,f,2387,1,0,k)
			verify(game.sector==k and game.mode==mode,"order")
			verify(game.main_goal==Valley.PLACES[k],"site")
			verify(f.free_at(game.main_goal,3.),"open capture "+str(k))
			verify(game.player.live() and game.player.drive.ready(),"crew")
			print("ZONE ",k," mode ",mode," from ",Field.flat(game.player.position)," / ",game.main_goal," roster ",game.units.size())
			inspect(game)
			game.mark_route(Vector2(321,-326),true)
			verify(game.itinerary.size()>0 and game.order_point.is_finite() and game.route_length()>20.,"marked point")
			game.mark_route(Vector2.INF)
			verify(game.itinerary.is_empty() and not game.order_point.is_finite(),"reset mark")
			for j in 72:
				game.advance(1./60.,{"gas":.65 if mode!=1 else 0.})
				game.events.clear()
			verify(game.player.position.is_finite() and game.state==0,"smoke")
			if mode==Mission.Mode.COLUMN:
				for n in 3:
					verify(game.main_goal==Valley.PLACES[game.route_ids[n]],"point in order")
					game.player.position=f.sit(game.main_goal)
					game.progress=.9998
					for t in game.units:
						if t.team==1 and t.live():
							t.position=f.sit(game.main_goal+Vector2(0,-63.-11.*t.id))
					game._objectives(.05)
					verify(game.stage==mini(n+1,2),"advance stage")
					if n<2:
						var size:=game.units.size()
						for j in [size-1,size-2]:inspect_one(game,game.units[j])
				verify(game.state==1 and game.target_count()==6,"campaign win")
			elif mode!=Mission.Mode.RANGE:
				game.clock=91.
				game._objectives(.05)
				verify(game.stage==1 and game.target_count()>=5,"wave")
				for j in range(5,game.units.size()):inspect_one(game,game.units[j])
	for x in Valley.BRIDGES:
		verify(not Field.wet(Vector2(x,303)) and f.surface(x,303.)>1.,"dry span")
		for i in range(276,328,2):verify(f.free_at(Vector2(x,i),3.7),"span "+str(x)+" "+str(i))
	f.block_wreck(Vector2(0,0))
	verify(not f.free_at(Vector2(0.,0.),2.1),"obstructing wreck")
	verify(f.nav.is_point_solid(Vector2i(0,0)),"wreck on chart")
	var bypass:=f.route(Vector2(0.,72.),Vector2(0.,-47.))
	verify(bypass.size()>=22,"bypass exists")
	for point in bypass:verify(point.length()>4.3,"bypass hull")
	f.clear_battle()
	verify(f.free_at(Vector2.ZERO,2.1) and not f.nav.is_point_solid(Vector2i.ZERO),"wreck reset")
	var bridge:=drive(f,0.)
	var ford:=drive(f,78.)
	print("bridge and ford ",bridge," ",ford)
	verify(bridge.x>ford.x+.55,"water drag")
	verify(bridge.y==0. and ford.y>0.,"river contact")
	verify(bridge.z<279. and ford.z<Valley.river(78.)-24.,"river pass")
	for pt in [Vector2(-428,-391),Vector2(452,-419),Vector2(447,429),Vector2(-409,376)]:
		var old:=f.surface(pt.x,pt.y)
		f.crater(f.sit(pt),2.4,.37)
		verify(f.surface(pt.x,pt.y)<old-.28,"crater "+str(pt))
	f.clear_battle()
	verify(f.cells.is_empty() and f.soil.is_empty(),"reset")
	print("DISTRICTS ",checks-failed,"/",checks)
	quit(1 if failed else 0)

func inspect(g:Mission)->void:
	for t in g.units:inspect_one(g,t)

func inspect_one(g:Mission,t:Tank)->void:
	var p:=Field.flat(t.position)
	var label:=" zone %s mode %s #%s %s"%[g.sector,g.mode,t.id,p]
	verify(g.field.free_at(p,2.41),"spawn"+label)
	verify(g.field.route(p,g.main_goal).size()>0,"route"+label)
	verify(not Field.wet(p),"dry"+label)
	for other in g.units:
		if t.id==other.id:continue
		verify(p.distance_to(Field.flat(other.position))>4.37,"spacing"+label)

func drive(f:Field,x:float)->Vector3:
	var z:=Valley.river(x)
	var tank:=Tank.new(0,0,Vector2(x,z+21.),0.)
	tank.settle(.016,f,Field.flat(tank.position))
	var wet:=0.
	var mid:=0.
	for i in 780:
		tank.travel(1./60.,f,[tank],1.,0.,false)
		if tank.in_water:wet+=1.
		if tank.position.z>z-2.:mid=absf(tank.drive.speed)
		if tank.position.z<z-29.:break
	return Vector3(mid,wet,tank.position.z)
