extends SceneTree
const Battle = preload("res://forces/battle.gd")
const Valley = preload("res://valley/land.gd")

func _initialize() -> void:
	var land := Valley.new()
	for model in [0, 1]:
		var b := Battle.new(land,0,model)
		for prop in land.props:
			if absf(prop.p.y) < 40 and absf(prop.p.x)<3.5 and model == 0:
				print("prop ",prop.id," p=",prop.p," y=",prop.y," h=",prop.h," half=",prop.size)
		var v := b.vehicles[0]
		var t := b.vehicles[2]
		for target_z in [-67.0,-56.0,-46.0,-37.0,-36.0,-33.0,-25.0,12.0,39.0]:
			t.p = Vector2(5.0, target_z)
			t.ground(land,true)
			t.articulate()
			var line := "model %d point %.0f " % [model,target_z]
			for z in [260.0,232.0,190.0,147.0,100.0,75.0,50.0]:
				v.p = Vector2(0.0, z)
				v.ground(land,true)
				v.articulate()
				var aim := b.solution(t.pose * Vector3(0.33,1.22,0.0))
				v.aim(3.0,aim)
				var tr := b.trace()
				line += "%d→" % z
				if tr.victim == 2:
					line += "OK "
				else:
					line += "%s(%.1f,%.1f) "%[tr.kind,tr.p.y,tr.p.z]
			print(line)
	quit()
