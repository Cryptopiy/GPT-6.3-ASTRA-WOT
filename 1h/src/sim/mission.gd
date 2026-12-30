extends RefCounted
const Field=preload("res://sim/field.gd")
const Systems=preload("res://sim/systems.gd")
const Tank=preload("res://sim/unit.gd")
const Gun=preload("res://sim/gunnery.gd")
enum Mode { ADVANCE, GUARD, RANGE, COLUMN }
const Valley=Field.Valley
enum Result { PLAY, WON, LOST }
const LABELS:=["Захват точки","Удержать рубеж","Учебная стрельба","Марш-бросок"]
const TEAMS:=["СВОИ","ПРОТИВНИК"]
var field
var mode:int
var state:=Result.PLAY
var units:Array[Tank]=[]
var player:Tank
var shells:Array[Dictionary]=[]
var clouds:Array[Dictionary]=[]
var events:Array[Dictionary]=[]
var clock:=0.0
var stage:=0
var progress:=0.0
var enemy_inside:=false
var inside:=false
var check_sight:=0.0
var grenades:=3
var smoke_timer:=0.0
var kills:=0
var hits:=0
var shots:=0
var breaches:=0
var next_order:=0.0
var reason:=""
var normal_seed:=2387
var rng:=RandomNumberGenerator.new()
var difficulty:=1
var vehicle:=0
var main_goal:=Field.POINT
var sector:=0
var route_ids:Array=[]
var order_point:=Vector2.INF
var own_marker:=Vector2.INF
var itinerary:=PackedVector2Array()
var next_itinerary:=0.
var route_generation:=-1
const ROUTES:=[[0,1,2],[1,0,4],[2,0,3],[3,0,2],[4,0,1]]
const STARTS:=[Vector2(5,161),Vector2(2,-160),Vector2(302,146),Vector2(-300,151),Vector2(-2,402)]
const DEFENDERS:=[
	[Vector2(1,25),Vector2(-55,-9),Vector2(52,-6)],
	[Vector2(0,-241),Vector2(-78,-277),Vector2(59,-290)],
	[Vector2(306,33),Vector2(236,-31),Vector2(359,-7)],
	[Vector2(-301,40),Vector2(-349,-9),Vector2(-236,0)],
	[Vector2(4,284),Vector2(-73,261),Vector2(75,271)]
]
var last_hit:Dictionary={}
var last_hurt:Dictionary={}
# Records only direct hits on this vehicle, in hull coordinates.
var hits_taken:Array[Dictionary]=[]
var wave_time:=0.0
var next_shell_id:=0

func _init(which:=0,world=null,seed_value:=2387,challenge:=1,choice:=0,district:=0,checkpoint:=0)->void:
	normal_seed=seed_value
	difficulty=clampi(challenge,0,2)
	vehicle=clampi(choice,0,1)
	mode=which
	rng.seed=seed_value
	field=world if world!=null else Field.new()
	field.clear_battle()
	sector=clampi(district,0,Valley.PLACES.size()-1)
	main_goal=Valley.PLACES[sector]
	route_ids=ROUTES[sector].duplicate()
	if mode==Mode.COLUMN:
		stage=clampi(checkpoint,0,2)
		sector=route_ids[stage]
		main_goal=Valley.PLACES[sector]
	if mode==Mode.COLUMN or sector!=0:
		_deploy()
		if mode!=Mode.RANGE:_recon()
		return
	match mode:
		Mode.ADVANCE:
			player=_add(0,Field.road(161),161,0.0,main_goal)
			_add(0,-17,171,-0.05,Vector2(-11,15))
			_add(1,3,30,PI,Vector2(7,25))
			_add(1,-81,16,PI-0.35,Vector2(-58,-9))
			_add(1,76,-4,PI+0.3,Vector2(45,-6))
		Mode.GUARD:
			player=_add(0,0,0,0.0,main_goal)
			_add(0,13,-10,0,Vector2(15,-8))
			_add(1,-1,-157,PI,Vector2(-4,-12))
			_add(1,-91,-130,PI,Vector2(-8,-5))
			_add(1,89,-142,PI,Vector2(8,-9))
		Mode.RANGE:
			player=_add(0,Field.road(161),161,0,main_goal)
			_add(1,2,94,-PI*0.5,main_goal)
			_add(1,30,58,-PI*0.25,main_goal)
			_add(1,-36,52,0.68,main_goal)
			_add(1,-78,113,0.0,main_goal)
			_add(1,0,-28,PI,main_goal)
			for u in units:
				if u.id:
					u.inactive=true
					u.gear.bottles=0
					u.reveal=10000.0
					u.last_position=u.position
	if mode!=Mode.RANGE:_recon()

func area_name()->String:
	return Valley.NAMES[sector]

func flag()->String:
	return ["А","Б","В"][clampi(stage,0,2)] if mode==Mode.COLUMN else "А"

func _site(point:Vector2)->Vector2:
	var nearest:=Vector2.INF
	var best:=INF
	for step in 8:
		for j in maxi(1,step*6):
			var p:=point+Vector2.from_angle(float(j)*TAU/maxi(1,step*6))*(step*4.7)
			if absf(p.x)>Field.EDGE-7. or absf(p.y)>Field.EDGE-7. or not field.free_at(p,3.65) or Field.wet(p):continue
			var clear:=true
			for unit in units:
				if Field.flat(unit.position).distance_squared_to(p)<58.:
					clear=false
					break
			if not clear:continue
			var cost:=p.distance_to(point)+maxf(0.,1.-field.surface_normal(p.x,p.y,2.4).y)*22.
			if cost<best:
				best=cost
				nearest=p
		if nearest.is_finite():return nearest
	return Vector2(field.nav_node(point))*Field.GRID

func _place(team:int,point:Vector2,order:Vector2,look:Vector2)->Tank:
	var p:=_site(point)
	var d:=look-p
	return _add(team,p.x,p.y,atan2(-d.x,-d.y) if d.length_squared()>.01 else 0.,order)

func _deploy()->void:
	var start:Vector2=STARTS[sector]
	if mode==Mode.COLUMN and stage>0:start=Valley.PLACES[route_ids[stage-1]]
	if mode==Mode.GUARD:
		player=_place(0,main_goal+Vector2(0,6),main_goal,main_goal-Vector2(0,151))
		_place(0,main_goal+Vector2(13,-4),main_goal+Vector2(10,-6),main_goal+Vector2(0,-86))
		for delta in [Vector2(0,-151),Vector2(-91,-124),Vector2(89,-128)]:
			_place(1,main_goal+delta,main_goal+Vector2(signf(delta.x)*8.,-3),main_goal)
		return
	player=_place(0,start,main_goal,main_goal)
	if mode==Mode.RANGE:
		for j in 5:
			var offset:Vector2=[Vector2(-2,78),Vector2(-29,92),Vector2(27,47),Vector2(-54,-12),Vector2(4,-58)][j]
			var direction:=Vector2.from_angle(.42+j*.68)
			var t:=_place(1,main_goal+offset,main_goal,main_goal+offset+direction*51.)
			t.inactive=true
			t.gear.bottles=0
			t.reveal=10000.
			t.last_position=t.position
		return
	_place(0,start+Vector2(-15,9),main_goal+Vector2(-9,4),main_goal)
	if mode==Mode.COLUMN:
		_column_guards()
		return
	for j in 3:
		var d:Vector2=DEFENDERS[sector][j]
		_place(1,d,main_goal+(d-main_goal)*.66,start)

func _column_guards()->void:
	var from:=Field.flat(player.position)
	var along:Vector2=(from-main_goal).normalized()
	var side:=Vector2(-along.y,along.x)
	for k in [-1.,1.]:
		var dest:Vector2=main_goal+side*k*12.+along*4.
		var sentry:=_place(1,main_goal+side*k*(41.+6.*stage)+along*(24. if k<0 else -14.),dest,from)
		# Local defenders face their own approach. A fresh pair enters on each objective.
		sentry.drive.loading+=1.25
		if k<0:
			sentry.body_type=0
			sentry.frontal=.85
			sentry.power*=.91
		sentry.cooldown=3.2
	for u in units:
		if u.team==0:u.mission_goal=main_goal+side*10.

func _checkpoint()->void:
	if stage>=2:
		progress=1.
		_finish(Result.WON,"Все три рубежа заняты")
		return
	# Crews that survive a lost position withdraw towards the edge of their sector.
	for t in units:
		if t.team==0 or t.withdrawing or not t.live():continue
		t.withdrawing=true
		t.focus=-1
		t.sight=false
		var loc:=Field.flat(t.position)
		var away:Vector2=(loc-main_goal).normalized()
		var retreat:Vector2=(loc+away*144.).clamp(-Vector2.ONE*451.,Vector2.ONE*451.)
		t.mission_goal=Vector2(field.nav_node(retreat))*Field.GRID
		t.plan_in=0.
	stage+=1
	sector=route_ids[stage]
	main_goal=Valley.PLACES[sector]
	progress=0.
	inside=false
	enemy_inside=false
	order_point=Vector2.INF
	grenades=mini(3,grenades+1)
	player.gear.bottles=mini(2,player.gear.bottles+1)
	player.drive.rounds[0]=mini(28,player.drive.rounds[0]+6)
	player.drive.rounds[1]=mini(12,player.drive.rounds[1]+2)
	_column_guards()
	events.append({"type":"wave","text":"Припасы получены  /  "+flag()+"  ·  "+area_name()})

func mark_route(p:Vector2,for_wing:=false)->void:
	if not p.is_finite():
		own_marker=Vector2.INF
		order_point=Vector2.INF
		itinerary.clear()
		return
	var cap:=Vector2.ONE*(Field.EDGE-4.)
	p=p.clamp(-cap,cap)
	if not field.free_at(p,3.75):p=Vector2(field.nav_node(p))*Field.GRID
	own_marker=p
	if for_wing:order_point=p
	resurvey()

func resurvey()->void:
	next_itinerary=clock+1.15
	route_generation=field.obstacles_revision+field.wrecks.size()
	if not own_marker.is_finite():return
	itinerary=field.route(Field.flat(player.position),own_marker)
	if itinerary.size()>0:
		itinerary[0]=Field.flat(player.position)
		itinerary.append(own_marker)

func route_length()->float:
	if not own_marker.is_finite():return 0.
	if itinerary.is_empty():return Field.flat(player.position).distance_to(own_marker)
	var total:=0.
	var p:=Field.flat(player.position)
	for j in range(1,itinerary.size()):
		total+=p.distance_to(itinerary[j])
		p=itinerary[j]
	return total

func _add(team:int,x:float,z:float,yaw:float,dest:Vector2)->Tank:
	var t:=Tank.new(units.size(),team,Vector2(x,z),yaw)
	t.mission_goal=dest
	if t.id==0:
		t.configure_crew(vehicle)
		t.drive.endless=mode==Mode.RANGE
	if team==1:
		if difficulty==0:
			t.drive.reload_time*=1.3
			t.power*=0.95
			t.gear.fire_delay=4.6
		if difficulty==2:
			t.power*=1.07
			t.drive.reload_time*=0.78
			t.drive.spin_speed*=1.1
	if t.id>0:
		t.drive.endless=true
		t.gear.bottles=1
	t.settle(.016,field,Field.flat(t.position))
	t.update_pose()
	units.append(t)
	return t

func enemy_count()->int:
	var total:=0
	for t in units:
		if t.team==1 and t.live() and not t.withdrawing:total+=1
	return total

func target_count()->int:
	var result:=0
	for t in units:
		if t.team==1:result+=1
	return result

func _visible(a:Vector3,b:Vector3)->bool:
	for c in clouds:
		var p:=Geometry3D.get_closest_point_to_segment(c.center,a,b)
		if p.distance_to(c.center)<c.size:return false
	return field.trace(a,b).is_empty()

func _recon()->void:
	for t in units:
		if t.team!=1 or not t.live():continue
		for scout in units:
			if scout.team==0 and scout.live() and scout.position.distance_to(t.position)<(265. if scout.gear.seats[Systems.COMMANDER]>=0 else 124.) and _visible(scout.bore.origin,t.bore.origin):
				t.reveal=maxf(t.reveal,0.66)
				t.last_position=t.position
				break

func _spot(t:Tank)->void:
	t.detect=rng.randf_range(0.19,0.42)
	var chosen:=-1
	var best:=235.0 if t.team else 198.0
	if t.gear.seats[Systems.COMMANDER]<0:best*=.67
	for other in units:
		if not other.live() or other.team==t.team or other.withdrawing:continue
		var d:=t.position.distance_to(other.position)
		if t.focus==other.id:d*=0.8
		if d<best and _visible(t.bore.origin,other.bore.origin):
			chosen=other.id
			best=d
	t.sight=chosen>=0
	if chosen<0:
		if t.spot_memory<=0.0:t.focus=-1
		return
	if t.focus!=chosen:
		t.aim_time=0.0
		t.error=Vector2(rng.randf_range(-1,1),0.6)
		t.cooldown=maxf(t.cooldown,rng.randf_range(1.9,3.0))
		if mode==Mode.COLUMN and t.team==1:t.cooldown+=1.85 if difficulty<2 else .74
	t.focus=chosen
	t.last_known=units[chosen].bore.origin
	t.spot_memory=3.2

func _ai(t:Tank,dt:float)->void:
	t.detect-=dt
	t.spot_memory-=dt
	t.cooldown-=dt
	t.hold-=dt
	t.plan_in-=dt
	t.reverse_for-=dt
	if t.withdrawing:
		var escape:=_navigate(t,dt,t.mission_goal,false)
		t.travel(dt,field,units,escape.x,escape.y,false)
		t.orient(dt,t.drive.yaw,0.)
		return
	if t.detect<=0.0:_spot(t)
	if t.focus>=0 and (not units[t.focus].live() or units[t.focus].withdrawing):
		t.focus=-1
		t.sight=false
	var target:Tank=units[t.focus] if t.focus>=0 else null
	var delta:=t.last_known-t.bore.origin
	var distance:=delta.length()
	var nav_goal:=t.mission_goal
	var chase:=false
	if mode==Mode.ADVANCE and t.team==1 and t.id<=4:
		if clock<5.0:nav_goal=Field.flat(t.position)
		if clock>24.0 or Field.flat(player.position).distance_to(main_goal)<63:nav_goal=main_goal + Vector2((t.id%3-1)*12,5)
	if t.team==0 and mode==Mode.ADVANCE and sector==0:
		var player_p:=Field.flat(player.position)
		nav_goal=Vector2(clampf(player_p.x-13,-77,47),maxf(player_p.y-12,-2))
		if player_p.y<19:nav_goal=Vector2(-12,-6)
	if t.team==0 and order_point.is_finite():nav_goal=order_point
	if mode==Mode.COLUMN and t.team==1 and (clock<4. or Field.flat(player.position).distance_to(main_goal)>91.):nav_goal=Field.flat(t.position)
	if t.sight and target:
		t.aim_time+=dt
		var future:=target.drive.forward()*target.drive.speed*distance/Gun.SHELL_SPEED*0.65
		var aim:=target.position+Vector3(0,1.4,0)+future
		var spread:float=[0.019,0.0105,0.006][difficulty] if t.team else 0.011
		var error_scale:=maxf(distance,30.0)*spread
		aim+=Vector3(t.error.x*error_scale,t.error.y*error_scale,0)
		delta=aim-t.bore.origin
		distance=delta.length()
		t.last_known=aim
		chase=distance>154.0 or (mode==Mode.GUARD and t.team==1 and (t.drive.loading>1.5 or distance>104.0 or Field.flat(t.position).distance_to(main_goal)>38.0 and t.aim_time>4.5))
	else:
		t.aim_time=0.0
	var hold:bool=t.sight and not chase and (t.drive.loading<1.7 or distance<48.0)
	if t.team==0 and order_point.is_finite() and t.drive.loading>.32:hold=false
	var movement:=_navigate(t,dt,nav_goal,hold)
	t.travel(dt,field,units,movement.x,movement.y,hold)
	var yaw:=t.drive.yaw
	var elevation:=0.0
	if t.focus>=0:
		var solution:=Gun.solve(delta,t.drive.velocity,t.drive.ammo)
		yaw=solution.yaw
		elevation=solution.pitch
	t.orient(dt,yaw,elevation)
	if not t.sight or not t.drive.ready() or not target or t.cooldown>0 or t.aim_time<1.15:return
	if absf(angle_difference(t.drive.turret,yaw))>0.033 or absf(t.drive.elevation-elevation)>0.03:return
	if not _visible(t.bore.origin,t.last_known):
		t.error=Vector2.ZERO
		t.last_known=target.bore.origin
		t.cooldown=0.28
		return
	# A friendly crossing the muzzle takes precedence over a fire order.
	for mate in units:
		if t.team!=mate.team or mate==t or not mate.live():continue
		var nearest:=Geometry3D.get_closest_point_to_segment(mate.pivot,t.bore.origin,t.last_known)
		if nearest.distance_to(mate.pivot)<2.2:return
	shoot(t)
	t.aim_time=0.0
	t.error=Vector2(rng.randf_range(-1.5,1.5),rng.randf_range(-0.83,1.24))
	t.cooldown=0.45

func _navigate(t:Tank,dt:float,goal:Vector2,hold:bool)->Vector2:
	var pos:=Field.flat(t.position)
	if hold or pos.distance_to(goal)<4.3:
		t.stuck=0.0
		return Vector2.ZERO
	if t.reverse_for>0.0:return Vector2(-0.9,-0.3 if t.id%2 else 0.3)
	if t.plan_in<0 or t.goal.distance_to(goal)>10 or t.navigation.is_empty():
		t.goal=goal
		t.navigation=field.route(pos,goal)
		t.node_index=mini(1,t.navigation.size()-1)
		t.plan_in=1.7+rng.randf_range(-0.1,0.25)
	if t.navigation.is_empty():return Vector2.ZERO
	while t.node_index<t.navigation.size()-1 and t.navigation[t.node_index].distance_to(pos)<4.0:
		t.node_index+=1
	var d:=t.navigation[t.node_index]-pos
	if d.length()<2:return Vector2.ZERO
	var turn:=angle_difference(t.drive.yaw,atan2(-d.x,-d.y))
	var gas:=clampf(1-absf(turn)*0.88,0,0.92)
	if d.length()<9 and t.node_index==t.navigation.size()-1:gas*=0.55
	if absf(t.drive.speed)<0.5 and gas>0.3:t.stuck+=dt
	else:t.stuck=0.0
	if t.stuck>1.5:
		t.reverse_for=1.2
		t.plan_in=0.0
		t.stuck=0.0
	return Vector2(gas,clampf(turn*2.9,-1.0,1.0))

func spawn_smoke()->void:
	if grenades==0 or smoke_timer>0.0 or state!=Result.PLAY:return
	grenades-=1
	smoke_timer=18.0
	for i in [-1,0,1]:
		var p:Vector3=player.position+player.drive.forward()*7.2+player.deck.basis.x*(i*5.2)
		p.y=field.surface(p.x,p.z)+2.6
		clouds.append({"center":p,"size":1.0,"timer":10.75})
	events.append({"type":"smoke","p":player.position})

func shoot(t:Tank)->void:
	var d:=t.drive
	var kind:int=d.ammo
	if not t.live() or not d.fire():return
	next_shell_id+=1
	if t==player:shots+=1
	var pos:=t.bore.origin
	var velocity:Vector3=d.barrel()*float(Gun.VELOCITIES[kind])+d.velocity
	shells.append({"id":next_shell_id,"who":t.id,"p":pos,"start":pos,"v":velocity,"age":0.0,"ammo":kind,"bounced":false,"scale":1.,"counted":false})
	events.append({"type":"fire","who":t.id,"p":t.muzzle,"dir":d.barrel(),"ammo":kind})
	if not d.endless and d.rounds[kind]==0:d.switch_round(1-kind)

func _sweep(a:Vector3,b:Vector3,owner:int)->Dictionary:
	var hit:Dictionary=field.trace(a,b,true)
	var radius:=a.distance_to(b)*.5+5.47
	var mid:=(a+b)*.5
	for t in units:
		if t.id==owner or t.pivot.distance_squared_to(mid)>radius*radius:continue
		var box:=Gun.target_hit(a,b,t.deck,t.turret,t.bore)
		if box.is_empty() or box.t>=hit.get("t",Gun.MISS):continue
		hit=box
		hit.target=t.id
	return hit

func _shock(point:Vector3,who:Tank,hit_id:int)->void:
	# The small HE area is for exposed running gear, never a whole-vehicle damage pool.
	for vehicle in units:
		if not vehicle.live() or vehicle.team==who.team or vehicle.id==hit_id:continue
		if point.distance_squared_to(vehicle.position)>49.:continue
		var local:Vector3=vehicle.deck.affine_inverse()*point
		var shoe:=Vector3(-1.34 if local.x<0 else 1.34,.48,clampf(local.z,-2.45,2.45))
		if local.distance_squared_to(shoe)>7.29:continue
		var foot:Vector3=vehicle.deck*shoe
		if not field.trace(point+Vector3.UP*.16,foot).is_empty():continue
		var side:=Systems.LEFT if shoe.x<0 else Systems.RIGHT
		if vehicle.gear.fail(side):
			vehicle.gear.bind(vehicle.drive)
			events.append({"type":"blast_track","p":foot,"victim":vehicle.id,"who":who.id,"part":side})
			if vehicle==player:last_hurt={"time":clock,"from":who.position,"critical":true}

func _impact(hit:Dictionary,shell:Dictionary)->bool:
	var t:Tank=units[shell.who]
	var is_he:bool=shell.ammo==Gun.Round.HE
	var dir:Vector3=shell.v.normalized()
	var sideways:=Field.flat(dir)
	var e:Dictionary={"type":"impact","who":t.id,"p":hit.point,"zone":hit.zone,"normal":hit.normal,"victim":-1,"kill":false,"critical":false,"detonate":false,"ammo":shell.ammo,"ricochet":false}
	var keep:=false
	var p:Vector3=hit.point
	if hit.has("target"):
		var victim:Tank=units[hit.target]
		e.victim=victim.id
		if victim.team!=t.team and victim.live():
			var effect:=Gun.resolve(hit,shell.v,shell.start.distance_to(hit.point),t.power*shell.scale,victim.frontal,shell.ammo)
			var report:=victim.receive(hit,effect,t.id)
			if is_he and report.outcome==Gun.Outcome.DEFLECT:
				# A burst beside a track can strip a link even with intact armour.
				var q:Vector3=report.start
				if absf(q.x)>1.04 and q.y<1.53 and hit.zone==Gun.Zone.HULL:
					var side:=Systems.LEFT if q.x<0 else Systems.RIGHT
					if victim.gear.fail(side):
						report.affected.append(side)
						report.spots.append(q)
						victim.gear.bind(victim.drive)
			e.outcome=effect.outcome
			e.critical=not report.affected.is_empty() or report.ignition
			e.kill=not victim.live()
			if e.kill:field.block_wreck(Field.flat(victim.position))
			e.detonate=report.loss==Systems.Loss.AMMO
			e.report=report
			e.time=clock
			e.from=t.position
			if t==player:
				if not shell.counted:
					hits+=1
					shell.counted=true
				if e.kill:kills+=1
				if e.outcome==Gun.Outcome.THROUGH:breaches+=1
				last_hit=e
				victim.reveal=maxf(victim.reveal,2.3)
			if victim==player:
				last_hurt=e
				hits_taken.push_front({"report":report.duplicate(true),"time":clock,"elevation":victim.drive.elevation,"ammo":shell.ammo})
				if hits_taken.size()>6:hits_taken.pop_back()
				t.reveal=maxf(t.reveal,1.7)
			if effect.outcome==Gun.Outcome.GLANCE and not shell.bounced:
				shell.bounced=true
				shell.v=(shell.v as Vector3).bounce(hit.normal)*.53
				shell.p=hit.point+hit.normal*.118
				shell.scale=.31
				e.ricochet=true
				keep=true
	if hit.has("prop"):
		var item:Dictionary=field.props.all[hit.prop]
		field.props.smash(hit.prop,sideways)
		e.material=item.kind
		if not is_he and item.kind in ["pole","pane","sign","fence","gate","fruit"]:
			shell.p=p+dir*(.59 if item.kind!="pane" else .045)
			shell.v*=.91
			shell.scale*=.86
			keep=true
	if hit.has("obstacle"):
		var ob:Dictionary=hit.obstacle
		if ob.kind in ["wall","crate"]:field.breach(ob,p,is_he)
		e.material=ob.kind
	if is_he or e.detonate:
		field.props.blast(p,8.75 if is_he else 6.,sideways)
		if is_he:_shock(p,t,e.victim)
		# A blast on the reverse side of a house does not erase its main shell.
		for wall in field.pieces.duplicate():
			if wall.kind not in ["wall","crate"]:continue
			var q:=Field.local(Field.flat(p),wall)
			if q.distance_to(q.clamp(-wall.foot,wall.foot))<2.5 and absf(wall.base.y-p.y)<2.8:
				field.breach(wall,p,true)
	var near_ground:float=p.y-field.surface(p.x,p.z)
	if hit.zone==Gun.Zone.GROUND and Field.wet(Field.flat(p)):
		e.material="river"
		e.p.y=Valley.WATER
	elif hit.zone==Gun.Zone.GROUND:
		field.crater(p,2.42 if is_he else 1.08,.39 if is_he else .105)
	elif (is_he or e.detonate) and near_ground<2.65:
		field.crater(p,2.08,.12)
	events.append(e)
	return keep

func _shells(dt:float)->void:
	for i in range(shells.size()-1,-1,-1):
		var s:=shells[i]
		var p:Vector3=s.p
		var next:=Gun.arc(p,s.v,dt,s.ammo)
		var hit:=_sweep(p,next,s.who)
		var consumed:=dt*float(hit.get("t",1.))
		s.v=Gun.slow(s.v,consumed,s.ammo)
		s.age+=dt
		if not hit.is_empty():
			if not _impact(hit,s):shells.remove_at(i)
			continue
		s.p=next
		if s.age>7. or maxf(absf(next.x),absf(next.z))>550.:shells.remove_at(i)

func _finish(result:int,text:String)->void:
	state=result
	reason=text
	events.append({"type":"end","won":result==Result.WON})

func _objectives(dt:float)->void:
	if not player.live():
		_finish(Result.LOST,Systems.LOST[player.gear.loss])
		return
	var count:=enemy_count()
	if mode==Mode.RANGE:
		progress=1.0-float(count)/target_count()
		if count==0:_finish(Result.WON,"Все мишени поражены")
		return
	inside=Field.flat(player.position).distance_to(main_goal)<Field.CAP_RADIUS
	enemy_inside=false
	for t in units:
		if t.team==1 and t.live() and not t.withdrawing and Field.flat(t.position).distance_to(main_goal)<Field.CAP_RADIUS:
			enemy_inside=true
			break
	if mode==Mode.COLUMN:
		if inside and not enemy_inside:
			progress+=dt/(3.5 if count==0 else 8.5)
		elif not inside:progress=maxf(0.,progress-dt/26.)
		if progress>=1.:_checkpoint()
	elif mode==Mode.ADVANCE:
		if stage==0 and (inside or count<=1 or clock>78):
			stage=1
			if sector==0:
				_add(1,-5,-128,PI,Vector2(-5,-10))
				_add(1,68,-98,PI,Vector2(7,-11))
			else:
				_place(1,main_goal+Vector2(-5,-119),main_goal+Vector2(-4,-1),main_goal)
				_place(1,main_goal+Vector2(68,-94),main_goal+Vector2(7,0),main_goal)
			events.append({"type":"wave","text":"Подкрепление противника с севера"})
		if inside and not enemy_inside:
			progress+=dt/(3.5 if enemy_count()==0 else 13.0)
		elif not inside:
			progress=maxf(0,progress-dt/26.0)
		if progress>=1:
			progress=1
			_finish(Result.WON,"Точка под контролем")
	elif mode==Mode.GUARD:
		if stage==0 and (count==0 or clock>52.0):
			stage=1
			if sector==0:
				_add(1,-163,-12,-PI*0.5,Vector2(-6,-12))
				_add(1,159,-9,PI*0.5,Vector2(7,-7))
				_add(1,34,-158,PI,Vector2(2,-8))
			else:
				_place(1,main_goal+Vector2(-146,-2),main_goal+Vector2(-7,0),main_goal)
				_place(1,main_goal+Vector2(146,-2),main_goal+Vector2(7,2),main_goal)
				_place(1,main_goal+Vector2(34,-144),main_goal+Vector2(1,-7),main_goal)
			events.append({"type":"wave","text":"Вторая волна с флангов"})
		if enemy_inside and not inside:progress+=dt/17.0
		elif not enemy_inside:progress=maxf(0,progress-dt/24.0)
		if progress>=1.0:_finish(Result.LOST,"Враг занял рубеж")
		elif (stage==1 and enemy_count()==0) or (clock>145 and not enemy_inside):
			_finish(Result.WON,"Рубеж удержан")

func advance(dt:float,cmd:Dictionary)->void:
	if state!=Result.PLAY:return
	clock+=dt
	if own_marker.is_finite():
		if Field.flat(player.position).distance_to(own_marker)<5.:
			own_marker=Vector2.INF
			itinerary.clear()
			events.append({"type":"service","text":"Метка достигнута"})
		elif clock>=next_itinerary or route_generation!=field.obstacles_revision+field.wrecks.size():resurvey()
	smoke_timer=maxf(0.0,smoke_timer-dt)
	for i in range(clouds.size()-1,-1,-1):
		var c:=clouds[i]
		c.timer-=dt
		c.size=minf(6.7,c.size+dt*7.0)
		if c.timer<=0.0:clouds.remove_at(i)
	for t in units:
		t.mark(dt)
		if not t.live():continue
		var was_burning:=t.gear.fire_left>0.
		var old_crew:=t.gear.crew_duties
		var fixed:=t.gear.fixes
		t.gear.tick(dt,t.drive,t!=player,t==player and cmd.get("service",false),t==player and cmd.get("extinguish",false))
		if not t.live():
			field.block_wreck(Field.flat(t.position))
			if t.gear.igniter==player.id and t.team!=0:kills+=1
			events.append({"type":"burned","who":t.gear.igniter,"victim":t.id,"p":t.pivot})
			if t.gear.igniter==0:
				last_hit={"time":clock,"victim":t.id,"burned":true}
			continue
		if t.inactive:continue
		if t==player:
			if was_burning and t.gear.fire_left<=0.:events.append({"type":"service","text":"Пожар потушен"})
			elif old_crew!=t.gear.crew_duties:events.append({"type":"service","text":"Экипаж сменил места"})
			elif fixed!=t.gear.fixes:events.append({"type":"service","text":"Узел отремонтирован"})
			if cmd.has("ammo"):t.drive.switch_round(cmd.ammo)
			t.travel(dt,field,units,cmd.get("gas",0),cmd.get("steer",0),cmd.get("brake",false))
			t.orient(dt,cmd.get("yaw",t.drive.turret),cmd.get("pitch",t.drive.elevation))
			if cmd.get("smoke",false):spawn_smoke()
			if cmd.get("fire",false):shoot(player)
		else:_ai(t,dt)
	_shells(dt)
	check_sight-=dt
	if mode!=Mode.RANGE and check_sight<=0:
		_recon()
		check_sight=0.19
	_objectives(dt)
