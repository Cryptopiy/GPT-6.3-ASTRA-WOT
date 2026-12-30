extends SceneTree
const Mission=preload("res://sim/mission.gd")
func _init():
	for tier in 3:
		var game:=Mission.new(0,null,2387,tier)
		var blockers:={}
		for n in 60*181:
			game.advance(1./60.,{})
			if n%1800==0:print(tier," ",n/60," player ",game.player.gear.count()," ally ",game.units[1].gear.count()," enemies ",game.enemy_count())
			for e in game.events:
				if e.type=="impact":
					var key:="%d->%d"%[e.who,e.victim]
					blockers[key]=blockers.get(key,0)+1
			game.events.clear()
			if game.state:break
		print("Idle ",tier," ",game.clock," crew=",game.player.gear.count()," result=",game.state," impacts ",blockers)
		if not game.state:
			for e in game.units:
				print(e.id," pos ",e.position," crew ",e.gear.count()," lock ",e.focus," sees ",e.sight," reload ",e.drive.loading," known ",e.last_known)
	quit()
