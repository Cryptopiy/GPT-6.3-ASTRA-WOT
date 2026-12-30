extends RefCounted
## Deliberately compressed ranges and times for a small single-player battlefield.
const SHELL_SPEED := 190.0
const DROP := 9.81
enum Round { AP, HE }
const ROUND_NAMES:=["Бронебойный","Фугасный"]
const SHORT:=["ББ","ОФ"]
const VELOCITIES:=[SHELL_SPEED,113.]
const DRAG:=[.049,.097]
# Fictional balancing values. A single integrator drives the path and the sight.
const MISS := 2.0
enum Zone { HULL, TURRET, TRACK, ENGINE, GROUND, WALL, TUBE }
enum Outcome { GLANCE, DEFLECT, THROUGH, EXTERNAL }

static func heading(offset: Vector3) -> float:
	return atan2(-offset.x,-offset.z)

static func span(t:float,round_id:=0)->float:
	var k:float=DRAG[round_id]
	return (1.-exp(-k*t))/k

static func arc(p:Vector3,velocity:Vector3,t:float,round_id:=0)->Vector3:
	var f:=span(t,round_id)
	return p+velocity*f+Vector3.DOWN*(DROP*(t-f)/DRAG[round_id])

static func slow(velocity:Vector3,t:float,round_id:=0)->Vector3:
	return velocity*exp(-DRAG[round_id]*t)+Vector3.DOWN*(DROP*span(t,round_id))

static func solve(offset:Vector3,carrier:=Vector3.ZERO,round_id:=0)->Dictionary:
	var speed:float=VELOCITIES[round_id]
	var t:=maxf(.001,offset.length()/speed)
	var corrected:=offset
	var feasible:=true
	for i in 7:
		var f:=span(t,round_id)
		corrected=offset-carrier*f+Vector3.UP*(DROP*(t-f)/DRAG[round_id])
		var v:float=1.-corrected.length()*DRAG[round_id]/speed
		if v<.01:
			feasible=false
			break
		var next:float=-log(v)/DRAG[round_id]
		if absf(next-t)<.00001:
			t=next
			break
		t=next
	var elevation:=atan2(corrected.y,Vector2(corrected.x,corrected.z).length())
	return {"yaw":heading(corrected),"pitch":elevation,"time":t,"reachable":feasible and t<7. and elevation>=-.23 and elevation<=.45}

static func pitch(offset:Vector3)->float:
	return solve(offset).pitch

## Segment against the local axes of a box. The fraction may be zero for an
## internal start. Using the full swept segment prevents one-tick tunnelling.
static func segment(a: Vector3, b: Vector3, half: Vector3) -> float:
	var near := 0.0
	var far := 1.0
	var delta := b-a
	for i in 3:
		if absf(delta[i]) < 0.00001:
			if absf(a[i]) > half[i]:
				return MISS
		else:
			var entry: float = (-half[i] - a[i]) / delta[i]
			var leave: float = (half[i] - a[i]) / delta[i]
			near = maxf(near,minf(entry,leave))
			far = minf(far,maxf(entry,leave))
			if near > far:
				return MISS
	return near

static func normal_at(local: Vector3,half: Vector3) -> Vector3:
	var d := (local.abs()-half).abs()
	var axis := d.min_axis_index()
	var n := Vector3.ZERO
	n[axis] = 1.0 if local[axis]>=0.0 else -1.0
	return n

static func test_box(a: Vector3,b: Vector3,pose:Transform3D,half:Vector3,zone:int,best:Dictionary) -> void:
	var inv := pose.affine_inverse()
	var x := inv*a
	var y := inv*b
	var t := segment(x,y,half)
	if t >= best.get("t",MISS):
		return
	var hit := x.lerp(y,t)
	var n := normal_at(hit,half)
	best.t = t
	best.zone = zone
	best.point = a.lerp(b,t)
	best.normal = (pose.basis*n).normalized()
	best.local = hit
	best.plate = n
	best.pose = pose

static func target_hit(a:Vector3,b:Vector3,hull:Transform3D,turret:Transform3D,bore:=Transform3D.IDENTITY) -> Dictionary:
	var best := {}
	test_box(a,b,hull.translated_local(Vector3(0,1.24,0.0)),Vector3(1.52,0.53,2.98),Zone.HULL,best)
	test_box(a,b,turret.translated_local(Vector3(0,0.51,0.0)),Vector3(1.20,0.54,1.36),Zone.TURRET,best)
	for s in [-1,1]:
		test_box(a,b,hull.translated_local(Vector3(s*1.28,0.55,0.1)),Vector3(0.32,0.51,2.80),Zone.TRACK,best)
	if bore!=Transform3D.IDENTITY:
		# The mantlet remains part of the turret. The exposed tube can be disabled.
		test_box(a,b,bore.translated_local(Vector3(0,0,-3.17)),Vector3(.136,.136,1.54),Zone.TUBE,best)
	if not best.is_empty() and best.zone==Zone.HULL and best.local.z>1.82:
		best.zone=Zone.ENGINE
	return best

## A local, unitless rule for our two fictional machines. No cumulative hull pool.
static func resolve(hit:Dictionary,flight:Vector3,distance:float,offence:=1.0,defence:=1.0,round_id:=0) -> Dictionary:
	var plate:Vector3=hit.plate
	var zone:int=hit.zone
	var normal:Vector3=hit.normal
	var direction:=flight.normalized()
	var cosine:=clampf(absf(normal.dot(direction)),0.,1.)
	var armour:=.983 if plate.z<-.5 else (.477 if plate.z>.5 else .665)
	if absf(plate.y)>.5:armour=.458
	if zone==Zone.TURRET:armour+=.059
	if zone in [Zone.TUBE,Zone.TRACK]:armour=.207
	var reserve:=float(.39 if round_id==Round.HE else 1.)*offence*(1.14-clampf(distance/1800.,0.,.28))*cosine-armour*defence
	var outcome:=Outcome.DEFLECT
	if cosine<.245 and round_id==Round.AP:outcome=Outcome.GLANCE
	elif reserve>=0.:
		outcome=Outcome.EXTERNAL if zone in [Zone.TUBE,Zone.TRACK] else Outcome.THROUGH
	# This length is local to a single trace. A component can stop it early.
	var reach:=clampf(2.77+reserve*5.27,1.5,6.45) if outcome==Outcome.THROUGH else 0.
	return {"outcome":outcome,"reach":reach,"angle":cosine,"direction":direction,"reserve":reserve}
