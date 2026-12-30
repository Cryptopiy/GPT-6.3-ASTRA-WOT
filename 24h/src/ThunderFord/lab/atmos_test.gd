extends SceneTree
const Screen=preload("res://vfx/atmosphere.gd")
var count:=0
var fails:=0
class Patch:
	func wet(p:Vector2)->bool:return p.x>0
func expect(value:bool,name:String)->void:
	count+=1
	if not value:
		printerr("FAILED ",name)
		fails+=1
func _initialize()->void:call_deferred("run")
func run()->void:
	var cam:=Camera3D.new()
	root.add_child(cam)
	cam.position=Vector3(1.,3.,11.)
	var fx:=Screen.new()
	root.add_child(fx)
	fx.build(1)
	var dirt:=Patch.new()
	var bodies:=[]
	for i in 6:
		bodies.append({"active":true,"type":i%2,"id":i,"pose":Transform3D(Basis.IDENTITY,Vector3((i%3-1)*11.,.0,-i*13.)),"speed":11.,"blaze":0.,"live":true,"faults":{}})
	var fog:=[{"p":Vector3(1.,2.,-18.),"r":6.,"life":3.}]
	var rounds:=[{"p":Vector3(.1,1.5,-40.),"v":Vector3(0.,4.,-220.)}]
	fx.tick(.016,cam,bodies,fog,rounds,dirt,false)
	expect(fx.arrays.size()==4,"materials")
	expect(fx.counts[0]+fx.counts[1]>0 and fx.counts[2]>0 and fx.counts[3]>0,"visible")
	fx.on_event({"kind":"fire","id":0,"dir":Vector3.FORWARD,"p":Vector3(0,2.3,-4.)})
	fx.on_event({"kind":"wreck","id":1,"p":Vector3(1,2.3,-14.)})
	expect(fx.light.light_energy>.5,"muzzle light")
	bodies[1].live=false
	var largest:=0
	var start:=Time.get_ticks_msec()
	for i in 160:
		if i<65:
			fx.on_event({"kind":"hit","p":Vector3(i%8,2.,-24.),"n":Vector3.UP,"ammo":i%2,"victim":3 if i%3==0 else -1,"mat":["wood","water","stone"][i%3]})
			fx.breakage(Vector3(1,2,-25.),"glass")
		fx.tick(.01667,cam,bodies,fog,rounds,dirt,i%3==2)
		largest=maxi(largest,fx.cloud_list.size())
		expect(fx.shards.size()<=284 and fx.cloud_list.size()<=489,"limits")
		for j in 4:expect(fx.arrays[j].visible_instance_count<=Screen.CAP[j],"slots")
	print("Stress 160 frames in ",Time.get_ticks_msec()-start," ms, max clouds ",largest)
	expect(fx.light.light_energy<.001,"fade")
	fx.reset()
	expect(fx.shards.is_empty() and fx.burning.is_empty() and fx.cloud_list.is_empty(),"clear")
	for j in 4:expect(fx.arrays[j].visible_instance_count==0,"clear instance")
	print("ATMOS ",count-fails,"/",count)
	quit(1 if fails>0 else 0)
