extends RefCounted
## Immutable snapshots make hit reconstruction independent of subsequent movement.
const Ops=preload("res://director/operation.gd")
const APPROACH:=.38
const PASSAGE:=.84
var incoming:Array[Dictionary]=[]
var outgoing:Array[Dictionary]=[]
var _tick_records:Dictionary={}
var diary:Array[Dictionary]=[]
var trail:=PackedVector2Array()
var origin:=Vector3.ZERO
var distance:=0.
var hit_heading:=.0
var hit_age:=7.
var stamp:=0.
var type:=0
var pointer:=0
var profile:=false
var spatial:=true
var part:=0:
	set(value):
		part=value
		hover=-1
var hover:=-1
var replay_time:=0.
var draw_path:=true
var page_turn:=0.
var shield_age:=3.
var last_result:=""
var reveal:=0.
var scene_cut:=0

func reset(p:Vector3)->void:
	incoming.clear()
	outgoing.clear()
	_tick_records.clear()
	diary.clear()
	trail.clear()
	origin=p
	distance=0.
	hit_heading=0.
	hit_age=7.
	stamp=0.
	type=0
	pointer=0
	profile=false
	spatial=true
	draw_path=true
	part=0
	hover=-1
	replay_time=0.
	shield_age=3.
	reveal=0.
	page_turn=0.
	last_result=""
	scene_cut=0

func note(at:float,text:String,friendly:=false)->void:
	if text.is_empty():return
	if not diary.is_empty() and diary[0].text==text and at-diary[0].time<1.:return
	_append(at,text,friendly)

func _append(at:float,text:String,friendly:bool)->void:
	diary.push_front({"time":at,"text":text,"friendly":friendly})
	if diary.size()>25:diary.pop_back()

func step(dt:float,body:Dictionary)->void:
	_tick_records.clear()
	hit_age=minf(7.,hit_age+dt)
	shield_age=minf(3.,shield_age+dt)
	reveal=maxf(0.,reveal-dt)
	var now:Vector3=body.pose.origin
	if now.distance_to(origin)<15.:distance+=now.distance_to(origin)
	origin=now
	if trail.is_empty() or trail[-1].distance_squared_to(Ops.xz(now))>42.25:
		trail.append(Ops.xz(now))
		if trail.size()>380:trail.remove_at(0)

static func _finish(record:Dictionary,after:Dictionary)->void:
	# A hit on a wreck cannot destroy it a second time, or acquire the
	# equipment of its replacement when the range reuses the vehicle ID.
	var before:Dictionary=record.hit.frame
	record["unit"]=(after if before.live else before).duplicate(true)
	record["destroyed"]=before.live and not record.unit.live
	# The field report receives just the hit. Refresh it as well when
	# another impact in this tick gives us a more precise end state.
	record.hit["plate"]=plate(record)

func remember(e:Dictionary,units:Array,time:float)->void:
	if e.kind=="notice":
		note(time,e.text,true)
		return
	if e.kind=="wreck":
		var text:="Союзник потерян" if e.id>=0 and e.id<units.size() and units[e.id].team==0 else "Танк противника вышел из боя"
		if e.id==0:text="Машина потеряна"
		note(time,text,e.id>0 and e.id<units.size() and units[e.id].team==1)
		return
	if e.kind!="hit":return
	var own:bool=e.victim==0
	if own:
		hit_age=0.
		hit_heading=atan2(e.dir.x,e.dir.z)
		shield_age=0.
	if e.victim<0 or e.victim>=units.size():return
	var hit:Dictionary=e.get("damage",{})
	if hit.is_empty() or not hit.has("entry"):return
	# sample() is taken after all impacts in this tick. The next pre-hit
	# frame closes the previous record even if an ally fired the next shot.
	if _tick_records.has(e.victim):
		var prior:Dictionary=_tick_records[e.victim]
		_tick_records.erase(e.victim)
		if prior.time==time:_finish(prior,hit.frame)
	if not own and e.id!=0:return
	var unit:Dictionary=units[e.victim]
	var record:Dictionary={"time":time,"hit":hit.duplicate(true),"ammo":e.ammo,"own":own,
		"id":unit.id,"shooter":e.id,"distance":float(e.get("distance",0.))}
	var rotation:Basis=record.hit.frame.pose.basis.inverse()
	record["ray"]=(rotation*Vector3(e.dir)).normalized()
	record["normal"]=(rotation*Vector3(e.n)).normalized()
	# The diagrams (including the small field report) receive just the hit.
	record.hit["ray"]=record.ray
	record.hit["normal"]=record.normal
	_finish(record,unit)
	_tick_records[e.victim]=record
	if own:
		incoming.push_front(record)
		if incoming.size()>12:incoming.pop_back()
	else:
		outgoing.push_front(record)
		if outgoing.size()>12:outgoing.pop_back()
		stamp=time
		reveal=4.45
		last_result=hit.result
	# Only repeated notices are noise. Identical hits can be separate events.
	_append(time,("По нам   ·   " if own else "По цели   ·   ")+str(hit.result),not own)

static func plate(record:Dictionary)->Dictionary:
	# Keep the geometry at entry. Everything else, including ammunition,
	# crew, timers, repairs and loss reason, belongs to this hit's outcome.
	var before:Dictionary=record.hit.frame
	var result:Dictionary=record.unit.duplicate()
	for key in ["p","pose","yaw","turn","lift","kick","turret","gun","direction","muzzle","parts","springs","belts"]:
		result[key]=before[key]
	# Keep the display's nested arrays independent of both source frames.
	return result.duplicate(true)

static func playback(d:Dictionary,age:float)->Dictionary:
	# Interpolate and reveal contacts in hull space, before a view can
	# foreshorten (or entirely collapse) the path.
	var entry:Vector3=d.entry
	var path:Vector3=d.end-entry
	var ray:Vector3=d.get("ray",path.normalized())
	var start:=entry-ray*2.
	var flight:=clampf(age/APPROACH,0.,1.)
	var travel:=clampf((age-APPROACH)/PASSAGE,0.,1.)
	var finish:=entry
	if d.through:finish=d.end
	elif d.get("ricochet",false) and d.has("normal"):finish+=ray.bounce(d.normal)*1.92
	var visible:=PackedInt32Array()
	if flight>=1.:
		for i in d.spots.size():
			var delta:Vector3=d.spots[i]-entry
			var along:=clampf(delta.dot(path)/maxf(path.length_squared(),.000001),0.,1.)
			if not d.through or along<=travel:visible.append(i)
	return {"start":start,"entry":entry,"finish":finish,"incoming":start.lerp(entry,flight),
		"tip":entry.lerp(finish,travel),"contacts":visible,"arrived":flight>=1.,"done":travel>=1.}

func records()->Array[Dictionary]:
	return incoming if type==1 else outgoing

func select(kind:int,which:=0)->void:
	type=clampi(kind,0,2)
	if type!=0 and records().is_empty():type=0
	pointer=clampi(which,0,maxi(0,records().size()-1))
	replay_time=0.
	hover=-1
	page_turn=.16
	part=0
	if type==0:return
	var record:=records()[pointer]
	var hit:Dictionary=record.hit
	# A shell may cross a track or the transmission before the post that
	# put the tank out of action. Focus the reported loss on first opening.
	if hit.loss=="Экипаж выбыл из строя":
		for i in range(hit.parts.size()-1,-1,-1):
			var seat:=Ops.CELL_NAMES.find(hit.parts[i])
			if seat>=0 and seat<hit.frame.crew.size() and hit.frame.crew[seat]>=0 and record.unit.crew[seat]<0:
				part=seat
				return
	if hit.parts.has("rack") and (hit.loss=="Подрыв боеукладки" or hit.frame.stock!=record.unit.stock):
		part=Ops.CELL_NAMES.find("rack")
		return
	# For a delayed burnout show a combustible part actually touched by
	# the shot. The impact record itself must stay at the time of ignition.
	if hit.fire and hit.loss=="":
		for key in ["fuel","motor"]:
			if hit.parts.has(key):
				part=Ops.CELL_NAMES.find(key)
				return
	for key in hit.parts:
		var idx:=Ops.CELL_NAMES.find(key)
		if idx>=0:
			part=idx
			break

func cycle(dir:int)->void:
	var at:=type
	for j in 3:
		at=posmod(at+dir,3)
		if at==0 or (at==1 and not incoming.is_empty()) or (at==2 and not outgoing.is_empty()):
			select(at)
			break

func flip(dir:int)->void:
	if type==0 or records().is_empty():
		part=posmod(part+dir,13)
		hover=-1
		return
	if records().size()==1:return
	select(type,posmod(pointer+dir,records().size()))

func current()->Dictionary:
	if type==0 or pointer>=records().size():return {}
	return records()[pointer]

func open(after:bool,s:Dictionary)->void:
	profile=false
	spatial=true
	draw_path=true
	if after and (not incoming.is_empty() or not outgoing.is_empty()):
		if not s.live:
			# Later shells may already have struck the wreck. A delayed fire
			# loss is a separate event and must not rewrite the original hit.
			for i in incoming.size():
				var rec:=incoming[i]
				if rec.destroyed or (s.reason=="Машина сгорела" and rec.hit.fire):
					select(1,i)
					return
		select(1 if (not incoming.is_empty() and (not s.live or outgoing.is_empty())) else 2)
		return
	select(0)
	if s.blaze>0.:part=11
	elif not s.faults.is_empty():part=maxi(0,Ops.CELL_NAMES.find(s.faults.keys()[0]))
	for i in 4:
		if s.crew[i]<0:
			part=i
			break
