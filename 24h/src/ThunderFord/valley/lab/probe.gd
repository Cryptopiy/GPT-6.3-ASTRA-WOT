extends SceneTree

func _init() -> void:
	var t := Time.get_ticks_usec()
	var l=load("res://valley/land.gd").new()
	print("init ms ",(Time.get_ticks_usec()-t)/1000.," objects ",l.props.size())
	var pts := PackedVector2Array([Vector2(0,270),Vector2(0,-56),Vector2(0,-215),Vector2(-330,-225),Vector2(-345,0),Vector2(-330,260),Vector2(330,-215),Vector2(350,0),Vector2(350,300),Vector2(0,0)])
	for p in pts:
		print(p," h=",snappedf(l.height(p),.01)," free= ",l.is_free(p,6.)," wet= ",l.wet(p)," road=",l.road(p)," grip=",l.traction(p))
	for p in [Vector2(350,130),Vector2(290,86),Vector2(413,95),Vector2(275,184),Vector2(425,184),Vector2(275,235),Vector2(425,235)]:
		var shot = l.cast(Vector3(350,l.height(pts[8])+2.29,300),Vector3(p.x,l.height(p)+1.4,p.y),0)
		print("range ",p," ",shot)
	print("bridge at 260 ",l.cast(Vector3(0,l.height(Vector2(0,260))+2.29,260),Vector3(0,l.height(pts[1])+1.5,-56),0))
	for j in [0,1,4,5,2,6,7,8]:
		t=Time.get_ticks_usec()
		var path:PackedVector2Array=l.route(pts[j],pts[j+1])
		var ms:float=(Time.get_ticks_usec()-t)*.001
		var bad := 0
		for i in range(path.size()-1):
			for k in 50:
				var p = path[i].lerp(path[i+1],k*.02)
				if not l.is_free(p,2.):bad+=1
		print(j," ms=",snappedf(ms,.01)," invalid ",bad," route=",path)
	print("atlas ",l.atlas().get_size())
	print("wet bank ",l.cast(Vector3(88,20.,1),Vector3(88,-1,1),0))
	print("ground ",l.cast(Vector3(0,30,251),Vector3(0,-3,251),0))
	print("rail ",l.cast(Vector3(0,4,1),Vector3(15,4,1),0))
	print("deck ",l.cast(Vector3(0,6,2),Vector3(0,1,2),0))
	print("blocked ",l.resolve(Vector2(-34,-241),2)," ",l.is_free(l.resolve(Vector2(-34,-241),2)))
	t=Time.get_ticks_usec()
	for i in 10000: l.cast(Vector3(0,12.74,253),Vector3((i%100)*.42-21,5.35,-66),1)
	print("sight us/call ",(Time.get_ticks_usec()-t)/10000.)
	t=Time.get_ticks_usec()
	for i in 10000: l.cast(Vector3(0,14,253),Vector3(.5,15,263),2)
	print("camera us/call ",(Time.get_ticks_usec()-t)/10000.)
	t=Time.get_ticks_usec()
	for i in 100000: l.height(Vector2(i%400,i%237))
	print("height us/call ",(Time.get_ticks_usec()-t)/100000.)
	quit()
