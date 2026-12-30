extends Node3D
## A building is split into panels, braces, rafters, purlins and roof sheets.
## Each section keeps its dimensions throughout the fall. Only the pose and
## the support point change. Geometry is instanced once per damaged building.
const Land=preload("res://valley/land.gd")
const S=preload("res://valley/scenery.gd")
const MAX_SITES:=38
const CORE:=Color("594330")
const LIGHT_WOOD:=Color("907451")
const SLATE:=Color("5b6264")
const TILE:=Color("824632")
const PALE:=Color("b09b79")

class Piece:
	var start:Vector3
	var end:Vector3
	var initial:Quaternion
	var final:Quaternion
	var size:Vector3
	var shade:Color
	var delay:float
	var duration:float
	var slot:int
	var pivot:Vector3
	var mode:int
	var bank:MultiMesh
	var hop:float
	var pose:Transform3D

var _world:Land
var _active:Array[Piece]=[]
var _sites:Array[MultiMeshInstance3D]=[]
var _rng:=RandomNumberGenerator.new()
var _box:BoxMesh
var _bits:Array[Piece]=[]
var _batch:MultiMesh
var _center:Vector3
var _base:Basis
var _push:Vector3
var _w:float
var _d:float
var _h:float
var _low:float
var _impact:Vector3
var _near:=true
var _large:=false
var _roof_id:=8.
var _wall_id:=10.

func setup(ground:Land,paint:ShaderMaterial)->void:
	_world=ground
	_box=BoxMesh.new()
	_box.size=Vector3.ONE
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://valley/fragments.gdshader")
	if paint:
		mat.set_shader_parameter("tile",paint.get_shader_parameter("tile"))
		mat.set_shader_parameter("grain",paint.get_shader_parameter("grain"))
	_box.material=mat

func clear()->void:
	_active.clear()
	_bits.clear()
	_batch=null
	for site in _sites:
		site.visible=false
		site.queue_free()
	_sites.clear()

func _noise(span:float)->float:
	return _rng.randf_range(-span,span)

func _extent(b:Basis,dim:Vector3)->float:
	return .5*(absf(b.x.y)*dim.x+absf(b.y.y)*dim.y+absf(b.z.y)*dim.z)

func _piece(local:Vector3,size:Vector3,turn:Basis,fallen:Basis,color:Color,shift:Vector3,start:float,layer:float,mode:int,hinge:=Vector3.ZERO)->void:
	var part:=Piece.new()
	part.slot=_bits.size()
	part.size=size
	part.bank=_batch
	part.mode=mode
	part.start=_center+_base*local
	part.initial=(_base*turn).get_rotation_quaternion()
	var slope:=.12 if mode!=2 else .20
	var stop:=Basis.from_euler(Vector3(_noise(slope),_noise(.26),_noise(slope)))*_base*fallen
	part.final=stop.get_rotation_quaternion()
	part.end=part.start+_base*shift+_push*_rng.randf_range(.18,1.14)
	part.pivot=_base*hinge
	var point:=Vector2(part.end.x,part.end.z)
	part.end.y=_world.height(point)+_extent(stop,size)+layer+.013
	var v:=_rng.randf_range(.77,1.07)
	part.shade=Color(color.r*v,color.g*v,color.b*v,1.)
	# Progression travels from the impact side to the opposite bearing wall.
	part.delay=start+clampf(part.start.distance_to(_impact)*.029,0.,.43)+_rng.randf_range(0.,.072)
	part.duration=clampf(sqrt(maxf(.4,part.start.y-part.end.y)*2./9.81),.38,1.26)*_rng.randf_range(.94,1.15)
	if mode==2:
		part.duration*=.82
	elif hinge!=Vector3.ZERO:
		part.duration*=1.27
	part.hop=_rng.randf_range(.035,.17)
	_bits.append(part)

func _wall(side:float,gable:bool,wall:Color,brick:bool)->void:
	var normal:=Vector3(side,0,0) if gable else Vector3(0,0,side)
	var width:=_d if gable else _w
	var distance:=_w if gable else _d
	var u:=Vector3.UP.cross(normal)
	var frame:=Basis(u,Vector3.UP,normal)
	var n:=clampi(roundi(width*2./1.55),3,10)
	var step:=width*2./n
	var wall_center:=normal*distance
	var axis:=frame.x
	var flip:=1. if (_base*normal).dot(_push)>.26 else -1.
	var flat:=Basis(axis,flip*PI*.5)*frame
	for i in n:
		var x:float=(i+.5)*step-width
		var line:=wall_center+u*x
		var high:=_low
		if gable:high+=(_h-_low)*maxf(0.,1.-(absf(x)+step*.28)/width)
		var toward:=flip
		if _rng.randf()<.24:toward=-toward
		var finish:=Basis(axis,toward*PI*.5)*frame
		var tracks:=2 if high>4.7 or brick else 1
		var cut:=high*_rng.randf_range(.42,.58)
		for row in tracks:
			var height:=high if tracks==1 else (cut if row==0 else high-cut)
			var y:=height*.5+(cut if row>0 else 0.)
			var center:=line+Vector3.UP*y
			var shift:=normal*toward*height*_rng.randf_range(.27,.57)+u*_noise(.46)
			var delay:=.026+row*.084
			var pile:=_rng.randf_range(.0,.13)+row*.087
			var depth:=.29 if brick else .132
			var dims:=Vector3(step*.985,height*.997,depth)
			_piece(center,dims,frame,finish,wall,shift,delay,pile,1 if brick else 0,Vector3.DOWN*height*.5)
		var post:=line-u*(step*.46)+normal*.08
		var beam_height:=_low*_rng.randf_range(.73,1.)
		_piece(post+Vector3.UP*beam_height*.5,Vector3(.149,beam_height,.17),frame,flat,CORE,normal*flip*beam_height*.42,.122,.11,0,Vector3.DOWN*beam_height*.5)
		if i%2==0:
			var nub:=_rng.randf_range(.17,.87)
			_piece(post+Vector3.UP*nub*.5,Vector3(.204,nub,.212),frame,frame,CORE,-normal*.11,.08,0.,0)
	var diagonal:=Basis(normal,.48*side)*frame
	_piece(wall_center+Vector3.UP*_low*.54+normal*.114,Vector3(width*1.15,.106,.124),diagonal,Basis(Vector3.UP,.1)*frame,CORE,normal*.38,.19,.19,0)

func _roof(side:float,cover:Color)->void:
	var d:=_d+.36
	var slope:=(_h-_low)/_d
	var pitch:=atan(slope)*side
	var length:=d*sqrt(1.+slope*slope)
	var frame:=Basis(Vector3.RIGHT,pitch)
	var n:=clampi(ceili(_w*2./1.08),6,15)
	var width:=(_w*2.+.64)/float(n)
	for i in n:
		var along:float=(i-(n-1)*.5)*width
		var pos:=Vector3(along,_h-d*slope*.5,side*d*.5)
		var turn:=Basis.from_euler(Vector3(_noise(.25),_noise(.28),_noise(.13)))
		var shift:=Vector3(_noise(.52),0.,-side*_rng.randf_range(.08,.68))
		var delay:=.012+absf(along)*.012
		var height:=_rng.randf_range(.14,.37)
		_piece(pos,Vector3(width*.986,.12,length),frame,turn,cover,shift,delay+.048,height+.12,2)
		_piece(pos+Vector3(-width*.475,-.105,0),Vector3(.117,.178,length+.12),frame,turn,CORE,shift,delay,height,0)
	var edge:=Vector3(0.,_low-.24,side*d)
	for i in 2:
		var dir:float=(-1. if i==0 else 1.)
		_piece(edge+Vector3(dir*_w*.5,0.,0.),Vector3(_w+.32,.19,.14),frame,Basis(Vector3.UP,_noise(.44)),LIGHT_WOOD,Vector3(dir*.2,0.,side*.5),.1,.16,0)

func destroy(q:S,push:Vector3,visible_now:bool,point:Vector3)->void:
	_rng.seed=925423+q.id*317
	_center=Vector3(q.p.x,q.y,q.p.y)
	_base=Basis(Vector3.UP,q.yaw)
	_push=push
	_impact=point
	if _impact.distance_squared_to(_center)<.06:_impact=_center-_push*minf(q.size.x,q.size.y)
	_w=q.size.x
	_d=q.size.y
	_h=q.h
	_low=_h-minf(_h*.42,_d*.72)
	_near=visible_now
	_large=q.kind!=S.SHED
	var home:=q.kind==S.HOUSE
	_roof_id=[7.,8.,7.,9.][q.style%4] if home else [8.,7.,9.][q.style%3]
	_wall_id=[0.,3.,2.,1.][q.style%4] if home else [10.,12.,11.][q.style%3]
	var wall:=PALE if home else (LIGHT_WOOD if q.style%2==0 else Color("68533d"))
	var cover:=TILE if (home and q.style%2==0) or (not home and q.style%3==1) else SLATE
	if _sites.size()>=MAX_SITES:
		var discard:MultiMeshInstance3D=_sites.pop_front()
		for j in range(_active.size()-1,-1,-1):
			if _active[j].bank==discard.multimesh:_active.remove_at(j)
		discard.visible=false
		discard.queue_free()
	var site:=MultiMeshInstance3D.new()
	_batch=MultiMesh.new()
	_batch.transform_format=MultiMesh.TRANSFORM_3D
	_batch.use_colors=true
	_batch.use_custom_data=true
	_batch.mesh=_box
	site.name="Fallen_%d"%q.id
	site.multimesh=_batch
	site.visibility_range_end=262.
	_sites.append(site)
	add_child(site)
	_bits.clear()
	for s:float in [-1.,1.]:
		_wall(s,false,wall,home)
		_wall(s,true,wall,home)
		_roof(s,cover)
		_piece(Vector3(s*_w*.5,_h-.15,0.),Vector3(_w+.15,.22,.18),Basis.IDENTITY,Basis(Vector3.UP,_noise(.37)),CORE,Vector3(_noise(.42),0.,_noise(.74)),.103,.47,0)
	# Short nonuniform secondary fragments interrupt the silhouette.
	for j in (30 if _large else 21):
		var lengths:=Vector3(_rng.randf_range(.25,1.35),.12,_rng.randf_range(.13,.29))
		if home:lengths=Vector3(_rng.randf_range(.2,.83),_rng.randf_range(.17,.38),.4)
		var start:=Vector3(_noise(_w),_rng.randf_range(.86,_low),_noise(_d))
		var turn:=Basis.from_euler(Vector3(_noise(.34),_noise(PI),_noise(.28)))
		_piece(start,lengths,turn,turn,wall,Vector3(_noise(2.15),0.,_noise(2.15)),.11,_rng.randf_range(.013,.27),1 if home else 0)
	_batch.instance_count=_bits.size()
	for part in _bits:
		_batch.set_instance_color(part.slot,part.shade)
		var texture_id:=_roof_id if part.mode==2 else _wall_id
		if minf(part.size.x,part.size.z)<.23 and maxf(part.size.x,part.size.y)<.42:texture_id=10.
		elif minf(part.size.x,part.size.z)<.23 and part.size.y<.23:texture_id=11.
		elif part.mode==1 and part.size.y<.62:texture_id=5.
		_batch.set_instance_custom_data(part.slot,Color(part.size.x,part.size.y,part.size.z,texture_id))
		if _near:
			part.pose=Transform3D(Basis(part.initial).scaled_local(part.size),part.start)
			_batch.set_instance_transform(part.slot,part.pose)
			_active.append(part)
		else:
			_batch.set_instance_transform(part.slot,Transform3D(Basis(part.final).scaled_local(part.size),part.end))
	_bits.clear()

func step(dt:float)->void:
	for j in range(_active.size()-1,-1,-1):
		var p:=_active[j]
		p.delay-=dt
		if p.delay>0.:continue
		var t:float=-p.delay/p.duration
		var u:=minf(t,1.)
		var weight:=u*u*(1.48-.48*u)
		var rotation:=Basis(p.initial.slerp(p.final,weight))
		var at:=p.start.lerp(p.end,weight)
		if p.pivot!=Vector3.ZERO:
			# The lower edge of a wall stays planted until it tears away.
			var pin:=p.start+p.pivot-rotation*(Basis(p.initial).inverse()*p.pivot)
			at=pin.lerp(at,smoothstep(.06,.92,u))
		else:
			at.y=lerpf(p.start.y,p.end.y,u*u)
		if t>=1.:
			var bounce:=clampf((t-1.)*3.65,0.,1.)
			at=p.end+Vector3.UP*(4.*p.hop*bounce*(1.-bounce))
			if bounce>=1.:_active.remove_at(j)
		p.pose=Transform3D(rotation.scaled_local(p.size),at)
		p.bank.set_instance_transform(p.slot,p.pose)
