extends SceneTree
const Valley = preload("res://valley/land.gd")

func _initialize() -> void:
	var land := Valley.new()
	for pair in [
		[Vector2(-330, 260), Vector2(-330, -225)],
		[Vector2(-330, -225), Vector2(0, -215)],
		[Vector2(0, -215), Vector2(330, -215)],
		[Vector2(0, 260), Vector2(0, -56)]
	]:
		print("route ", land.route(pair[0], pair[1]))
	print("spawn lanes")
	for x in range(-375, -295, 3):
		var first := -20
		for z in range(270, 0, -1):
			if not land.is_free(Vector2(x, z), 2.8):
				first = z
				break
		if first < 180:
			var a := Vector3(x, 2.0 + land.height(Vector2(x,260)), 260)
			var b := Vector3(-345, 1.5 + land.height(Vector2(-345,-76)), -76)
			var line := land.cast(a, b, 1)
			print("x ", x, " z=", first, " sight=", line.get("p", Vector3.INF), " road=", land.road(Vector2(x,260)))
	print("bridge visibility")
	for z in range(260, 1, -10):
		var a := Vector3(0, 2.3 + land.height(Vector2(0,z)), z)
		var b := Vector3(0, 1.4 + land.height(Vector2(0,-67)), -67)
		print("z ", z, " LOS ",land.cast(a, b, 1).get("p","clear"), " shot ",land.cast(a,b).get("p","clear"))
	quit()
