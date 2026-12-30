extends SceneTree
const Mission=preload("res://sim/mission.gd")
const Field=preload("res://sim/field.gd")
const Gun=preload("res://sim/gunnery.gd")
var fail:=0
var ok:=0

func verify(b:bool,s:String):
	if b:ok+=1
	else:
		fail+=1
		push_error(s)

func _init():
	var world:=Field.new()
	var game:=Mission.new(0,world)
	var p=game.player
	var goal:=game.units[2]
	var v:Vector3=goal.position+Vector3.UP*1.3-p.bore.origin
	for i in 110:
		game.advance(1.0/60,{"fire":i==38,"yaw":Gun.heading(v),"pitch":Gun.pitch(v)})
	verify(game.hits==1 and game.last_hit.has("report"),"first shot")
	verify(game.shots==1,"round counter")
	verify(goal.gear.serial>0 or not goal.gear.repairs.is_empty(),"armour")
	verify(game._visible(p.bore.origin,goal.bore.origin),"open")
	game.spawn_smoke()
	game.spawn_smoke()
	for i in 54:game.advance(1.0/60,{})
	verify(not game._visible(p.bore.origin,goal.bore.origin),"smoke screen")
	verify(game.grenades==2,"smoke lock")
	for i in 660:game.advance(1.0/60,{})
	verify(game.clouds.is_empty(),"smoke cleanup")
	for m in 3:
		var s:=Mission.new(m,world)
		var time:=Time.get_ticks_msec()
		for actor in s.units:
			verify(world.free_at(Field.flat(actor.position),1.6),"spawn %s / %s"%[m,actor.id])
		if m!=2:
			for i in 2100:
				s.advance(1.0/60,{})
				s.events.clear()
				if s.state!=0:break
			print("idle mode ",m," time ",snappedf(s.clock,0.1)," crew ",s.player.gear.count()," enemies ",s.enemy_count()," spent ",Time.get_ticks_msec()-time)
			for actor in s.units:
				verify(actor.position.is_finite(),"finite")
				if actor.team==1:print("foe ",actor.id," ",actor.position.snapped(Vector3.ONE)," crew ",actor.gear.count()," last ",actor.focus)
				if m==1 and actor.team==1 and actor.id<5:verify(actor.distance_driven>30.0,"navigating")
		var b:=Mission.new(m,world)
		b.player.position=Field.ground(b.main_goal)
		for i in 1000:
			for actor in b.units:
				if actor.team==1:actor.gear.leave(Mission.Systems.Loss.CREW)
			b.advance(1.0/60,{})
			if b.state!=0:break
		verify(b.state==1,"win %d"%m)
		var c:=Mission.new(m,world)
		c.player.gear.leave(Mission.Systems.Loss.AMMO)
		c.advance(1.0/60,{})
		verify(c.state==2,"loss %d"%m)
	print("BATTLE ",ok,"/",fail+ok)
	quit(1 if fail else 0)
