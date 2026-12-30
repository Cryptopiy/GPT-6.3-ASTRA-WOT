extends SceneTree
const Map=preload("res://director/atlas.gd")
const World=preload("res://valley/land.gd")
var flaws:=0
var checks:=0
var ordered:=Vector2.INF
func expect(value:bool,msg:String)->void:
	checks+=1
	if not value:
		print("FAILED ",msg)
		flaws+=1
func order(p:Vector2)->void:ordered=p
func _init()->void:
	var land:=World.new()
	var m:=Map.new()
	m.setup(land)
	expect(m.map!=null and m.map.get_width()>=1024,"cartography")
	var frame:=Rect2(60.,100.,660.,660.)
	for z in 4:
		var pin:=frame.get_center()+Vector2(97.,-83.)
		var q:=m.map_to_world(frame,pin)
		m.enlarge(1,frame,pin)
		expect(m.map_to_world(frame,pin).distance_to(q)<.002,"zoom anchor")
		for i in 25:
			var pt:=Vector2(i*22.+80.,i*18.+134.)
			expect(m.project(frame,m.map_to_world(frame,pt)).distance_to(pt)<.001,"projection")
	var units:=[{"id":0,"team":0,"live":true,"pose":Transform3D(Basis.IDENTITY,Vector3(0.,4.,260.))},{"id":1,"team":0,"live":true,"pose":Transform3D(Basis.IDENTITY,Vector3(6.,1.,260.))}]
	m.start()
	m.begin(frame.get_center(),0)
	m.move(frame.position,frame)
	m.lift(frame.position,frame,self,land,units)
	expect(m.stops.is_empty(),"drag cannot set waypoint")
	var stops:=[Vector2(-345.,0.),Vector2(-330.,-225.),Vector2(0.,-215.),Vector2(330.,-215.)]
	for i in 4:
		m.place(stops[i],0 if i==0 else 2,self,land,units)
		expect(m.stops.size()==i+1 and not m.unsafe,"stage "+str(i))
	print("route ",m.left," points ",m.path.size())
	expect(m.left>1120. and m.left<2500.,"path via west")
	m.place(Vector2(30.,-115.),1,self,land,units)
	expect(ordered.is_finite() and m.stops.size()==4,"independent ally")
	for v in stops:
		var t:=Transform3D(Basis.IDENTITY,Vector3(v.x,0.,v.y))
		units[0].pose=t
		expect(not m.step(1.,land,units,ordered).is_empty(),"advance")
	expect(m.stops.is_empty() and m.left==0.,"arrived")
	m.clear(self)
	expect(not ordered.is_finite(),"cancel all")
	print("PAPER ",checks-flaws,"/",checks)
	quit(1 if flaws else 0)
