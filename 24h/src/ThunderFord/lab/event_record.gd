extends "res://lab/projections.gd"
## Use the shipped valley, mesh banks, command loop and visor. Keep the
## harness off-tree like projections.gd so it needs no scenery or audio bank.
var impacts:=0
var entries:=0
var battles:=0

func _range()->void:
	_setup()
	app.land=app.Land.new()
	app.chart.setup(app.land)
	app.army=Node3D.new()
	root.add_child(app.army)
	app.effects=app.Plumes.new()
	root.add_child(app.effects)
	app.effects.build(app.cfg.quality)
	app.cfg.mission=3
	test(app.chart.map!=null and not app.land.props.is_empty(),"valley and atlas")
	for path in Slice.Tank.FILES:test(FileAccess.file_exists(path),"armour bank "+path)

func _shot_at(id:int,part:String)->Dictionary:
	var sim:Battle=app.sim
	var s:Dictionary=app.units[id]
	var aim:=sim.solution(s.pose*s.parts[part])
	test(aim.in_range,"reachable on firing range")
	var shots:=sim.shots
	aim.brake=true
	app.scripted=aim
	for tick in 900:
		aim.trigger=tick>120 and sim.shots==shots and app.units[0].ready
		app._physics_process(DT)
		for e in sim.events:
			if e.kind!="hit" or e.id!=0:continue
			app.scripted={}
			test(e.victim==id and sim.shots==shots+1,"controller fired at target")
			if e.victim!=id:return {}
			var rec:Dictionary=app.book.outgoing[0]
			test(rec.hit.frame==e.damage.frame and rec.unit==app.units[id],"controller snapshots")
			test(rec.hit.parts==e.damage.parts and rec.hit.spots==e.damage.spots,"actual report")
			test(rec.hit.result==e.damage.result and rec.distance==e.distance and rec.time==sim.clock,"actual readout")
			impacts+=1
			entries+=1
			return rec
	test(false,"no projectile reached target")
	return {}

func _shown(msg:String)->bool:
	for item in ui.debug_shapes:
		if item.msg==msg:return true
	return false

func _row(label:String,before:String,after:String)->void:
	# Read both cells on the correct row. An equal value elsewhere in the
	# interface must not pass a comparison, even if both values are equal.
	var titles:={}
	for item in ui.debug_shapes:
		if item.msg in [label,"До удара","После удара"]:titles[item.msg]=item.rect.get_center()
	if titles.size()!=3:
		test(false,"missing row "+label)
		return
	for key in ["До удара","После удара"]:
		var value:=before if key=="До удара" else after
		var found:=false
		for item in ui.debug_shapes:
			if item.msg!=value:continue
			var pos:Vector2=item.rect.get_center()
			if absf(pos.y-titles[label].y)<5. and absf(pos.x-titles[key].x)<5.:found=true
		test(found,label+" / "+key+" / "+value)

func _stock(rec:Dictionary)->void:
	var before:Dictionary=rec.hit.frame
	var after:Dictionary=rec.unit
	for i in 2:_row(["ББ","ОФ"][i],str(before.stock[i]),str(after.stock[i]))
	_row("Экипаж","%d из %d"%[before.crew.size()-before.crew.count(-1),before.crew.size()],
		"%d из %d"%[after.crew.size()-after.crew.count(-1),after.crew.size()])
	test(_shown("ЗАДЕТО ЭТИМ УДАРОМ")==rec.hit.parts.has("rack"),"selected hit versus prior fault")

func _hud(rec:Dictionary)->void:
	await draw(M.SORTIE,"battle card")
	test(ui.station.pose==rec.hit.frame.pose and ui.station.turret==rec.hit.frame.turret,"report at impact")
	test(ui.station.stock==rec.unit.stock and ui.station.faults==rec.unit.faults,"report post-impact systems")
	test(ui.station.crew==rec.unit.crew and ui.station.blaze==rec.unit.blaze,"report post-impact crew and fire")
	test(ui.zones.is_empty(),"report has no inspection zones")
	test(ui.trace_marks.entry.distance_to(ui._xy(rec.hit.entry))<.01,"report entry")
	if not rec.hit.frame.live:
		test(_shown("Остов машины") and not _shown("Выведен из боя"),"wreck is not a new loss")
	elif rec.destroyed:test(_shown("Выведен из боя"),"loss on card")
	elif rec.hit.through:test(_shown("Пробитие"),"penetration on card")

func _practice()->void:
	app.cfg.model=0
	app.start(false)
	var target:Battle.Vehicle=app.sim.vehicles[2]
	var rec:=_shot_at(target.id,"rack")
	if rec.is_empty():return
	var d:Dictionary=rec.hit
	var after:Dictionary=rec.unit
	test(d.parts.has("rack") and d.frame.stock!=after.stock and after.blaze>0.,"rack and fire on real range")
	test(d.frame.crew[2]>=0 and after.crew[2]<0 and after.seats_wait>0.,"loader removed")
	print("RANGE ",Ops.VEHICLES[target.type]," ",d.result," ",d.frame.stock," -> ",after.stock," crew ",d.frame.crew," -> ",after.crew)
	var saved:=rec.duplicate(true)
	await _hud(rec)
	key(KEY_ESCAPE)
	key(KEY_X)
	key(KEY_TAB)
	test(is_same(app.book.current(),rec),"same impact in pause")
	app.book.part=12
	step(1)
	await _projections(rec)
	_stock(rec)
	test(view.rig!=null,"real target armour")
	app.book.part=2
	step(1)
	await draw(M.MECHANIC,"lost loader")
	_row("На посту",Ops.SURNAMES[d.frame.crew[2]],"Место пустует")
	test(_shown("%.1f с"%after.seats_wait),"recorded change time")
	for label in ["A ←","D →"]:
		var point:=_key_position(label)
		test(ui.hit(point).is_empty(),"single hit has no "+label+" action")
		tap(point)
	key(KEY_D)
	key(KEY_A)
	test(app.book.part==2 and is_same(app.book.current(),rec),"single hit retains selected seat")
	key(KEY_X)
	key(KEY_ESCAPE)
	for i in ceili(after.seats_wait/DT)+1:app._physics_process(DT)
	test(target.crew[2]==after.crew[3] and target.crew[3]<0,"replacement took place")
	for i in ceili(target.blaze/DT)+1:app._physics_process(DT)
	test(not target.live and app.stats.hits==1 and app.stats.kills==1,"subsequent fire loss")
	test(rec==saved and not rec.destroyed,"later death not credited to instant of impact")
	var wreck:=_shot_at(target.id,"rack")
	if wreck.is_empty():return
	test(not wreck.hit.frame.live and app.stats.hits==1 and app.stats.kills==1,"wreck not scored")
	await _hud(wreck)
	for tick in 900:
		if target!=app.sim.vehicles[target.id]:break
		app._physics_process(DT)
	test(target!=app.sim.vehicles[target.id] and app.units[target.id].live,"range target replaced")
	var initial:=_state()
	key(KEY_ESCAPE)
	key(KEY_X)
	key(KEY_TAB)
	test(is_same(app.book.current(),wreck),"wreck remains available")
	await draw(M.MECHANIC,"wreck readout")
	test(_shown(wreck.hit.result) and _shown("Цель уже выбыла из боя"),"wreck identified in review")
	await _projections(wreck)
	key(KEY_RIGHT)
	test(is_same(app.book.current(),rec) and rec==saved,"older impact after respawn")
	app.book.part=12
	step(1)
	await draw(M.MECHANIC,"saved rack")
	_stock(rec)
	key(KEY_LEFT)
	test(is_same(app.book.current(),wreck),"newer impact after respawn")
	key(KEY_ESCAPE)
	_lenses(false)
	test(_state()==initial,"range frozen throughout review")

func _volley(model:int,own:bool)->void:
	# Three simultaneous launches on neighbouring cells of the real range.
	# Flight advances shells newest first. The player shoots last when
	# testing an outgoing strike followed by two unlogged allied strikes.
	var sim:=Battle.new(app.land,3,model)
	var victim:=0 if own else 1
	var target:=sim.vehicles[victim]
	var base:=sim.vehicles[1-victim].p
	var aim_at:Vector3=target.pose*target.parts.rack
	var ids:=[1,2,3] if own else [2,3,0]
	sim.vehicles.resize(1+ids.size())
	for i in ids.size():
		var start:Vector2=base+Vector2.RIGHT*(i-1)*app.land.PITCH
		var direction:=target.p.direction_to(start)
		var shooter:=Battle.Vehicle.new(ids[i],model,1-victim,start,atan2(direction.x,direction.y),"guard",1)
		sim.vehicles[shooter.id]=shooter
		shooter.ground(sim.land,true)
		shooter.articulate()
		var aim:=sim.solution(aim_at,Vector3.ZERO,shooter.id)
		test(aim.in_range and sim.land.is_free(start),"range lane")
		for n in 120:shooter.aim(DT,aim)
	for id in ids:Flight.launch(sim,sim.vehicles[id])
	for tick in 200:
		sim.clock+=DT
		Flight.advance(sim,DT)
		if sim.events.size()>ids.size():break
	app.sim=sim
	app.units=sim.sample()
	app.stats=sim.status()
	var book:Book=app.book
	book.reset(app.units[0].pose.origin)
	book.step(DT,app.units[0])
	var hits:Array[Dictionary]=[]
	for e in sim.events:
		app._on_event(e)
		if e.kind=="hit" and e.victim==victim:hits.append(e)
	var records:=book.incoming if own else book.outgoing
	test(hits.size()==3 and records.size()==(3 if own else 1),"three contacts in one tick")
	if hits.size()!=3 or records.is_empty():return
	var notices:=0
	for line in book.diary:
		if line.text.begins_with("По нам") or line.text.begins_with("По цели"):notices+=1
	test(notices==records.size(),"separate lines even for repeated results")
	impacts+=hits.size()
	entries+=records.size()
	var decisive:=-1
	for i in records.size():
		var current:=records.size()-1-i
		var rec:=records[current]
		var event:=hits[i]
		var after:Dictionary=hits[i+1].damage.frame if i+1<hits.size() else app.units[victim]
		test(rec.time==sim.clock and rec.id==victim and rec.get("shooter")==event.id,"ordered identities at same time")
		test(rec.hit.frame==event.damage.frame and rec.unit==after,"immediate pair of snapshots")
		test(rec.hit.parts==event.damage.parts and rec.hit.result==event.damage.result,"own losses only")
		test(rec.ray.distance_to(event.damage.frame.pose.basis.inverse()*event.dir)<.001,"individual direction")
		var plate:=Book.plate(rec)
		for key in ["live","reason","stock","crew","seats_wait","faults","blaze","stun","repair_left"]:
			test(plate[key]==after[key],"restored "+key)
		if event.damage.frame.live and not after.live:decisive=current
		test(rec.destroyed==(current==decisive),"destruction belongs to one shot")
	print("VOLLEY ",Ops.VEHICLES[target.type]," own=",own," contacts=",hits.size()," records=",records.size()," cause=",decisive)
	if own:
		book.open(true,app.units[0])
		test(decisive>=0 and book.pointer==decisive and book.part==12,"open fatal hit, not subsequent wreck")
	else:
		test(not target.live and records[0].unit.live and sim.kills==0,"ally's destruction excluded")
		app.screen=M.SORTIE
		await _hud(records[0])
	app.screen=M.BREAK
	var initial:=_state()
	key(KEY_X)
	key(KEY_TAB)
	for i in records.size():
		if i>0:key(KEY_D)
		var rec:=records[i]
		test(is_same(book.current(),rec) and is_same(view.surface,rec.hit.frame),"same-time specimen switch")
		book.part=12
		step(1)
		await _projections(rec)
		_stock(rec)
	key(KEY_ESCAPE)
	_lenses(false)
	test(_state()==initial,"unchanged volley and journal")

func _defence(model:int)->void:
	# Run the defence mission through its regular result screen. No manual
	# damage or edits to the vehicles, events, clock or recorded outcomes.
	app.cfg.mission=1
	app.cfg.model=model
	app.start(false)
	var stream:Array[Dictionary]=[]
	for tick in 9150:
		app._physics_process(DT)
		if tick%5==0:app._process(.067)
		for e in app.sim.events:
			if e.kind=="hit" and e.victim==0:
				# The renderer adds wetness to the display dictionary on the
				# result screen. Compare directly with the simulation instead.
				var unit:Dictionary=app.sim.vehicles[0].snapshot().duplicate(true)
				stream.push_front({"hit":e.duplicate(true),"unit":unit,"time":app.stats.clock})
		if app.screen!=M.SORTIE:break
	var book:Book=app.book
	test(app.screen==M.RESULT and not app.units[0].live,"mission reached a loss")
	test(not stream.is_empty() and stream.size()==book.incoming.size(),"battle stream and log length")
	if app.screen!=M.RESULT or stream.is_empty() or stream.size()!=book.incoming.size():return
	var state:=_state()
	var stats:Dictionary=app.sim.status()
	await draw(M.RESULT,"defence report")
	test(_shown(stats.reason) and _shown(Ops.clock_text(stats.clock)),"reported cause and time")
	test(_shown("В строю "+ui._strength(app.units[0])),"final crew on report")
	tap(_key_position("X"))
	var cause:=book.current()
	test(not cause.is_empty(),"report opens a recorded hit")
	if cause.is_empty():return
	var focus:String=Ops.CELL_NAMES[book.part]
	var decisive:=-1
	var burned:bool=stats.reason=="Машина сгорела"
	for i in stream.size():
		var effect:Dictionary=stream[i].hit.damage
		if effect.frame.live and (effect.fire if burned else effect.loss==stats.reason):
			decisive=i
			break
	test(decisive>=0 and book.pointer==decisive and cause.time==stream[decisive].time,"report opens the event responsible for the loss")
	if decisive<0:return
	if burned:
		test(cause.hit.fire and cause.unit.blaze>0. and cause.time<stats.clock,"ignition precedes the loss")
		test(cause.unit.live and not cause.destroyed and cause.hit.loss=="","delayed fire must not rewrite hit as immediate destruction")
		test(focus in cause.hit.parts and focus in ["fuel","motor","rack"],"focus damaged part involved in fire")
	else:
		test(cause.destroyed and cause.hit.loss==stats.reason,"decisive hit opens from report")
		test(focus in cause.hit.parts and (focus=="rack" if stats.reason=="Подрыв боеукладки" else focus.begins_with("crew")),"select the cause of loss")
	for n in stream.size():
		if n:key(KEY_D)
		var rec:=book.current()
		var row:Dictionary=stream[(decisive+n)%stream.size()]
		var event:Dictionary=row.hit
		test(rec.time==row.time and rec.shooter==event.id and rec.hit.result==event.damage.result,"match mission event")
		test(rec.hit.frame==event.damage.frame and rec.unit==row.unit,"mission state before and after")
		await _projections(rec)
		await draw(M.MECHANIC,"defence selection")
		for key_name in event.damage.parts:
			var idx:=Ops.CELL_NAMES.find(key_name)
			if idx>=4 and key_name!="rack":continue
			click("part_"+str(idx))
			step(1)
			await draw(M.MECHANIC,"post in defence")
			if key_name=="rack":
				_stock(rec)
				if rec.destroyed:test(_shown("Подрыв"),"rack detonation shown")
			else:
				var person:int=event.damage.frame.crew[idx]
				_row("На посту",Ops.SURNAMES[person],"Место пустует")
				_row("Назначение","В строю" if person==idx else "На замене","—")
	impacts+=stream.size()
	entries+=stream.size()
	key(KEY_D)
	test(is_same(book.current(),cause) and Ops.CELL_NAMES[book.part]==focus,"wrap back to decisive hit")
	await draw(M.MECHANIC,"back control")
	tap(_key_position("X" if model==0 else "ESC"))
	_lenses(false)
	test(app.screen==M.RESULT and _state()==state,"back button restores report without changing mission")
	print("DEFENCE ",Ops.VEHICLES[model]," contacts=",stream.size()," cause=",stats.reason," focus=",focus," parts=",cause.hit.parts," at=",cause.time," end=",stats.clock)
	battles+=1

func run()->void:
	_range()
	await size_at(Vector2(1440,810))
	app.ready_for_input=true
	await _practice()
	for model in 2:
		await size_at(Vector2(960,540) if model==0 else Vector2(1920,810))
		await _volley(model,true)
		await _volley(model,false)
	test(impacts==14 and entries==10 and comparisons==entries*3*4,"all range and volley cases completed")
	for model in 2:
		await size_at(Vector2(1440,810) if model==0 else Vector2(1280,960))
		await _defence(model)
	test(battles==2 and comparisons==entries*3*4,"both defence missions and all replay cases completed")
	test(issues.is_empty(),"no clipped or intersecting labels")
	print("EVENT_RECORD ",checks-failures,"/",checks," hits=",impacts," records=",entries," samples=",comparisons," issues=",issues)
	app.effects.free()
	app.army.free()
	ui.free()
	view.free()
	app.camera.free()
	app.free()
	quit(1 if failures else 0)
