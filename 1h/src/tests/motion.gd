extends SceneTree
const Gun=preload("res://sim/gunnery.gd")
const Mission=preload("res://sim/mission.gd")
const Field=preload("res://sim/field.gd")
const Drive=preload("res://sim/drive.gd")
const Unit=preload("res://sim/unit.gd")
const Systems=preload("res://sim/systems.gd")
const STEP:=1./60.
var count:=0
var errors:=0
func verify(ok:bool,label:String):
	count+=1
	if not ok:
		printerr("FAIL ",label)
		errors+=1

func vehicle_run(grade:float,grip:float,heavy:bool)->Drive:
	var d:=Drive.new()
	if heavy:d.mass_factor=1.24
	for tick in 145:d.update(STEP,1.,0.,false,grip,grade)
	return d

func _init():
	var offset:=Vector3(47.,4.2,-146.)
	for carrier in [Vector3.ZERO,Vector3(10.,1.,-6.),Vector3(-7.,-.2,-1.)]:
		var times:=[]
		for ammo in [Gun.Round.AP,Gun.Round.HE]:
			var shot:=Gun.solve(offset,carrier,ammo)
			times.append(shot.time)
			var velocity:Vector3=Vector3(-sin(shot.yaw)*cos(shot.pitch),sin(shot.pitch),-cos(shot.yaw)*cos(shot.pitch))*float(Gun.VELOCITIES[ammo])+carrier
			var impact:=Gun.arc(Vector3.ZERO,velocity,shot.time,ammo)
			verify(impact.distance_to(offset)<.01,"lead solution "+str(impact))
			for hz in [30,60,120]:
				var actual:=Vector3.ZERO
				var v:=velocity
				var time:float=shot.time
				while time>.000001:
					var dt:=minf(time,1./hz)
					actual=Gun.arc(actual,v,dt,ammo)
					v=Gun.slow(v,dt,ammo)
					time-=dt
				verify(impact.distance_to(actual)<.012,"time-step invariance "+str(hz))
		verify(times[1]>times[0],"he slower than ap")
	var plain:=vehicle_run(0.,1.,false)
	var up:=vehicle_run(.18,1.,false)
	var down:=vehicle_run(-.18,1.,false)
	var loose:=vehicle_run(0.,.48,false)
	var steel:=vehicle_run(0.,1.,true)
	print("Speed m/s on flat, uphill, downhill, loose soil, heavy ",[plain.speed,up.speed,down.speed,loose.speed,steel.speed])
	verify(up.speed<plain.speed and plain.speed<down.speed,"incline")
	verify(steel.speed<plain.speed and loose.speed<plain.speed,"mass and traction")
	plain.update(STEP,1.,1.,false,1.,0.)
	plain.constrain(Vector3.ZERO,STEP)
	verify(absf(plain.speed)<.001 and plain.velocity==Vector3.ZERO,"no forward impulse into obstacle")
	var pivot:=Drive.new()
	for i in 75:pivot.update(STEP,0.,1.,false,1.,0.)
	verify(pivot.left_travel<0 and pivot.right_travel>0 and absf(pivot.speed)<.01,"independent track travel")
	for i in 300:
		loose.update(STEP,1.,1.,false,.57,0.)
	verify(absf(loose.slip)>.08,"track slip on turn")
	var world:=Field.new()
	var rig:=Unit.new(0,0,Vector2.ZERO,0.)
	rig.settle(STEP,world,Vector2.ZERO)
	world.crater(Vector3(-1.31,0.,-1.91),1.36,.34)
	for tick in 90:rig.travel(STEP,world,[rig],0.,0.,true)
	verify(rig.suspension[0]<-.08 and absf(rig.suspension[5]-rig.suspension[0])>.1,"separate left/right suspension")
	var battle:=Mission.new(0,world)
	var p:=battle.player
	battle.advance(STEP,{"ammo":1,"fire":true})
	verify(battle.shots==0 and p.drive.ammo==1 and p.drive.loading>0,"no instant swap shot")
	for i in 170:battle.advance(STEP,{})
	battle.advance(STEP,{"fire":true})
	verify(battle.shots==1 and p.drive.rounds[1]==11 and p.drive.rounds[0]==28 and battle.shells[0].ammo==1,"ammo removed once")
	var salvo:=Mission.new(0,world)
	var pole:=world.props.all[world.props.poles[2]]
	var hitpos:=pole.pose.origin as Vector3
	var shell:={"start":hitpos+Vector3.UP*10.,"p":hitpos+Vector3.UP,"v":Vector3.DOWN*115.,"bounced":false,"scale":1.,"ammo":Gun.Round.HE,"counted":false,"who":0}
	salvo._impact({"point":hitpos+Vector3.RIGHT,"zone":Gun.Zone.GROUND,"normal":Vector3.UP},shell)
	verify(pole.broken and not world.changed.is_empty(),"HE drops pole and scorches soil")
	var victim:=salvo.units[2]
	var q:Vector3=victim.deck*Vector3(-2.44,0.,0.)
	salvo._impact({"point":q,"zone":Gun.Zone.GROUND,"normal":Vector3.UP},shell)
	verify(victim.gear.broken(Systems.LEFT) and not victim.gear.broken(Systems.RIGHT) and victim.live(),"HE blast on nearest track")
	var glance:=Gun.target_hit(victim.deck*Vector3(.1,1.22,-9.),victim.deck*Vector3(.1,1.22,0.),victim.deck,victim.turret)
	glance.target=2
	shell.ammo=Gun.Round.AP
	shell.v=victim.deck.basis*Vector3(171,0,14)
	var bounce:bool=salvo._impact(glance,shell)
	verify(bounce and shell.bounced and shell.v.dot(glance.normal)>0.,"moving reflected round")
	verify(not salvo._impact(glance,shell),"at most one ricochet")
	var props=world.props
	var tree:Dictionary=props.all.filter(func(t):return t.kind=="tree" and not t.broken)[0]
	var force:float=props.ram(tree.origin,Vector2.RIGHT,7.5)
	verify(force>0 and tree.broken and tree.direction==Vector2.RIGHT,"tree follows strike")
	var pane:Dictionary=props.all.filter(func(t):return t.kind=="pane" and not t.broken)[0]
	var panes_before:int=props.broken.size()
	var n:int=props.blast(pane.box.origin+pane.pose.basis.z,7.,Vector2.UP)
	verify(pane.broken and n>1 and props.broken.size()==panes_before+n,"window cluster on near side")
	print("MOTION ",count-errors,"/",count)
	quit(1 if errors else 0)
