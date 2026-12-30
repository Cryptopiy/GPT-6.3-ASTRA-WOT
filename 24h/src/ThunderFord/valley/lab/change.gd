extends SceneTree

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var world=load("res://valley/land.gd").new()
	var stage=load("res://valley/stage.gd").new()
	root.add_child(stage)
	stage.setup(world,1)
	var types := {}
	var start_mat := {}
	var objects := [2,6,7,10,11,12,13,14,15,16,17,18,21,22]
	var eye := Vector3(-10.,14.,260.)
	for q in world.props:
		if types.has(q.kind) or not q.kind in objects:continue
		types[q.kind]=q.id
		start_mat[q.id]=stage._dressing.pose(q.id)
		eye=Vector3(q.p.x,q.y+2.4,q.p.y+2)
		var hit := {"p":Vector3(q.p.x,q.y+.9,q.p.y),"kind":"stone","id":q.id,"n":Vector3.UP}
		world.impact(hit,3.,Vector3(.41,0.,-.81))
		stage.tick(.031,eye,[])
		print("kind ",q.kind," down ",q.down," animated ",stage._collapse._in_flight.size())
	for k in ["water","soil","metal"]:
		world.impact({"p":Vector3(-15,0,0),"n":Vector3.UP,"kind":k,"id":-1},3.,Vector3.DOWN)
	var pane := false
	for q in world.props:
		if q.kind!=0 or pane:continue
		var where: Vector2=q.p+q.v*q.size.y
		var at := Vector3(where.x,q.y+1.79,where.y)
		for j in range(-6,7):
			var w := at+Vector3(q.u.x,0,q.u.y)*j
			var n := Vector3(q.v.x,0,q.v.y)
			var cast:Dictionary=world.cast(w+n*1.21,w-n*.28)
			if cast.get("kind","")=="glass":
				world.impact(cast,1.,-n)
				var now:Dictionary=world.cast(w+n*1.21,w-n*.28)
				print("glass ",cast," after ",now)
				pane=true
				break
	var t := Time.get_ticks_usec()
	var sim := []
	var broken := 0
	for i in range(700):
		var snap := []
		for j in 9:
			var c := Vector2((j-4)*7.,262.-i*.29)
			var p := Vector3(c.x,world.height(c),c.y)
			snap.append({"pose":Transform3D(Basis.IDENTITY,p),"id":j,"belts":Vector2(i*.29,i*.29),"live":true,"type":j%2,"yaw":0.})
		eye=snap[4].pose.origin+Vector3(0.,5.,11.)
		var begin := Time.get_ticks_usec()
		stage.tick(.016,eye,snap)
		sim.append(Time.get_ticks_usec()-begin)
	sim.sort()
	for q in world.props:
		if q.down:broken+=1
	print("broken ",broken," duration ",(Time.get_ticks_usec()-t)*.001," frames us ",[sim[350],sim[630],sim[679],sim[699]]," active ",stage._collapse._in_flight.size()," chips ",stage._collapse._jobs.size()," marks ",stage._prints._treads.used)
	print("stage settled ",stage._dressing._restored.size()," changes ",world.changes.size()," rev ",world.rev)
	world.reset()
	stage.clear_changes()
	stage.tick(.016,eye,[])
	assert(world.changes.is_empty())
	assert(stage._dressing._restored.is_empty())
	assert(stage._prints._treads.used==0)
	assert(pane)
	for id in start_mat:
		assert(not world.props[id].down)
		assert(stage._dressing.pose(id).is_equal_approx(start_mat[id]))
	print("restored ",start_mat.size()," types rev ",world.rev)
	stage.queue_free()
	quit()
