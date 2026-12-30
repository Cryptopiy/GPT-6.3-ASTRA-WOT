extends SceneTree
## Drive the whole route at 60 Hz with normal controls, no teleporting or direct damage.
const Mission=preload("res://sim/mission.gd")
const Field=preload("res://sim/field.gd")
const Gun=preload("res://sim/gunnery.gd")
const Systems=preload("res://sim/systems.gd")
var limit:=210
var route:=PackedVector2Array()
var old:=Vector2.INF
var target:=Vector2.INF
var stuck:=0.
var bail:=0.
var near_time:=0.
var clock:=0.
var shots:=0
var moves:=0
var debug:="--trace" in OS.get_cmdline_user_args()
func _init()->void:
	var f:=Field.new()
	var wins:=0
	var total:=0
	for i in 5:
		if "--district" in OS.get_cmdline_user_args() and not ("--d%d"%i in OS.get_cmdline_user_args()):continue
		# Exercise both playable chassis on the five full campaigns.
		var choice:=1 if i==2 else 0
		if "--medium" in OS.get_cmdline_user_args():choice=0
		if "--heavy" in OS.get_cmdline_user_args():choice=1
		var game:=Mission.new(Mission.Mode.COLUMN,f,2387,1,choice,i,1 if "--reserve" in OS.get_cmdline_user_args() else 0)
		old=Vector2.INF
		target=Vector2.INF
		stuck=0.
		bail=0.
		near_time=0.
		clock=0.
		shots=0
		moves=0
		route.clear()
		var cmd:={}
		var phase:=0
		for tick in limit*60:
			if game.state!=0:break
			if tick%6==0:
				cmd=drive(game,tick)
				aim(game,cmd)
				cmd.extinguish=game.player.gear.fire_left>0.
				cmd.service=(not game.player.gear.service and (game.player.drive.jammed or game.player.drive.immobilized)) and tick%60==0
			game.advance(1./60.,cmd)
			if game.stage!=phase:
				phase=game.stage
				if debug:print("New goal ",game.main_goal)
			if debug:
				for e in game.events:
					if e.type=="impact" and e.has("report"):print("%.1fs #%d -> #%d "%[game.clock,e.who,e.victim],e.report.affected," outcome ",e.report.outcome)
			if debug and tick%600==0:print("%ds "%(tick/60),Field.flat(game.player.position)," distance ",roundi(game.player.position.distance_to(f.sit(game.main_goal)))," crew ",game.player.gear.count()," shots ",game.shots," down ",game.kills," angle ",game.player.drive.yaw)
			game.events.clear()
		var won:=game.state==1 and game.stage==2 and game.player.live() and game.target_count()==(4 if "--reserve" in OS.get_cmdline_user_args() else 6)
		print("Route ",i," ",("won" if won else "halted")," stage ",game.stage," ",int(game.clock),"s pos ",Field.flat(game.player.position)," path ",int(game.player.distance_driven)," m crew ",game.player.gear.count()," hits ",game.hits,"/",game.shots," down ",game.kills," ",game.reason)
		if not won and debug:
			for u in game.units:print("tank ",u.id," live ",u.live()," pos ",Field.flat(u.position)," status ",u.gear.repairs," withdrawing ",u.withdrawing)
			var p:=Field.flat(game.player.position)
			print("obstacles ",f.nearby(p).map(func(o):return [o.origin,o.kind])," goal ",game.main_goal," cmd ",cmd)
		if won:wins+=1
		total+=1
	print("CROSSING ",wins,"/",total)
	quit(0 if total>0 and wins==total else 1)

func drive(game:Mission,tick:int)->Dictionary:
	var tank:=game.player
	var pos:=Field.flat(tank.position)
	var d:=pos.distance_to(game.main_goal)
	var out:={}
	if d<12.:
		near_time+=.1
		out.brake=true
		if not game.enemy_inside and game.progress>.32 and game.enemy_count()>0 and game.smoke_timer<=0.:out.smoke=true
		return out
	near_time=0.
	if bail>0.:
		bail-=.1
		return {"gas":-1.,"steer":.42}
	if old.is_finite() and old.distance_to(pos)<.054 and absf(tank.drive.turn)<.14:stuck+=.1
	else:stuck=0.
	old=pos
	if stuck>2.25 and not tank.drive.immobilized:
		bail=1.24
		stuck=0.
	if route.size()<2 or tick%42==0 or target!=game.main_goal:
		target=game.main_goal
		route=game.field.route(pos,target)
	var next:=target
	for p in route:
		if p.distance_to(pos)>8.1:
			next=p
			break
	var delta:=next-pos
	var turn:=angle_difference(tank.drive.yaw,atan2(-delta.x,-delta.y))
	turn-=tank.drive.turn*absf(tank.drive.turn)/6.45
	out.gas=1. if absf(turn)<.36 else 0.
	out.steer=clampf(turn*3.5,-1.,1.)
	out.brake=d<13.+tank.drive.speed*tank.drive.speed/22.
	return out

func aim(game:Mission,cmd:Dictionary)->void:
	var p:=game.player
	var eye:=p.bore.origin
	var best:=INF
	cmd.yaw=p.drive.yaw
	cmd.pitch=-.02
	for u in game.units:
		if u.team==0 or not u.live() or u.withdrawing or u.reveal<=0.:continue
		var center:=u.deck*Vector3(.01,1.16,.7)
		var dist:=center.distance_to(eye)
		var lead:=u.drive.forward()*u.drive.speed*dist/Gun.SHELL_SPEED
		var sol:=Gun.solve(center+lead-eye,p.drive.velocity,p.drive.ammo)
		var err:=absf(angle_difference(p.drive.turret,sol.yaw))
		var score:=dist+err*36.
		if score>=best or game._sweep(eye,center,p.id).get("target",-1)!=u.id:continue
		if not game._visible(eye,center):continue
		best=score
		cmd.yaw=sol.yaw
		cmd.pitch=sol.pitch
		cmd.fire=err<.011 and absf(p.drive.elevation-sol.pitch)<.007
		if (p.drive.loading<1.12 or err>.3) and dist>33.:
			cmd.brake=true
			cmd.gas=0.
			cmd.steer=0.
