extends RefCounted
const Drive=preload("res://sim/drive.gd")
const Gun=preload("res://sim/gunnery.gd")
const Field=preload("res://sim/field.gd")
var id:int
var team:int
var body_type:=0
const GARAGE_NAMES:=["С-27  /  ГРАЧ","Т-41  /  БУЙВОЛ"]
const GARAGE_ROLES:=["СРЕДНИЙ ТАНК","ТЯЖЁЛЫЙ ТАНК"]
var drive:=Drive.new()
var position:=Vector3.ZERO
var normal:=Vector3.UP
var deck:=Transform3D.IDENTITY
var turret:=Transform3D.IDENTITY
var bore:=Transform3D.IDENTITY
var pivot:=Vector3.ZERO
var muzzle:=Vector3.ZERO
var team_mark:="01"
const Systems=preload("res://sim/systems.gd")
var gear:=Systems.new()
var suspension:=PackedFloat32Array([0.,0.,0.,0.,0.,0.,0.,0.,0.,0.])
var ground_speed:=0.
var settled:=false
var survey_revision:=-1
var hit_flash:=0.0
var detect:=0.0
var reveal:=0.0
var last_position:=Vector3.ZERO
var focus:=-1
var sight:=false
var cooldown:=0.0
var spot_memory:=0.0
var last_known:=Vector3.ZERO
var error:=Vector2.ZERO
var mission_goal:=Vector2.ZERO
var aim_time:=0.0
var navigation:=PackedVector2Array()
var node_index:=0
var plan_in:=0.0
var goal:=Vector2.ZERO
var reverse_for:=0.0
var stuck:=0.0
var hold:=0.0
var frontal:=1.0
var power:=1.0
var distance_driven:=0.0
var inactive:=false
var withdrawing:=false
var contact_drag:=0.
var in_water:=false
var last_impact:=Vector3.ZERO
var convoy:=false
var respot:=0.0
var commander:=""

func _init(index:int,side:int,where:Vector2,angle:float)->void:
	id=index
	team=side
	body_type=side
	team_mark=str(20+id*7)
	commander=["Грач","Клён","Утёс","Яр","Край","Иней","Рысь","Ольха","Бор","Маяк","Юг"][id%11]
	position=Field.ground(where)
	drive.reset(angle)
	normal=Field.contact(where.x,where.y,2.0)
	if id!=0:
		drive.max_forward=9.5+float(id%3)
		drive.max_reverse=4.0
		drive.spin_speed=0.54
		drive.aim_speed=0.28
		drive.reload_time=7.8+float((id+2)%4)*0.67
		drive.loading=2.8+float(id%3)*0.35
		power=1.01 if team==1 else 0.88
		frontal=0.95
		detect=float(id%4)*0.07
	else:
		power=1.13
		drive.reload_time=3.5
		team_mark="27"
	update_pose()

func configure_crew(choice:int)->void:
	if id!=0 or choice!=1:return
	body_type=1
	team_mark="41"
	commander="Буйвол"
	drive.max_forward=10.5
	drive.max_reverse=4.67
	drive.spin_speed=.637
	drive.aim_speed=.362
	drive.reload_time=4.75
	drive.mass_factor=1.24
	power=1.31
	frontal=1.09

func update_pose()->void:
	var fwd:=drive.forward()
	var x:=fwd.cross(normal).normalized()
	var z:=x.cross(normal).normalized()
	var axes:=Basis(x,normal,z)
	deck=Transform3D(axes.rotated(x,drive.bounce + drive.kick*0.02).rotated(fwd,drive.bank),position)
	pivot=deck*Vector3(0,1.74,-0.24)
	var flat:=Vector3(-sin(drive.turret),0,-cos(drive.turret))
	var right:=flat.cross(normal).normalized()
	turret=Transform3D(Basis(right,normal,right.cross(normal).normalized()),pivot)
	var gun_pos:=turret*Vector3(0,0.56,-0.3)
	var f:=drive.barrel()
	var sideways:=f.cross(normal).normalized()
	bore=Transform3D(Basis(sideways,sideways.cross(f).normalized(),-f),gun_pos)
	muzzle=bore*Vector3(0,0,-4.72+drive.kick*0.32)

func orient(dt:float,yaw:float,pitch:float)->void:
	drive.traverse(dt,yaw,pitch)
	update_pose()

func settle(dt:float,field,pos:Vector2)->void:
	var front:=Field.flat(drive.forward())
	var side:=Vector2(-front.y,front.x)
	var f:=0.
	var b:=0.
	var l:=0.
	var r:=0.
	var sum:=0.
	var contact_y:=PackedFloat32Array()
	for j in 2:
		for k in 5:
			var pt:=pos+front*(1.905-k*.96)+side*(-1.306 if j==0 else 1.306)
			var h:float=field.surface(pt.x,pt.y)
			contact_y.append(h)
			sum+=h
			if k<2:f+=h*.25
			if k>=3:b+=h*.25
			if j==0:l+=h*.2
			else:r+=h*.2
	var rise:=(f-b)/2.88
	var tilt:=(r-l)/2.612
	var grad:=front*rise+side*tilt
	var ceiling:=sum*.1
	for i in 10:
		var extra:=rise*(1.905-i%5*.96)+tilt*(-1.306 if i<5 else 1.306)
		ceiling=maxf(ceiling,contact_y[i]-extra-.147)
	var up:=Vector3(-grad.x,1.,-grad.y).normalized()
	normal=normal.lerp(up,1.-exp(-dt*10.6)).normalized() if settled else up
	if not settled:
		position.y=ceiling
		settled=true
	else:
		var travel:=minf(dt,.045)
		ground_speed+=((ceiling-position.y)*164.-ground_speed*22.4)*travel
		position.y=maxf(ceiling-.096,position.y+ground_speed*travel)
	for i in 10:
		var off:=front*(1.905-i%5*.96)+side*(-1.306 if i<5 else 1.306)
		suspension[i]=clampf(contact_y[i]-position.y+(off.x*normal.x+off.y*normal.z)/normal.y,-.17,.139)
	survey_revision=field.revision

func travel(dt:float,field,units:Array,gas:float,steer:float,brake:bool)->void:
	var pos:=Field.flat(position)
	var grade:=-normal.dot(drive.forward())/maxf(normal.y,.4)
	var side:=-normal.dot(drive.forward().cross(Vector3.UP))/maxf(normal.y,.4)
	var grip:=lerpf(1.,.816,smoothstep(3,8,Field.lane(position.x,position.z)))
	grip*=1.-field.disturbed(pos)*.19
	in_water=Field.wet(pos)
	if in_water:
		grip*=.64
		# Shallow-water resistance increases with speed. Never lock a vehicle in a ford.
		drive.speed=move_toward(drive.speed,0.,(.37+.052*drive.speed*drive.speed)*dt/drive.mass_factor)
	var old_yaw:=drive.yaw
	var move:=drive.update(dt,gas,steer,brake,grip,grade,side)
	if drive.traverse_locked:
		drive.turret=wrapf(drive.turret+angle_difference(old_yaw,drive.yaw),-PI,PI)
	var dest:=pos+Field.flat(move)
	var actual:=dest
	if move.length_squared()>.000000001 or absf(drive.turn)>.00001:
		var f:=Field.flat(drive.forward())
		var sign_move:=signf(drive.speed)
		var lead:=pos+f*1.46*sign_move
		var force:float=absf(drive.speed)
		if field.ram(lead,force,body_type==1):
			drive.speed*=.56
			drive.bounce=.033
		if force>.12:
			var drag:float=field.props.ram(lead,f*sign_move,force)
			if drag>0.:
				drive.speed*=maxf(.35,1.-drag/drive.mass_factor)
				drive.bounce=clampf(drag*.098,0.,.045)
		for offset in [1.45,-1.45]:
			var delta:Vector2=f*offset
			actual=field.resolve(actual+delta,1.64)-delta
		for other in units:
			if other==self:continue
			var apart:=actual-Field.flat(other.position)
			if apart.length_squared()<18.49:
				actual+=apart.normalized()*(4.3-apart.length())
		if actual.distance_to(dest)>.0002:
			drive.constrain(Vector3(actual.x-pos.x,0,actual.y-pos.y),dt)
		distance_driven+=pos.distance_to(actual)
		position.x=actual.x
		position.z=actual.y
	if not settled or absf(ground_speed)>.0001 or absf(drive.speed)>.0001 or absf(drive.turn)>.0001 or survey_revision!=field.revision:
		settle(dt,field,actual)
	update_pose()

func live()->bool:
	return gear.active()

func mark(dt:float)->void:
	hit_flash=maxf(0.0,hit_flash-dt)
	reveal=maxf(0.0,reveal-dt)
	if reveal>0.0:last_position=position

func receive(hit:Dictionary,payload:Dictionary,source:int)->Dictionary:
	last_impact=hit.point
	hit_flash=.24
	return gear.strike(self,hit,payload,source)
