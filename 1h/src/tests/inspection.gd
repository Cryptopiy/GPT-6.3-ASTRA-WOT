extends SceneTree
## Offline diagnostic of the actual game triangles. No display or render driver.
## It intentionally omits shaders, post effects, markings, sky and vegetation.
const Field=preload("res://sim/field.gd")
const Valley=Field.Valley
const Car=preload("res://view/vehicle.gd")
const Tank=preload("res://sim/unit.gd")
const W:=880
const H:=495
var img:Image
var zbuffer:=PackedFloat32Array()
var view:=Transform3D()
var focal:=780.
var cached:={}
var sunlight:=Vector3(-.52,.79,.34).normalized()
var field:Field
var count:=0

func _initialize():call_deferred("run")
func run():
	if not "--iv-check" in OS.get_cmdline_user_args():
		quit(1)
		return
	if "--areas" in OS.get_cmdline_user_args():
		field=Field.new()
		site(1,Vector3(46,35,-215),Vector3(-3,2,-298))
		site(2,Vector3(264,42,53),Vector3(304,2,-9))
		site(3,Vector3(-257,34,65),Vector3(-295,1,-14))
		site(4,Vector3(-35,20,342),Vector3(3,1,295))
	else:
		for k in 2:
			var t:=Tank.new(0,0,Vector2.ZERO,0.)
			t.configure_crew(k)
			t.position=Vector3.ZERO
			t.normal=Vector3.UP
			t.drive.turret=.04 if k==0 else -.17
			t.drive.elevation=.046
			t.update_pose()
			var car:=Car.new()
			root.add_child(car)
			car.make(t)
			var suffix:="_a" if k==0 else "_b"
			for i in 2:
				start(Vector3(4.3,4.65,8.32) if i==0 else Vector3(-6.37,3.71,-7.65),Vector3(0,1.49,0),755.)
				for label in ["hull","pack","tower","basket","gun"]:
					var xf:Transform3D=t.deck if label in ["hull","pack"] else (t.bore if label=="gun" else t.turret)
					mesh(label+suffix,xf)
				for s in [-1.,1.]:
					var x:float=s*1.306
					for j in 5:mesh("wheel"+suffix,Transform3D(Basis.IDENTITY,Vector3(x,.479,-1.905+j*.96)))
					for j in 2:mesh("idler"+suffix,Transform3D(Basis.IDENTITY,Vector3(x,.713,-2.56+j*5.12)))
					for j in car.count:
						var l:float=j*car.loop_length/car.count
						var q:Vector2=car._sample_track(l)
						var v:Vector2=(car._sample_track(l+.087)-car._sample_track(l-.087)).normalized()
						var r:=Basis(Vector3.RIGHT,Vector3(0,-v.x,v.y),Vector3(0,-v.y,-v.x))
						mesh("shoe",Transform3D(r,Vector3(x,q.y,q.x)))
				finish("kit"+suffix+str(i))
			car.queue_free()
	quit()

func start(eye:Vector3,center:Vector3,scale_m:float):
	img=Image.create(W,H,false,Image.FORMAT_RGB8)
	img.fill(Color("a8a99d"))
	zbuffer.resize(W*H)
	zbuffer.fill(INF)
	focal=scale_m
	view=Transform3D(Basis.looking_at(center-eye,Vector3.UP),eye).affine_inverse()
	count=0

func finish(tag:String):
	print(tag," ",count," faces")
	var err:=img.save_png("res://../inspect_"+tag+".png")
	assert(err==OK)

func _project(p:Vector3)->Vector3:
	var q:=view*p
	var k:=focal/maxf(.05,-q.z)
	return Vector3(W*.5+q.x*k,H*.5-q.y*k,-q.z)

func _triangle(v:Vector3,w:Vector3,t:Vector3,c:Color):
	if v.z<.1 or w.z<.1 or t.z<.1:return
	var a:=Vector2(v.x,v.y)
	var b:=Vector2(w.x,w.y)
	var d:=Vector2(t.x,t.y)
	var u:=b-a
	var e:=d-a
	var determinant:=u.cross(e)
	if absf(determinant)<.045:return
	var lo:=Vector2i((a.min(b).min(d)).floor()).max(Vector2i.ZERO)
	var hi:=Vector2i((a.max(b).max(d)).ceil()).min(Vector2i(W,H))
	if hi.x<=lo.x or hi.y<=lo.y:return
	var da:=e.y/determinant
	var db:=-u.y/determinant
	count+=1
	for y in range(lo.y,hi.y):
		var sample:=Vector2(lo.x+.5,y+.5)-a
		var m:=sample.cross(e)/determinant
		var n:=u.cross(sample)/determinant
		for x in range(lo.x,hi.x):
			if m>=-.00003 and n>=-.00003 and m+n<1.00003:
				var z:=1./((1.-m-n)/v.z+m/w.z+n/t.z)
				var idx:=y*W+x
				if z<zbuffer[idx]:
					zbuffer[idx]=z
					img.set_pixel(x,y,c)
			m+=da
			n+=db

func mesh(label:String,xf:Transform3D):
	if not cached.has(label):
		var f:=FileAccess.open("res://art/geo/"+label+".bin",FileAccess.READ)
		var pts:=f.get_32()
		var indices:=f.get_32()
		var raw:=f.get_32()
		var bytes:=f.get_buffer(f.get_length()-12).decompress(raw,FileAccess.COMPRESSION_DEFLATE)
		cached[label]=[bytes.slice(0,pts*12).to_vector3_array(),bytes.slice(pts*12,pts*24).to_vector3_array(),bytes.slice(pts*32,pts*48).to_color_array(),bytes.slice(pts*48,pts*48+indices*4).to_int32_array()]
	var data:Array=cached[label]
	var pts:PackedVector3Array=data[0]
	var normals:PackedVector3Array=data[1]
	var colors:PackedColorArray=data[2]
	var indices:PackedInt32Array=data[3]
	var projected:=PackedVector3Array()
	projected.resize(pts.size())
	for i in pts.size():projected[i]=_project(xf*pts[i])
	for j in range(0,indices.size(),3):
		var i:=indices[j]
		var n:Vector3=xf.basis*normals[i]
		var light:=.57+.657*maxf(0.,n.normalized().dot(sunlight))
		_triangle(projected[i],projected[indices[j+1]],projected[indices[j+2]],colors[i]*light)

func site(k:int,eye:Vector3,focus:Vector3):
	start(eye,focus,560.)
	var at:=Vector2i(Field.flat(focus)/Field.PATCH)
	for j in range(-86,86):
		for i in range(-86,86):
			var q:=Vector2(at+Vector2i(i,j))*Field.PATCH
			var h:=field.surface(q.x,q.y)
			var normal:=field.surface_normal(q.x,q.y)
			var road:=Field.lane(q.x,q.y)
			var c:=Color("b5a186") if road<3.42 else Color("797d55")
			if q.distance_to(Valley.PLACES[2])<65. and road>3.5:c=Color("998c73")
			if Field.wet(q):c=Color("4d818d")
			c*=.46+.66*maxf(.0,normal.dot(sunlight))
			var v:=_project(field.sit(q))
			var b:=_project(field.sit(q+Vector2.RIGHT*Field.PATCH))
			var d:=_project(field.sit(q+Vector2.ONE*Field.PATCH))
			var e:=_project(field.sit(q+Vector2.DOWN*Field.PATCH))
			_triangle(v,b,d,c)
			_triangle(v,d,e,c)
	for ob in field.pieces:
		if ob.base.distance_to(focus)>111.:continue
		var kind:String=ob.kind
		var scale_v:=Vector3.ONE
		match kind:
			"house":
				kind+=str(ob.theme)
				scale_v=ob.size/Vector3(12,6,10)
			"wall":scale_v=ob.size/Vector3(12,1.62,.83)
			"crate":scale_v=ob.size/Vector3(4,1.45,2)
			"rock":
				kind="rock1"
				scale_v=ob.size*Vector3(.577,1.04,.612)
		mesh(kind,Transform3D(Basis(Vector3.UP,ob.yaw).scaled_local(scale_v),ob.base))
	if k==1:
		for j in range(-9,9):mesh("rails",Transform3D(Basis.IDENTITY,Vector3(6.+12.*j,.87,Valley.LINE)))
	for ob in field.props.all:
		if ob.pose.origin.distance_to(focus)>80. or ob.kind in ["tree","pane"]:continue
		mesh(ob.kind,ob.pose)
	finish("sector"+str(k))
