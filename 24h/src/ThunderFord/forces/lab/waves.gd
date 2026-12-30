extends SceneTree
const Game = preload("res://forces/battle.gd")
const Valley = preload("res://valley/land.gd")
const Mission = preload("res://forces/mission.gd")

func _initialize() -> void:
	var field := Valley.new()
	var b := Game.new(field,1,0,2)
	var failures := 0
	for v in b.vehicles:
		if v.wave == 1:
			continue
		var origin := v.p
		var facing := b.objective.direction_to(v.p)
		var right := Vector2(-facing.y,facing.x)
		var spots := PackedVector2Array()
		var visible := false
		for distance: int in [0,20,40,60,80,100]:
			for side: int in [0,14,-14,29,-29,44,-44]:
				var candidate := origin + facing * distance + right * side
				if not Mission._open(b,candidate,v.id):
					continue
				var top := Vector3(candidate.x,field.height(candidate)+3.1,candidate.y)
				var seen := false
				for origin2 in [b.vehicles[0].p,b.vehicles[1].p,b.vehicles[0].p+Vector2(15,0),b.vehicles[0].p+Vector2(0,-15)]:
					var eye := Vector3(origin2.x,field.height(origin2)+3.0,origin2.y)
					if field.cast(eye,top,1).is_empty():
						seen = true
				if side == 0 and distance == 0:
					visible = seen
				if not seen:
					spots.append(candidate.snapped(Vector2.ONE))
				if spots.size() >= 3:
					break
			if spots.size() >= 3:
				break
		var original := b.vehicles[0].p
		b.vehicles[0].p = v.p
		b.vehicles[0].ground(field,true)
		b.vehicles[0].articulate()
		var alternative := Mission._wave_site(b,v)
		var clearance := v.p.distance_to(alternative)
		b.vehicles[0].p = original
		b.vehicles[0].ground(field,true)
		b.vehicles[0].articulate()
		if clearance < 105.0 or visible:
			failures += 1
		print("WAVE ",v.id," pos=",origin," visible=",visible," patrol_clearance=",roundi(clearance))
	quit(failures)
