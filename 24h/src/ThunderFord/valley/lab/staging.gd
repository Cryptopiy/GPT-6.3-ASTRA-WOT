extends SceneTree

func _init() -> void:
	call_deferred("test")

func test() -> void:
	var land=load("res://valley/land.gd").new()
	var stage=load("res://valley/stage.gd").new()
	root.add_child(stage)
	var t := Time.get_ticks_usec()
	stage.setup(land,1)
	print("warmup ms ",(Time.get_ticks_usec()-t)/1000.)
	print("models ",stage._assets.names.size()," placements ",stage._assets.placements.size()/20)
	for q in [1,0,2]:
		stage.quality(q)
		for p in [Vector2(0,270),Vector2(0,45),Vector2(-330,260),Vector2(0,-215),Vector2(330,-215),Vector2(350,300)]:
			t=Time.get_ticks_usec()
			stage.tick(.016,Vector3(p.x,land.height(p)+5,p.y),[])
			var dt := (Time.get_ticks_usec()-t)*.001
			print(q," ",p," batches ",stage._dressing.previous_draws," tris ",stage._dressing.previous_tris," stamps ",stage._dressing.visible_stamps," refresh ms ",snappedf(dt,.01))
		stage.clear_changes()
	stage.queue_free()
	print("done")
	quit()
