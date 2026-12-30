extends SceneTree
const Land=preload("res://valley/land.gd")
const Fight=preload("res://forces/battle.gd")
const Flight=preload("res://forces/trajectory.gd")
const Sight=preload("res://director/observer.gd")
const Body=preload("res://forces/vehicle.gd")
const S=preload("res://valley/scenery.gd")
const Stage=preload("res://valley/stage.gd")
const DT=1.0/60.0
var fails:=0
var count:=0
var world:Land
var camera:Camera3D

func check(v:bool,label:String)->void:
	count+=1
	if not v:
		fails+=1
		if fails<12:printerr("FAIL ",label)

func _initialize()->void:
	call_deferred("run")

func drive(model:int)->void:
	var b:=Fight.new(world,3,model)
	var me:Body=b.vehicles[0]
	me.p=Vector2(40.,38.)
	me.yaw=0.
	me.ground(world,true)
	me.articulate()
	var enter:=-1.
	for j in 800:
		b.step(DT,{"throttle":1.})
		if me.flooded:
			enter=b.clock
			break
	print("River entry ",model," ",me.depth,"m ",enter,"s at ",me.p)
	check(enter>0. and me.live,"traverse bank")
	for j in 40:b.step(DT,{"throttle":1.})
	check(me.flooded and me.flood>.6,"risk in deep water")
	var clear_water:=-1.
	for j in 780:
		b.step(DT,{"throttle":-1.})
		if not me.flooded and clear_water<0.:clear_water=b.clock-enter
		if not me.flooded and me.flood==0.:break
	check(clear_water>0. and clear_water<9.5,"reach shallows before flooding")
	check(me.live and not me.flooded and me.flood==0.,"reverse to safety")
	print("Recovered ",me.live," ",me.p," ",me.flood)
	world.reset()
	b=Fight.new(world,3,model)
	me=b.vehicles[0]
	me.p=Vector2(40.,5.)
	me.yaw=0.
	me.ground(world,true)
	me.articulate()
	var sank:=0
	var blasts:=0
	for j in 615:
		b.step(DT,{"brake":true})
		for ev in b.events:
			if ev.get("id",-1)==0:
				if ev.kind=="sink":sank+=1
				if ev.kind=="wreck":blasts+=1
		if j==592:check(me.live and me.flooded,"ten seconds grace")
	check(not me.live and sank==1 and blasts==0,"single sink, no explosion")
	print("Sunk ",sank,"/blast ",blasts," water ",me.depth," ",me.flood)
	world.reset()
	b=Fight.new(world,3,model)
	me=b.vehicles[0]
	var r:=Sight.new(camera)
	r.reset(me.snapshot())
	var state:=me.snapshot()
	for arm:float in [6.45,10.58,14.8]:
		r.arm=arm
		r.reset(state)
		for tilt:float in [-.54,-.16,-.037,.18]:
			r.tilt=tilt
			for j in 24:
				r.pan=-PI+TAU*j/24.
				r._camera_pose(DT,state,world)
				b.clouds=[{"p":r.ray_origin,"r":11.9,"id":0,"life":15.}]
				r.sight_cooldown=0
				r.advance(DT,state,world,b)
				check(absf(angle_difference(r.pan,r.target_angles.x))<.02,"smoke changed bearing")
	var muzzle:Vector3=me.muzzle
	var aim:Vector3=-me.gun.basis.z
	b.clouds=[{"p":muzzle+aim*6.,"r":9.,"id":0,"life":15.}]
	check(Flight.first(b,muzzle,muzzle+aim*18.,0,0,true).get("kind","")=="smoke","smoke occludes optics")
	Flight.launch(b,me)
	check(b.shells.size()==1,"fire inside smoke")
	for step_i in 6:Flight.advance(b,DT)
	check(not b.shells.is_empty() and b.shells[0].p.distance_to(muzzle)>16.,"shell escapes smoke")
	world.reset()
	for k in [S.FENCE,S.WALL,S.LOGS]:
		var hit:=false
		for q in world.props:
			if k!=q.kind:continue
			var origin:Vector2=q.p+q.v*(q.size.y+4.4)
			if not world.is_free(origin,3.24):continue
			var v:=Body.new(0,model,0,origin,atan2(q.v.x,q.v.y),"range_player",0)
			v.speed=10.
			v.ground(world,true)
			var loss:=0.
			for j in 42:
				var before:=v.speed
				v.drive(world,DT,{"throttle":1.})
				loss=maxf(loss,before-v.speed)
			check(q.down and loss>.15 and loss<5.6 and origin.distance_to(v.p)>4.,"speed loss through object")
			check(world.changes.filter(func(e):return e.op=="break" and e.id==q.id).size()==1,"only one impact")
			hit=true
			world.reset()
			check(not q.down and q.fatigue==0.,"impact reset")
			break
		check(hit,"collision fixture")

func structural()->void:
	var stage:=Stage.new()
	root.add_child(stage)
	stage.setup(world,1)
	for kind in [S.SHED,S.HOUSE,S.BARN]:
		var targets:=world.props.filter(func(v):return v.kind==kind)
		if targets.is_empty():
			check(false,"missing building kind "+str(kind))
			continue
		var q:S=targets[0]
		var p:=Vector3(q.p.x,q.y,q.p.y)
		var normal:=Vector3(q.v.x,0,q.v.y)
		var eye:=p+normal*(q.size.y+9.)+Vector3.UP*3.
		stage.tick(.01,eye,[])
		var hit:={"id":q.id,"p":p+normal*q.size.y+Vector3.UP,"n":normal,"kind":"stone" if kind==S.HOUSE else "wood"}
		world.impact(hit,3.,-normal)
		if kind!=S.SHED:check(not q.down,"masonry withstands first shot")
		for i in 4:
			if not q.down:world.impact(hit,3.,-normal)
		check(q.down,"structure destroyed")
		stage.tick(.01,eye,[])
		var ruins=stage._collapse.ruins
		check(ruins._sites.size()==1 and ruins._active.size()>30,"individual wall and roof pieces")
		check(stage._dressing._stamps[q.id].batch_id<0,"whole building no longer drawn")
		var snapshot:=[]
		var batch:MultiMesh=ruins._sites[0].multimesh
		var sections:Array=ruins._active.duplicate()
		for part in sections:snapshot.append(part.pose)
		# Inspect the initial failure front before the whole roof is airborne.
		for j in 15:stage.tick(DT,eye,[])
		var moving:=0
		for i in batch.instance_count:
			var a:Transform3D=sections[i].pose
			if a.origin.distance_to(snapshot[i].origin)>.05:moving+=1
			check(absf(a.basis.determinant()-snapshot[i].basis.determinant())<.005,"volume changed")
		print("Rubble ",kind," moving=",moving," / ",snapshot.size())
		check(moving>=3 and moving<batch.instance_count,"directional stagger")
		for j in 195:stage.tick(DT,eye,[])
		check(ruins._active.is_empty() and ruins._sites.size()==1,"settled")
		world.reset()
		stage.clear_changes()
		check(ruins._sites.is_empty() and stage._dressing._stamps[q.id].batch_id>=0,"structure restored")
	var scenery=stage._dressing
	for frame in 221:
		scenery.refresh(Vector3(frame*.34,12.,20.),Vector3(sin(frame*.014),0.,cos(frame*.014)),.88)
		if frame%18!=0:continue
		var used:=0
		for b in scenery._batches:
			if b.capacity<=0:continue
			for j in b.writes:
				var s=scenery._stamps[b.indices[j]]
				check(s.slot==j and scenery._batches[s.batch_id]==b,"instance back-reference")
			used+=b.writes
			check(b.mesh.visible_instance_count==b.writes,"dense upload")
		check(used==scenery.visible_stamps,"count drift")
	stage.queue_free()

func run()->void:
	world=Land.new()
	camera=Camera3D.new()
	root.add_child(camera)
	for model in 2:drive(model)
	structural()
	camera.queue_free()
	print("FEEDBACK ",count-fails,"/",count," issues=",fails)
	quit(0 if fails==0 else 1)
