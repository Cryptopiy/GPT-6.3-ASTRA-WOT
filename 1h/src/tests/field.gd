extends SceneTree
const Field=preload("res://sim/field.gd")
const Gun=preload("res://sim/gunnery.gd")
var failures:=0
var passes:=0
func check(ok:bool,label:String):
	if ok:passes+=1
	else:
		push_error(label)
		failures+=1
func _init():
	var start:=Time.get_ticks_msec()
	var f=Field.new()
	print("navigation: ",Time.get_ticks_msec()-start," ms, shapes ",f.pieces.size())
	for p in [Vector2(0,168),Vector2(-146,133),Vector2(185,-59),Vector2(28,-176),Vector2(217,200),Vector2(-200,-220)]:
		var path=f.route(p,Field.POINT)
		check(path.size()>3,"found path from %s"%p)
		for i in range(1,path.size()):
			for fraction in [0.0,0.25,0.5,0.75,1.0]:
				var pos:Vector2=path[i-1].lerp(path[i],fraction)
				check(f.free_at(pos,2.0),"free %s"%pos)
	for ob in f.pieces:
		check(not f.free_at(ob.origin,1.8),"inside %s"%ob.kind)
		var top:Vector3=ob.base+Vector3(0,25,0)
		var hit=f.trace(top,top-Vector3(0,30,0),true)
		check(hit.get("zone",-1)==Gun.Zone.WALL,"over roof %s"%ob.kind)
	var a:=Field.ground(Vector2(0,150))+Vector3.UP*2
	for z in [108,72,42,0,-10]:
		var b:=Field.ground(Vector2(0,z))+Vector3.UP*2
		var v=f.trace(a,b)
		print("from start to ",z," hit ",v.get("point","clear"))
	check(f.trace(Vector3(-60,2,19),Vector3(2,2,19)).get("zone",-1)==Gun.Zone.WALL,"building")
	check(f.trace(Vector3(0,7,0),Vector3(0,-3,0),true).get("zone",-1)==Gun.Zone.GROUND,"ground")
	check(f.trace(Vector3(-40,25,0),Vector3(40,25,0)).is_empty(),"sky")
	check(not f.trace(Vector3(86,2,91),Vector3(40,2,91)).is_empty(),"hill")
	print("FIELD ",passes,"/",passes+failures)
	quit(1 if failures>0 else 0)
