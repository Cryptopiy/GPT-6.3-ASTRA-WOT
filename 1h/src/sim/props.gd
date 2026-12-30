extends RefCounted
## Small interactive scenery, queried through a spatial index rather than scanning the forest.
const Gun=preload("res://sim/gunnery.gd")
const GRID:=12.
var all:Array[Dictionary]=[]
var bins:Dictionary={}
var broken:Array[Dictionary]=[]
var poles:Array[int]=[]
var sequence:=0

func register(kind:String,at:Vector3,dimensions:Vector3,yaw:=0.,variant:=0,scale_factor:=1.)->int:
	var idx:=all.size()
	var pose:=Transform3D(Basis(Vector3.UP,yaw),at)
	var half:=dimensions*.5
	var center:=pose.translated_local(Vector3.UP*half.y)
	var item:={"id":idx,"kind":kind,"pose":pose,"box":center,"half":half,"origin":Vector2(at.x,at.z),"scale":scale_factor,"variant":variant,"broken":false,"yaw":yaw,"direction":Vector2.ZERO,"serial":0}
	all.append(item)
	if kind=="pole":poles.append(idx)
	var r:=Vector2(half.x,half.z).length()
	var lo:=Vector2i(((item.origin-Vector2.ONE*r)/GRID).floor())
	var hi:=Vector2i(((item.origin+Vector2.ONE*r)/GRID).floor())
	for i in range(lo.x,hi.x+1):
		for j in range(lo.y,hi.y+1):
			var key:=Vector2i(i,j)
			if not bins.has(key):bins[key]=[]
			bins[key].append(idx)
	return idx

func windows(ob:Dictionary)->void:
	var dim:Vector3=ob.size
	var by:=dim.y/6.
	for side in [0.,PI,PI*.5,-PI*.5]:
		var front:=absf(sin(side))<.5
		var face:=Basis(Vector3.UP,ob.yaw+side)
		var width:=dim.x if front else dim.z
		var thickness:=dim.z if front else dim.x
		for i in [-1,0,1]:
			for level in 2:
				if level==0 and ((front and i==0) or ob.theme==3 or (ob.theme==1 and not front and i==1)):continue
				if level==1 and ob.theme==3:continue
				var height:float=(1.604 if level==0 else 1.675)-.086
				var y:float=1.87 if level==0 else 4.463
				var p:Vector3=ob.base+face*Vector3(i*width*.298,(y-height*.5)*by,thickness*(.5+.0095))
				register("pane",p,Vector3(1.144*width/(12. if front else 10.),height*by,.043),ob.yaw+side)

func reset()->void:
	for item in broken:
		item.broken=false
		item.direction=Vector2.ZERO
		item.serial=0
	broken.clear()
	sequence+=1

func near(p:Vector2,r:float)->Array:
	var low:=Vector2i(((p-Vector2.ONE*r)/GRID).floor())
	var high:=Vector2i(((p+Vector2.ONE*r)/GRID).floor())
	if low==high:return bins.get(low,[])
	var lookup:={}
	for x in range(low.x,high.x+1):
		for y in range(low.y,high.y+1):
			for idx in bins.get(Vector2i(x,y),[]):lookup[idx]=true
	return lookup.keys()

func trace(a:Vector3,b:Vector3,hit:Dictionary)->void:
	var lo:=Vector2(a.x,a.z)
	var end:=Vector2(b.x,b.z)
	var steps:=maxi(1,ceili(lo.distance_to(end)/10.))
	var delta:=end-lo
	for i in steps:
		if float(i)/steps>hit.get("t",Gun.MISS):break
		var from:=lo+delta*(float(i)/steps)
		var mid:=from+delta*(.5/steps)
		for idx in near(mid,delta.length()/(2.*steps)):
			var item:Dictionary=all[idx]
			if item.broken or minf(a.y,b.y)>item.box.origin.y+item.half.y or maxf(a.y,b.y)<item.pose.origin.y:continue
			var last:float=hit.get("t",Gun.MISS)
			Gun.test_box(a,b,item.box,item.half,Gun.Zone.WALL,hit)
			if hit.get("t",Gun.MISS)<last:
				hit.prop=idx
				hit.erase("obstacle")

func smash(idx:int,dir:Vector2)->bool:
	var item:=all[idx]
	if item.broken:return false
	sequence+=1
	item.broken=true
	item.serial=sequence
	item.direction=dir.normalized() if dir.length_squared()>.0001 else Vector2.UP
	broken.append(item)
	return true

func blast(p:Vector3,radius:float,impulse:Vector2)->int:
	var pos:=Vector2(p.x,p.z)
	var n:=0
	for idx in near(pos,radius):
		var item:=all[idx]
		if item.broken:continue
		var origin:Vector3=item.box.origin
		var eff:=1.
		if item.kind=="tree":eff=.44
		if item.kind=="shed":eff=.7
		if item.kind=="pole":eff=.69
		if item.kind=="pane":
			# A pane on the far side of the building is shielded.
			if (p-origin).dot(item.box.basis.z)<-.56:continue
		var d:Vector3=item.box.affine_inverse()*p
		if d.distance_to(d.clamp(-item.half,item.half))<=radius*eff:
			if smash(idx,item.origin-pos+impulse*.32):n+=1
	return n

func ram(p:Vector2,direction:Vector2,speed:float)->float:
	if speed<.12:return 0.
	var drag:=0.
	for idx in near(p,1.83):
		var item:=all[idx]
		if item.broken or item.kind=="pane":continue
		var local:Vector2=(p-item.origin).rotated(item.yaw)
		var half:=Vector2(item.half.x,item.half.z)
		if local.distance_squared_to(local.clamp(-half,half))>2.66:continue
		if not smash(idx,direction):continue
		var inertia:float={"tree":.32,"shed":.42,"pole":.166,"fence":.057,"sign":.07,"gate":.078,"fruit":.078,"cart":.23,"skip":.32,"bags":.18,"timber":.23}.get(item.kind,.04)
		drag+=inertia*clampf(6./maxf(1.,speed),.46,1.56)
	return minf(drag,.7)
