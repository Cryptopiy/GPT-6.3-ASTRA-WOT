extends SceneTree
## godot --headless --path . --script res://lab/wake_check.gd
## Uses the supplied river survey. The optional atlas is never written or replaced.
const FX = preload("res://vfx/atmosphere.gd")
const Prints = preload("res://valley/prints.gd")
const Workshop = preload("res://valley/workshop.gd")
const Land = preload("res://valley/land.gd")
const Vehicle = preload("res://forces/vehicle.gd")
const STEP := 1./60.
const WAKE := FX.Source.WAKE
const DUST := FX.Source.DUST

class Film:
	# The thin strip between the water plane and Land.wet's threshold.
	func height(_at:Vector2)->float:return -.01
	func wet(_at:Vector2)->bool:return false

class Meter extends FX:
	var area:=0.
	var valid:=true
	func _card(idx:int,p:Vector3,xx:Vector3,yy:Vector3,shade:Color)->void:
		var before:=counts[idx]
		super(idx,p,xx,yy,shade)
		if counts[idx]==before:return
		valid=valid and p.is_finite() and absf(xx.cross(yy).dot(forward))>1e-8
		area+=xx.cross(yy).length()*shade.a

var land := Land.new()
var fx := Meter.new()
var marks := Prints.new()
var cam := Camera3D.new()
var checks := 0
var failures := 0

func _initialize()->void:call_deferred("run")

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func _setup()->void:
	root.add_child(cam)
	root.add_child(fx)
	root.add_child(marks)
	marks.setup(land,Workshop.new(),1)
	if FileAccess.file_exists("res://vfx/clouds.dat"):
		fx.build(1)
		return
	# Source-only build: submit to empty MultiMeshes. Exercise the production
	# sampling, draw and recycle paths without claiming to test texture alpha.
	print("No vfx/clouds.dat: checking simulation and card submissions only")
	for capacity in FX.CAP:
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.instance_count=capacity
		fx.arrays.append(mm)
	fx.light=FX.Pulse.new()
	fx.add_child(fx.light)
	for j in FX.MAX_PUFFS:fx._free.append(FX.Puff.new())
	for j in FX.MAX_SHARDS:fx._spare.append(FX.Shard.new())
	fx.emitted.resize(FX.Source.size())
	fx.reset()

func _reset(q:=1)->void:
	fx.reset()
	marks.clear()
	fx.quality=q
	marks.quality(q)

func _state(x:float,z:float,distance:float,depth:float)->Dictionary:
	return {"id":0,"type":0,"live":true,"blaze":0.,"faults":{"motor":1.},"speed":9.,
		"pose":Transform3D(Basis.IDENTITY,Vector3(x,-depth,z)),"belts":Vector2.ONE*distance,"depth":depth}

func _tick(s:Dictionary,dt:=STEP)->void:
	fx.tick(dt,cam,[s],[],[],land,false)
	marks.tick(dt,cam.position,[s])

func _terrain()->void:
	for model in 2:
		for x:float in [0.,-345.,350.]:
			_reset()
			cam.position=Vector3(x,4.,18.)
			var v:=Vehicle.new(0,model,0,Vector2(x,8.),0.,"player",1)
			v.ground(land,true)
			v.speed=8.
			var valid:=true
			for j in 85:
				v.drive(land,STEP,{"throttle":1.})
				var s:=v.snapshot() # Current builds have no depth field.
				if x==0.:s.depth=1. # Even stale depth cannot turn the deck into a ford.
				var before:=hash(s)
				_tick(s)
				valid=valid and hash(s)==before
				for a in fx.cloud_list:
					if a.source==WAKE:
						valid=valid and a.p.y>=0. and a.p.y<.3 and land.wet(Vector2(a.p.x,a.p.z))
			var wet:=x!=0.
			check(valid and (fx.emitted[WAKE]>0)==wet and (fx.emitted[DUST]>0)!=wet and
				(marks._ripples.used>0)==wet,"vehicle %d, crossing x=%d"%[model,x])
	for start in [Vector2(8.5,9.),Vector2(100.,90.)]:
		_reset()
		cam.position=Vector3(start.x,5.,start.y+12.)
		var v:=Vehicle.new(0,0,0,start,0.,"player",1)
		for j in 45:
			v.p=start+Vector2.UP*(j*.14)
			v.belts=Vector2.ONE*(j*.14)
			v.ground(land,true)
			_tick(v.snapshot())
		check(fx.emitted[WAKE]==0 and fx.shards.is_empty() and marks._ripples.used==0 and
			fx.emitted[DUST]>0,"bridge overhang or dry ground at %s"%start)
	# Outside the ford only the left leading corner touches this sloping bank.
	_reset()
	cam.position=Vector3(333.,3.,33.)
	for j in 15:_tick(_state(333.,25.3-.14*j,.14*j,0.))
	var left:=fx.emitted[WAKE]>0 and marks._ripples.used>0
	for a in fx.cloud_list:
		if a.source==WAKE:left=left and a.p.x<333. and a.p.z<23.
	for r in marks._foam:
		if not r.is_empty():left=left and r.p.x<333. and land.wet(Vector2(r.p.x,r.p.z))
	check(left and not land.wet(Vector2(333.,23.34)),"one wet corner before the axle")
	_reset()
	var film:=Film.new()
	for j in 60:fx.tick(STEP,cam,[_state(333.,25.-.15*j,.15*j,.01)],[],[],film,false)
	check(fx.emitted[DUST]==0 and fx.emitted[WAKE]==0,"no dust in the 25 mm shoreline band")

# Controlled motion beyond the ford. The sign of reported speed stays positive
# in reverse, and the pose advances at 60 Hz even on a faster display.
func _pass(speed:float,depth:float,q:=1,hz:=60,eye:=12.)->Vector2:
	_reset(q)
	cam.position=Vector3(100.,3.,10.+eye)
	var peak:=0.
	var pairs:=0
	var valid:=true
	var drawn:=false
	for j in hz+1:
		var travel:=speed*floorf(60.*j/hz)/60.
		var s:=_state(100.,10.-travel,travel,depth)
		s.velocity=Vector3.FORWARD*speed
		_tick(s,1./hz)
		var sides:=0
		for a in fx.cloud_list:
			if a.source!=WAKE:continue
			valid=valid and a.p.y>=0. and a.p.y<.3
			if a.ridge!=Vector3.ZERO:
				peak=maxf(peak,a.a)
			elif a.time<1./hz:
				var offset:Vector3=a.p-s.pose.origin
				valid=valid and -offset.z*signf(speed)>2. and a.v.x*offset.x>0. and a.v.z*speed<0.
				sides|=1 if offset.x<0. else 2
		if sides==3:pairs+=1
		if sides==1 or sides==2:valid=false
		for m in fx.shards:valid=valid and m.water and m.p.y>0. and m.p.y<.8
		drawn=drawn or fx.counts[0]+fx.counts[1]>0
	var visible:=depth<2.58 and eye<172.
	check(valid and fx.emitted[DUST]==0 and (pairs>0)==visible and drawn==visible and
		(marks._ripples.used>0)==visible,"paired spray v=%s depth=%s q=%d Hz=%d range=%s"%[speed,depth,q,hz,eye])
	if visible:check(not fx.shards.is_empty(),"outward droplets")
	else:check(fx.emitted[WAKE]==0 and fx.shards.is_empty(),"no hidden water emissions")
	return Vector2(fx.emitted[WAKE],peak)

func _sight()->void:
	var weights:=[]
	for optic in [false,true]:
		_reset(2)
		fx.area=0.
		for j in 60:
			var s:=_state(100.-.14*j,8.,.14*j,1.)
			s.pose.basis=Basis(Vector3.UP,PI*.5)
			cam.position=Vector3(s.pose.origin.x,.75,8.)
			cam.look_at(cam.position+Vector3(-3.,-.65,0.))
			fx.tick(STEP,cam,[s],[],[],land,optic)
		weights.append(fx.area)
	check(weights[0]>0. and weights[1]<.2*weights[0],"own spray fades in the sight after a 90 degree turn")
	cam.basis=Basis.IDENTITY

func _interruptions()->void:
	_reset()
	cam.position=Vector3(100.,3.,25.)
	var s:=_state(100.,17.,0.,1.)
	_tick(s)
	s.pose.origin.z-=.14
	s.belts+=Vector2.ONE*.14
	_tick(s)
	var initial:=fx.emitted[WAKE]
	var rings:=marks._ripples.cursor
	for j in 90:_tick(s)
	check(initial==fx.emitted[WAKE] and rings==marks._ripples.cursor and fx.cloud_list.is_empty() and
		fx.shards.is_empty(),"stop with residual belt travel")
	_reset()
	_tick(s)
	_tick(_state(100.,-3.,20.,1.))
	_tick(_state(100.,-4.,21.,1.),0.)
	_tick(_state(100.,-5.,22.,1.),.6)
	s.active=false
	_tick(s)
	s.active=true
	_tick(s)
	check(fx.emitted[WAKE]==0 and marks._ripples.used==0 and fx.shards.is_empty(),"jump, pause, stall, gap")
	_reset()
	for j in 45:
		s=_state(100.,17.-.14*j,.14*j,.4)
		s.depth=3. # Depth alone must work even before the pose catches up.
		_tick(s)
	check(fx.emitted[WAKE]==0 and marks._ripples.used==0,"submerged snapshot with a lagging pose")
	for j in 45:
		s=_state(100.,10.7-.14*j,6.3+.14*j,1.)
		_tick(s)
	initial=fx.emitted[WAKE]
	for j in 150:_tick(s)
	check(initial>0 and fx.emitted[WAKE]==initial and fx.cloud_list.is_empty() and
		fx.shards.is_empty() and marks._ripples.used==0,"wake drains completely at rest")

func _stress()->void:
	_reset(2)
	cam.position=Vector3(82.,3.,30.)
	var bounded:=true
	var nodes:=fx.get_child_count()
	for j in 105:
		var units:=[]
		for id in 9:
			var s:=_state(60.+5.*id,17.-j*.2,j*.2,1.)
			s.id=id
			s.faults={}
			units.append(s)
		if j>=60:
			fx.on_event({"kind":"hit","victim":1,"mat":"metal","p":Vector3(82,1,5),"n":Vector3.UP,"ammo":1})
		fx.tick(STEP,cam,units,[],[],land,false)
		marks.tick(STEP,cam.position,units)
		if j==59:
			check(fx.refused_puffs==0 and fx.refused_shards==0 and fx._spare.size()>40,"reserve before impacts")
		bounded=bounded and fx.cloud_list.size()+fx._free.size()==FX.MAX_PUFFS and fx.shards.size()+fx._spare.size()==FX.MAX_SHARDS
		bounded=bounded and marks._ripples.used<=Prints.RIPPLES and fx.get_child_count()==nodes
		for k in 4:bounded=bounded and fx.counts[k]<=FX.CAP[k] and fx.arrays[k].visible_instance_count==fx.counts[k]
	check(bounded and fx.refused_shards>0 and fx.refused_puffs>0,"nine vehicles under pool saturation")
	_reset()
	check(fx._free.size()==489 and fx._spare.size()==284 and fx._tracks.is_empty() and Array(fx.counts).max()==0 and
		Array(fx.emitted).max()==0 and marks._belts.is_empty() and marks._ripples.used==0,"reset restores every pool")

func run()->void:
	_setup()
	_terrain()
	var normal:=_pass(8.,1.)
	var slow:=_pass(2.,1.)
	var deep:=_pass(8.,2.3)
	check(slow.x<normal.x and slow.y<normal.y and deep.y<normal.y,"speed and immersion response")
	check(_pass(8.,1.,0).x<normal.x and _pass(8.,1.,2).x>normal.x,"three quality levels")
	check(_pass(8.,1.,1,30)==normal and _pass(8.,1.,1,120)==normal,"30/60/120 Hz and deterministic restart")
	_pass(-5.,1.)
	_pass(8.,3.)
	_pass(8.,1.,1,60,210.)
	_sight()
	_interruptions()
	_stress()
	check(fx.valid,"finite non-singular draw transforms")
	fx.free()
	marks.free()
	cam.free()
	print("WAKE ",checks-failures,"/",checks," failures=",failures)
	quit(1 if failures else 0)
