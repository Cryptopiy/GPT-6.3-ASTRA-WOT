extends SceneTree
const Field=preload("res://sim/field.gd")
func _init():
	var f:=Field.new()
	var road:={}
	var counts:={}
	for ob in f.props.all:counts[ob.kind]=counts.get(ob.kind,0)+1
	print(counts)
	for i in range(-464,465):
		for p in [Vector2(i,Field.Valley.north(i)),Vector2(i,Field.Valley.south(i)),Vector2(Field.Valley.east(i),i),Vector2(Field.Valley.west(i),i),Vector2(i,Field.cross(i)),Vector2(Field.road(i),i),Vector2(i,262.+4.*sin(i*.035))]:
			for ob in f.nearby(p):
				if ob.kind=="wagon" or ob.origin.length()<171.:continue
				var q:=Field.local(p,ob)
				if q.distance_to(q.clamp(-ob.foot,ob.foot))<3.1:road[ob.origin]=ob.kind
	print("obstructed road ",road)
	print("SURVEY ",int(road.is_empty()),"/1")
	quit(0 if road.is_empty() else 1)
