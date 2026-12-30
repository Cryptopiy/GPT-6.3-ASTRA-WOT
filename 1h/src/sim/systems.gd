extends RefCounted
## One instance per fictional vehicle. Seats contain unique person IDs, never points.
const Gun=preload("res://sim/gunnery.gd")
enum { DRIVER,GUNNER,LOADER,COMMANDER,LEFT,RIGHT,ENGINE,GEAR,RING,BREECH,TUBE,FUEL,STOWAGE }
enum Loss { ACTIVE, CREW, AMMO, BURNED }
const LABELS:=["Механик","Наводчик","Заряжающий","Командир","Левая гусеница","Правая гусеница","Двигатель","Коробка передач","Поворот башни","Затвор","Ствол","Топливный бак","Боеукладка"]
const BADGES:=["М","Н","З","К"]
const PERSON:=["Седов","Рощин","Белов","Громов"]
const LOST:=["В строю","Экипаж покинул танк","Детонация боекомплекта","Машина сгорела"]
const JOBS:={LEFT:6.,RIGHT:6.,ENGINE:8.,GEAR:5.,RING:5.5,BREECH:5.,TUBE:6.5,FUEL:3.5}
const SHUFFLE:=3.4
const FIRE_LIMIT:=9.
# Slot, parent (0 hull / 1 rotating basket), local centre, box half size, trace cost.
# A line through empty space has no consequences for the crew.
const LAYOUT:=[
	[DRIVER,0,Vector3(-.49,1.225,-1.88),Vector3(.318,.416,.328),.34],
	[GUNNER,1,Vector3(-.56,.092,-.45),Vector3(.305,.594,.313),.41],
	[LOADER,1,Vector3(.62,.045,-.03),Vector3(.342,.608,.446),.37],
	[COMMANDER,1,Vector3(-.447,.309,.572),Vector3(.336,.597,.337),.37],
	[GEAR,0,Vector3(0,.873,-2.41),Vector3(.9,.167,.282),1.51],
	[ENGINE,0,Vector3(0,1.16,2.04),Vector3(.813,.462,.671),1.91],
	[FUEL,0,Vector3(-.981,1.183,2.09),Vector3(.16,.36,.59),.53],
	[FUEL,0,Vector3(.981,1.183,2.09),Vector3(.16,.36,.59),.53],
	[BREECH,1,Vector3(0,.482,-.46),Vector3(.243,.243,.571),1.12],
	[RING,1,Vector3(0,.005,-.961),Vector3(.954,.114,.142),.6],
	[RING,1,Vector3(-.945,.018,0),Vector3(.096,.091,.821),.64],
	[RING,1,Vector3(.945,.018,0),Vector3(.096,.091,.821),.64],
	[STOWAGE,0,Vector3(.021,1.158,.706),Vector3(.304,.247,.259),1.],
	[STOWAGE,0,Vector3(.884,1.216,-1.027),Vector3(.231,.303,.509),1.],
	[STOWAGE,1,Vector3(.627,.517,.886),Vector3(.351,.314,.229),1.]]
var seats:=[0,1,2,3]
var loss:=Loss.ACTIVE
var transfer_from:=-1
var transfer_to:=-1
var transfer_left:=0.
var repairs:Dictionary={}
var service:=false
var fire_left:=0.
var bottles:=2
var igniter:=-1
var fire_origin:=Vector3.ZERO
var scars:Array[Dictionary]=[]
var serial:=0
var crew_duties:=0
var fixes:=0
var extinguished:=0
var fire_delay:=3.1

func count()->int:
	return 4-seats.count(-1)

func active()->bool:
	return loss==Loss.ACTIVE

func burning()->bool:
	return fire_left>0. or loss==Loss.BURNED or loss==Loss.AMMO

func combat_ready()->bool:
	return seats[DRIVER]!=-1 and seats[GUNNER]!=-1

func broken(id:int)->bool:
	return repairs.has(id)

func job()->int:
	if repairs.is_empty():return -1
	for id in [LEFT,RIGHT,ENGINE,GEAR,TUBE,BREECH,RING,FUEL]:
		if broken(id):return id
	return -1

func fail(id:int)->bool:
	if not active() or not JOBS.has(id) or repairs.has(id):return false
	repairs[id]=float(JOBS[id])
	return true

func leave(why:Loss)->void:
	if not active() or why==Loss.ACTIVE:return
	loss=why
	service=false
	fire_left=0.
	transfer_to=-1
	transfer_from=-1
	transfer_left=0.

func _replace()->void:
	if not active() or transfer_to>=0 or combat_ready():return
	transfer_to=GUNNER if seats[GUNNER]<0 else DRIVER
	transfer_from=COMMANDER if seats[COMMANDER]>=0 else LOADER
	if seats[transfer_from]<0:
		leave(Loss.CREW)
		return
	transfer_left=SHUFFLE

func incapacitate(slot:int)->bool:
	if not active() or slot<0 or slot>COMMANDER or seats[slot]<0:return false
	seats[slot]=-1
	if count()<2:
		leave(Loss.CREW)
		return true
	if transfer_from==slot:
		transfer_from=-1
		transfer_to=-1
		transfer_left=0.
	_replace()
	return true

func start_fire(source:int,point:Vector3)->bool:
	if not active() or fire_left>0:return false
	fire_left=FIRE_LIMIT
	igniter=source
	fire_origin=point
	return true

func suppress()->bool:
	if bottles<=0 or fire_left<=0. or not active():return false
	bottles-=1
	fire_left=0.
	igniter=-1
	extinguished+=1
	return true

func bind(drive)->void:
	drive.immobilized=not active() or seats[DRIVER]<0 or broken(LEFT) or broken(RIGHT) or broken(ENGINE) or broken(GEAR)
	drive.service_brake=service
	drive.driver_efficiency=1. if seats[DRIVER]==DRIVER else .77
	drive.traverse_efficiency=1. if seats[GUNNER]==GUNNER else .71
	drive.elevation_locked=not active() or seats[GUNNER]<0
	drive.traverse_locked=drive.elevation_locked or broken(RING)
	drive.jammed=drive.elevation_locked or broken(BREECH) or broken(TUBE)
	drive.loading_rate=0. if broken(BREECH) or not active() else (.56 if seats[LOADER]<0 or transfer_from==LOADER else 1.)
	if not active():
		drive.speed=0.
		drive.turn=0.
		drive.kick=0.
		drive.slip=0.

func tick(dt:float,drive,bot:bool,request:bool,ext:bool)->void:
	if not active():return
	if ext or (bot and fire_left>0. and fire_left<=FIRE_LIMIT-fire_delay):suppress()
	if fire_left>0:
		fire_left=maxf(0.,fire_left-dt)
		if fire_left<=0.:
			leave(Loss.BURNED)
			bind(drive)
			return
	if transfer_to>=0:
		transfer_left=maxf(0.,transfer_left-dt)
		if transfer_left<=0.:
			seats[transfer_to]=seats[transfer_from]
			seats[transfer_from]=-1
			transfer_to=-1
			transfer_from=-1
			crew_duties+=1
			_replace()
	if request and not repairs.is_empty():service=not service
	if bot:service=not repairs.is_empty() and (drive.immobilized or drive.jammed or absf(drive.speed)<.7 or broken(RING))
	# One repair at a time. Stopping permits a slow fix; E locks the brakes for a faster one.
	if not repairs.is_empty() and absf(drive.speed)<.36 and absf(drive.turn)<.1 and fire_left<=0.:
		var part:=job()
		var pace:float=(1. if service else .53)*(.72 if count()==2 else 1.)
		repairs[part]=float(repairs[part])-dt*pace
		if repairs[part]<=0:
			repairs.erase(part)
			fixes+=1
	if repairs.is_empty():service=false
	bind(drive)

func _record(body:int,origin:Vector3,vec:Vector3,normal:Vector3,kind:int)->void:
	serial+=1
	scars.append({"id":serial,"body":body,"pos":origin,"dir":vec,"n":normal,"kind":kind})
	if scars.size()>28:scars.pop_front()

func _interior(tank,point:Vector3,dir:Vector3,reach:float,source:int,extra:bool,details:Dictionary)->float:
	var contacts:Array[Dictionary]=[]
	var finish:=point+dir*reach
	var inv_body:Transform3D=tank.deck.affine_inverse()
	var inv_tower:Transform3D=tank.turret.affine_inverse()
	var a:=[inv_body*point,inv_tower*point]
	var b:=[inv_body*finish,inv_tower*finish]
	for slot in LAYOUT:
		var id:int=slot[0]
		if id<=COMMANDER and seats[id]<0:continue
		var u:int=slot[1]
		var k:=Gun.segment(a[u]-slot[2],b[u]-slot[2],slot[3])
		if k<1.:
			contacts.append({"d":k*reach,"id":id,"cost":float(slot[4])})
	contacts.sort_custom(func(x,y):return x.d<y.d)
	var remaining:=reach
	var stop:=reach
	for contact in contacts:
		if contact.d>remaining or not active():break
		var part:int=contact.id
		var changed:=false
		if part<=COMMANDER:
			changed=incapacitate(part)
		elif part==STOWAGE:
			if extra:break
			changed=true
			leave(Loss.AMMO)
		else:
			changed=fail(part)
			if (part==FUEL or (part==ENGINE and remaining-contact.d>2.85)) and not extra:
				if start_fire(source,inv_body*(point+dir*contact.d)):details.ignition=true
		if changed:
			details.affected.append(part)
			details.spots.append(inv_body*(point+dir*contact.d))
		remaining-=contact.cost
		if remaining<=contact.d or not active():
			stop=contact.d
			break
		stop=remaining
	return stop

func strike(tank,hit:Dictionary,payload:Dictionary,source:int)->Dictionary:
	var zone:int=hit.zone
	var pose:Transform3D=tank.deck
	var body:=0
	if zone==Gun.Zone.TURRET:
		pose=tank.turret
		body=1
	elif zone==Gun.Zone.TUBE:
		pose=tank.bore
		body=2
	var incoming:Vector3=payload.direction
	var local:Vector3=pose.affine_inverse()*hit.point
	var n:=pose.basis.inverse()*(hit.normal as Vector3)
	var dir:=pose.basis.inverse()*incoming
	var start:Vector3=tank.deck.affine_inverse()*hit.point
	var report:={"outcome":payload.outcome,"start":start,"end":start,"spall":[],"affected":[],"spots":[],"ignition":false,"zone":zone,"loss":loss,"turn":tank.drive.turret-tank.drive.yaw}
	if not active():return report
	if zone!=Gun.Zone.TRACK:_record(body,local,dir,n,payload.outcome)
	if payload.outcome==Gun.Outcome.EXTERNAL:
		var part:=TUBE if zone==Gun.Zone.TUBE else (LEFT if start.x<0 else RIGHT)
		if fail(part):report.affected.append(part)
		report.spots.append(start)
	elif payload.outcome==Gun.Outcome.THROUGH:
		var length:=_interior(tank,hit.point,incoming,payload.reach,source,false,report)
		var local_dir:Vector3=tank.deck.basis.inverse()*incoming
		report.end=start+local_dir*length
		if active() and payload.reserve>.17:
			# A pair of short, deterministic game fragments, confined to the entry compartment.
			var ax:=incoming.cross(Vector3.UP).normalized()
			if ax.length_squared()<.05:ax=Vector3.RIGHT
			for signum in [-1.,1.]:
				var branch:Vector3=(incoming+ax*signum*.285+Vector3.UP*.115).normalized()
				var reach:=minf(length,1.16+payload.reserve*.86)
				var seg:=_interior(tank,hit.point,branch,reach,source,true,report)
				report.spall.append(start+tank.deck.basis.inverse()*branch*seg)
				if not active():break
	report.loss=loss
	bind(tank.drive)
	return report

static func label(report:Dictionary)->String:
	if report.loss!=Loss.ACTIVE:return LOST[report.loss]
	if report.ignition:return "Пожар"
	if not report.affected.is_empty():
		var id:int=report.affected[0]
		if id<=COMMANDER:return LABELS[id]+" выбыл"
		return LABELS[id]+"  •  отказ"
	return ["Рикошет","Броня выдержала","Сквозное пробитие","Внешнее попадание"][report.outcome]
