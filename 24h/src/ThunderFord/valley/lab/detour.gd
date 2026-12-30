extends SceneTree

func _init() -> void:
	var l=load("res://valley/land.gd").new()
	for z in [-47.,-36.,-32.,-24.,-12.,-3.,0.,2.,24.,36.,57.]:
		for x in [-4.9,-2.5,-.24,0.,.76,2.6,4.9]:
			var wreck:=Vector2(x,z)
			var path:PackedVector2Array=l.route(Vector2(0,260),Vector2(0,-56),PackedVector2Array([wreck]))
			var nearest:=INF
			var blocked:=false
			for j in range(path.size()-1):
				nearest=minf(nearest,wreck.distance_to(Geometry2D.get_closest_point_to_segment(wreck,path[j],path[j+1])))
				for n in 20:
					if not l.is_free(path[j].lerp(path[j+1],n*.05),2.15):
						blocked=true
			if nearest<3.8 or nearest>10. or blocked:
				print("failed ",wreck," ",path," ",nearest)
			if x==0. and z==-36.:
				print("centre ",path," clearance=",nearest)
	print("done")
	quit()
