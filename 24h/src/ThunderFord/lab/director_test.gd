extends SceneTree
const Optic=preload("res://director/observer.gd")
const Audio=preload("res://audio/engine.gd")
var count:=0
var failures:=0
class Patch:
	var barrier:=false
	func height(_p:Vector2)->float:return .12
	func cast(a:Vector3,b:Vector3,_m:int)->Dictionary:
		if not barrier:return {}
		return {"p":a.lerp(b,.24),"kind":"stone","id":3}
	func inspect(a:Vector3,b:Vector3,_id:int)->Dictionary:
		var p:=a+(b-a).normalized()*95.
		return {"p":p,"victim":1,"distance":95.}
	func solution(at:Vector3)->Dictionary:
		var q:=at-Vector3(0,2.29,-4.87)
		return {"yaw":atan2(-q.x,-q.z),"pitch":asin(q.normalized().y),"in_range":true}
	func trace(_id:int,_dist:float)->Dictionary:return {"p":Vector3(0.,2.29,-89.)}
func expect(value:bool,label:String)->void:
	count+=1
	if value:return
	failures+=1
	printerr("FAILED "+label)
func _initialize()->void:call_deferred("run")
func run()->void:
	var c:=Camera3D.new()
	root.add_child(c)
	var rig:=Optic.new(c)
	var bank:=Audio.new()
	root.add_child(bank)
	bank.build(true)
	expect(bank.bank.size()==24,"pressure table")
	for tag in ["main","switch","links","ford","load","air","pass","hiss","fire"]:
		expect(bank.bank.has(tag),tag)
	if failures:
		quit(1)
		return
	var scene:=Patch.new()
	var s:={"id":0,"pose":Transform3D.IDENTITY,"yaw":0.,"turn":.0,"lift":0.,"speed":0.,"direction":Vector3.FORWARD,"muzzle":Vector3(0.,2.29,-4.87),"belts":Vector2.ZERO,"type":0,"live":true,"faults":{},"loading":0.,"crew":[0,1,2,3],"blaze":0.}
	rig.reset(s)
	bank.begin(s)
	rig.advance(1./60.,s,scene,scene)
	expect(c.position.z>8. and not rig.near_cover,"chase")
	expect(absf(rig.distance-95.)<.03 and rig.has_solution,"contact")
	var center:=rig.vehicle_aim
	rig.change_scope(1,s)
	rig.advance(1./60.,s,scene,scene)
	expect((center-rig.ray_origin).normalized().dot(rig.gaze)>.9999,"preserved line")
	expect(rig.magnification()>3. and c.fov<19.,"optic")
	var before:=rig.target_angles
	var reference:=Vector2(rig.pan,rig.tilt)
	rig.set_free(true)
	rig.look(Vector2(410,-80))
	rig.advance(.1,s,scene,scene)
	expect(before==rig.target_angles and absf(rig.pan)>.12,"free look")
	rig.set_free(false)
	for j in 26:rig.advance(1./60.,s,scene,scene)
	var drift:=reference.distance_to(Vector2(rig.pan,rig.tilt))
	print("view yaw on entry ",reference.x," / residual ",drift)
	expect(drift<.000001 and rig.target_angles.distance_to(before)<.000001,"return")
	rig.change_scope(0,s)
	scene.barrier=true
	rig.advance(.016,s,scene,scene)
	expect(rig.near_cover and c.position.z<2.2,"camera collision")
	scene.barrier=false
	for n in 48:
		rig.advance(.016,s,scene,scene)
	expect(c.position.z>8. and not rig.near_cover,"camera recovery")
	bank.update(.1,c.position,[s],0.,false,false,[])
	var idle:float=bank.streams.idle.pitch_scale
	s.speed=10.
	s.loading=3.
	for n in 30:
		s.belts+=Vector2.ONE*.166
		bank.update(.016,c.position,[s],1.,true,false,[])
	expect(bank.streams.idle.pitch_scale>idle*1.35,"engine response")
	expect(bank.streams.ford.volume_db>-31.,"ford audio")
	var game_clock:=bank.clock
	bank.report({"kind":"hit","victim":2,"p":c.position+Vector3.FORWARD*201.,"damage":{"through":true}},[s])
	bank.hold(true)
	bank.update(1.0,c.position,[s],0.,false,false,[])
	expect(bank.clock==game_clock and bank.emitted==0 and bank.staged.size()==1,"pause")
	bank.hold(false)
	bank.update(.25,c.position,[s],0.,false,false,[])
	expect(bank.staged.size()==1,"propagation delay")
	bank.update(.4,c.position,[s],0.,false,false,[])
	expect(bank.staged.is_empty() and bank.emitted==1,"cue dispatch")
	s.loading=0.
	bank.update(.01,c.position,[s],0.,false,false,[])
	expect(bank.emitted==2,"reload click")
	bank.set_master(0.)
	bank.report({"kind":"fire","id":0,"p":Vector3.ZERO},[s])
	expect(bank.emitted==2 and bank.streams.drive.volume_db<-60.,"mute")
	bank.spot("hiss",Vector3.ZERO)
	bank.begin(s,true)
	expect(bank.staged.is_empty() and bank.motors.is_empty(),"restart")
	bank.clear()
	print("DIRECTOR ",count-failures,"/",count)
	quit(1 if failures>0 else 0)
