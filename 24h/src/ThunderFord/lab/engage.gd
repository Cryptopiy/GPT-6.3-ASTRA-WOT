extends "res://lab/flow.gd"
## Seat-level integration. Only the same mouse motion and fire events available in game.
var hits:=0
var lost:=0
var worst:=0.
var changes:=0
var worst_shell:=.0
var worst_muzzle:=.0

func career_totals()->Array:
	var c:Ops=app.cfg
	return [c.attempts,c.hits,c.targets,c.rounds,c.elapsed,c.wins.duplicate(),c.best.duplicate()]

func range_page(note:String)->void:
	await draw(M.SORTIE,note)
	# Read the actual draw calls, independently of the HUD's snapshot and formatter.
	var s:Dictionary=app.sim.status()
	var expected:="Попадания %d / Выведено из боя %d"%[s.hits,s.kills]
	var labels:=0
	var hint:=""
	for item in ui.debug_shapes:
		var msg:String=item.msg
		var rect:Rect2=item.rect
		if rect.position.y>ui.height-42.:
			hint+=msg
			test(ui.page.encloses(rect) and rect.position.x>350. and rect.end.x<ui.width-350. and item.size>=14,note+" hint bounds")
		if not msg.begins_with("Попадания "):continue
		labels+=1
		test(" ".join(msg.split(" ",false))==expected,note+" expected "+expected+", drew "+msg)
		test(ui.page.encloses(rect) and rect.end.y<106. and rect.end.x<ui.mid.x-280. and item.size>=14,note+" score clear of compass")
	test(labels==1,note+" single range score")
	if app.cfg.hints:
		for cue in ["Сведи кольца","1 ББ","2 ОФ","Esc → X → «По целям»","H Скрыть"]:
			test(cue in hint,note+" missing "+cue)
	else:test(hint.is_empty(),note+" H hides hints only")

func result_columns()->void:
	var s:Dictionary=app.sim.status()
	var values:={"Попадания":"%d / %d"%[s.hits,s.shots],"Выведено из боя":str(s.kills)}
	for label in values:
		var found:=false
		for item in ui.debug_shapes:
			if item.msg!=label:continue
			for value in ui.debug_shapes:
				if value.msg!=values[label]:continue
				if value.rect.position.x==item.rect.position.x and value.rect.position.y<item.rect.position.y:
					found=true
		test(found,"result column "+label+" "+values[label])

func point(at:Vector3)->void:
	var rig=app.rig
	for i in 4:
		var d:Vector3=(at-rig.ray_origin).normalized()
		var pan:float=atan2(-d.x,-d.z)
		var tilt:float=asin(d.y)
		var gain:float=.00255*rig.sensitiv/rig.magnification()
		var shift:=Vector2(angle_difference(pan,rig.pan),rig.tilt-tilt)/gain
		move(ui.size*.5,shift)
		step(1)

func optics(car:int)->void:
	var before:=career_totals()
	app.cfg.mission=3
	app.cfg.model=car
	app.start(false)
	await range_page("start")
	key(KEY_H)
	await range_page("hide")
	key(KEY_H)
	await range_page("restore")
	var n:=0
	for id in [1,2,3,1,3,2]:
		var shell:=0 if n<3 else 1
		var level:=n%3
		n+=1
		if app.rig.scope>0:key(KEY_SHIFT)
		if n==4:key(KEY_2)
		if level>=1:tap(ui.size*.5,0,MOUSE_BUTTON_RIGHT)
		if level>=2:tap(ui.size*.5,0,MOUSE_BUTTON_WHEEL_UP)
		var cycle_wait:=1600
		while (not app.units[id].live or app.units[id].blaze>0.) and cycle_wait>0:
			app._physics_process(1./60.)
			cycle_wait-=1
		var tgt:Dictionary=app.units[id]
		test(tgt.live,"live object before shot "+str(n))
		var spot:Vector3=tgt.pose*Vector3(.04,1.17,0.)
		point(spot)
		var timeout:=550
		while (not app.units[0].ready or timeout>452) and timeout>0:
			app._physics_process(1./60.)
			timeout-=1
		test(timeout>0,"chamber ready")
		point(spot)
		step(12)
		test(app.rig.scope==level,"optic variant")
		var contact:Dictionary=app.rig.look_contact
		var pred:Dictionary=app.rig.impact_pred
		var s:Dictionary=app.units[0]
		worst_muzzle=maxf(worst_muzzle,s.muzzle.distance_to(app.models[0].muzzle()) if not level else .0)
		var gap:float=pred.p.distance_to(contact.p)
		worst=maxf(worst,gap)
		test(contact.victim==id,"scope %d wrong object %s %s"%[level,str(contact),str(id)])
		test(pred.victim==id,"predicted %d not %d gap %.2f changeto %d"%( [int(pred.victim),id,gap,level] ))
		test(s.ammo==shell,"ammo at launch")
		var shots:int=app.stats.shots
		tap(Vector2(110.,100.))
		step(1)
		test(app.stats.shots==shots+1 and s.live,"shot sent")
		var actual:Dictionary={}
		for k in ceili(60.*pred.flight)+32:
			app._physics_process(1./60.)
			for ev in app.sim.events:
				if ev.kind=="hit" and ev.id==0 and ev.victim!=-1:
					actual=ev
					break
			if not actual.is_empty():break
		app._process(.033)
		await range_page("aftershot "+str(n))
		test(not actual.is_empty(),"suggested shot reached a vehicle %s frame %d"%[str(id),n])
		if actual.is_empty():
			print("MISS ",n," id=",id," sight=",contact.victim," predicted=",pred.victim)
			continue
		hits+=1
		var a:Dictionary=actual.damage
		worst_shell=maxf(worst_shell,actual.p.distance_to(pred.p))
		test(actual.victim==id,"volumetric hit")
		test(a.frame.pose.origin.distance_to(tgt.pose.origin)<.1,"hit snapshot")
		test(a.frame.id==id and a.frame.live,"frame before damage")
		test(a.entry.distance_to(a.frame.pose.affine_inverse()*actual.p)<.025,"entry coordinates")
		test(a.parts.size()==a.spots.size(),"damage coordinates")
		test(app.book.outgoing[0].id==id and app.book.outgoing[0].ammo==shell,"journal recorded")
		test(app.book.outgoing[0].hit.entry==a.entry,"journal origin")
		test(app.stats.shots==shots+1,"held input released")
		if a.through:changes+=1
		if n==1 or n==6:
			key(KEY_ESCAPE)
			key(KEY_X)
			await draw(M.MECHANIC,"postshot")
			click("book_2")
			await draw(M.MECHANIC,"outgoing")
			test(app.book.type==2 and app.book.current().id==id,"correct log")
			step(1)
			click("side")
			step(2)
			key(KEY_SPACE)
			test(app.book.profile and app.book.replay_time==0.,"restart trail")
			await draw(M.MECHANIC,"deflection")
			if n>1:
				click("older")
				test(app.book.pointer==1,"prior record")
				await draw(M.MECHANIC,"older")
				click("newer")
				test(app.book.pointer==0,"newer record")
			key(KEY_ESCAPE)
			key(KEY_ESCAPE)
		if n==3:
			step(600)
			await range_page("delayed damage")
	print("OPTIC ",car," shots=",app.stats.shots," hits=",app.stats.hits," kills=",app.stats.kills," aim deviation ",worst," actual ",worst_shell," muzzle ",worst_muzzle)
	test(app.stats.hits==6,"six hits")
	app.yard()
	test(career_totals()==before,"training isolated")
	await process_frame

func battle_loss()->void:
	app.cfg.model=0
	app.cfg.mission=1
	app.start(false)
	var last:=0
	var oldest:=0.
	var ticks:=0
	for i in 9150:
		app._physics_process(1./60.)
		ticks+=1
		if i%5==0:app._process(.067)
		if app.book.incoming.size()>last:
			last=app.book.incoming.size()
			if oldest==0.:oldest=app.stats.clock
		if app.screen!=M.SORTIE:break
		if i%380==0:await process_frame
	print("BATTLE_AUTO incoming=",last," first=",oldest," end=",app.stats.clock," reason=",app.stats.reason," vehicle ",app.units[0].reason)
	test(last>0,"under fire")
	test(app.screen==M.RESULT and app.stats.result==2,"loss by inaction")
	if app.screen==M.RESULT:
		test(app.cfg.attempts==1 and app.cfg.wins[1]==0,"logbook")
		await draw(M.RESULT,"lost")
		result_columns()
		click("examine")
		await draw(M.MECHANIC,"show cause")
		test(app.book.type==1,"incoming active on loss")
		var t:float=app.stats.clock
		for i in last:
			app.book.select(1,i)
			step(9)
			await draw(M.MECHANIC,"incoming")
			test(app.stats.clock==t,"no time movement in records")
		key(KEY_ESCAPE)
		await draw(M.RESULT,"result2")
		key(KEY_ENTER)
		test(app.stats.clock==0. and app.book.incoming.is_empty() and app.units[0].live,"restart from result")
		test(app.cfg.attempts==1,"single result tally")
	app.yard()

func run()->void:
	app=load("res://deployment.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	ui=app.ui
	ui.debug=true
	var start:=Time.get_ticks_msec()
	for car in 2:
		await size_at(Vector2(960,540) if car==0 else Vector2(1920,810))
		await optics(car)
	await size_at(Vector2(1440,810))
	await battle_loss()
	print("ENGAGEMENT LABEL REVIEW ",issues.size()," ",str(issues.keys()).left(350))
	print("ENGAGEMENT ",checks-failures,"/",checks," pages=",pages," rounds on target=",hits," penetrations=",changes," ms=",Time.get_ticks_msec()-start)
	app.queue_free()
	await process_frame
	quit(1 if failures>0 else 0)
