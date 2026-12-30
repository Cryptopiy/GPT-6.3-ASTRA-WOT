extends SceneTree
const Drive=preload("res://sim/drive.gd")
const Gun=preload("res://sim/gunnery.gd")
var errors:=0
var count:=0
func check(ok:bool,label:String)->void:
	count+=1
	if not ok:
		push_error(label)
		errors+=1

func _init()->void:
	var d=Drive.new()
	for i in 300:
		d.update(1.0/60.0,1.0,0.0,false,1.0,0.0)
	check(d.speed>11.0 and d.speed<=d.max_forward,"acceleration")
	check(absf(d.left_travel-d.right_travel)<0.01,"tracks sync")
	for i in 120:d.update(1.0/60,1.0,0.0,true,1,0)
	check(d.speed==0,"brakes")
	for i in 120:d.update(1.0/60,0.0,1.0,false,1,0)
	check(d.left_travel<d.right_travel and d.yaw>1.5,"pivot")
	for i in 240:d.update(1.0/60,-1.0,0,false,1,0)
	check(d.speed< -5 and d.speed>=-d.max_reverse,"reverse")
	d.immobilized=true
	for i in 60:d.update(1.0/60,1.0,1.0,false,1,0)
	check(d.speed==0,"track failure")
	d.immobilized=false
	for i in 80:d.update(1.0/60,1.0,0,false,1,0)
	check(d.speed>0,"repair")
	d.reset(PI-0.01)
	d.traverse(0.2,-PI+0.04,0.9)
	check(is_equal_approx(d.turret,-PI+0.04) and d.elevation<0.1,"short turn")
	check(d.fire() and not d.fire(),"reload latch")
	for i in 250:d.update(1.0/60,0,0,false,1,0)
	check(d.ready(),"reload time")
	for z in [15,50,100,190,350,520]:
		for h in [-2,0,6]:
			var end:=Vector3(3,h,-z)
			d.traverse(10,Gun.heading(end),Gun.pitch(end))
			var tm:float=Gun.solve(end).time
			check(Gun.arc(Vector3.ZERO,d.barrel()*Gun.SHELL_SPEED,tm).distance_to(end)<0.02,"arc %s %s"%[z,h])
	var hull:=Transform3D.IDENTITY
	var turret:=hull.translated(Vector3(0,1.74,-0.24))
	for example in [[0,1.25,Gun.Zone.HULL],[0,2.25,Gun.Zone.TURRET],[1.28,0.4,Gun.Zone.TRACK]]:
		var hit=Gun.target_hit(Vector3(example[0],example[1],-60),Vector3(example[0],example[1],30),hull,turret)
		check(hit.get("zone",-1)==example[2],"swept %s"%example[2])
		if not hit.is_empty():
			check(hit.normal.z< -0.9,"front normal")
	var back=Gun.target_hit(Vector3(0,1.25,20),Vector3(0,1.25,-30),hull,turret)
	check(back.zone==Gun.Zone.ENGINE,"engine")
	check(Gun.resolve(back,Vector3.FORWARD,40).outcome==Gun.Outcome.THROUGH,"rear damage")
	check(Gun.resolve(back,Vector3(1,0,-0.15),40).outcome==Gun.Outcome.GLANCE,"glance")
	check(Gun.segment(Vector3(2,0,10),Vector3(2,0,-10),Vector3.ONE)>1.0,"near miss")
	check(Gun.segment(Vector3.ZERO,Vector3.ZERO,Vector3.ONE)==0,"inside")
	check(Gun.target_hit(Vector3(0,0.1,20),Vector3(0,0.1,-20),hull,turret).is_empty(),"under chassis")
	print("SIM ",count-errors,"/",count)
	quit(1 if errors else 0)
