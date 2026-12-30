extends "res://audio/lab/transitions.gd"
## godot --headless --audio-driver Dummy --script res://audio/lab/release.gd
## Keep the original fixtures, private probes and separate Master capture.
const BLOCK:=512 # 4.7.2 mix block. Dummy groups several in each callback.
var master:=AudioEffectCapture.new()
var upstream:=PackedVector2Array()
var pairs:=0
var max_error:=0.
var total:=0
var origin:=0
var boundaries:=0
var last_edge:=0
var guards:=0
var shutdown_done:=false
var saved_links:AudioStreamPlayback
var saved_sent:=0

# 'consumed' is only the read cursor. A command takes effect at the first
# frame not yet produced while holding the driver lock. Keep analysis, buffer
# reads, scene-frame waits and any wait for completion OUTSIDE this section.
func _edge(label:String,command:Callable,target:=-1)->int:
	# For scheduled controls prepare the callable before waiting. As soon
	# as the producer starts its last block, queue for the driver mutex.
	# Test readiness again under that same mutex, then issue the command
	# without a separate unlocked "ready -> act" interval.
	if target>=0:
		var deadline:=Time.get_ticks_msec()+4000
		while true:
			if post.get_pushed_frames()>target-Q:
				AudioServer.lock()
				if post.get_pushed_frames()>=target:break
				AudioServer.unlock()
			if Time.get_ticks_msec()>deadline:
				_check(false,"Dummy stalled before "+label)
				stalled=true
				return -1
			OS.delay_usec(500)
	else:
		AudioServer.lock()
	var at:=post.get_pushed_frames()
	var synced:=pre.get_pushed_frames()==at and master.get_pushed_frames()==at-origin
	command.call()
	var end:=post.get_pushed_frames()
	var after:=pre.get_pushed_frames()==end and master.get_pushed_frames()==end-origin
	AudioServer.unlock()
	_check(synced and after,label+" capture clocks differ")
	_check(at==end,"%s crossed a mix at %d -> %d"%[label,at-origin,end-origin])
	boundaries+=1
	last_edge=at
	return at

func _read_to(end:int)->PackedVector2Array:
	var n:=end-consumed
	var ready:=n>0 and pre.can_get_buffer(n) and post.can_get_buffer(n) and master.can_get_buffer(n)
	_check(ready,"missing or empty capture")
	if not ready:
		stalled=true
		return PackedVector2Array()
	consumed=end
	total+=n
	upstream=pre.get_buffer(n)
	var out:=master.get_buffer(n)
	var send:=post.get_buffer(n)
	_check(out.size()==n and upstream.size()==n and send==out,"incomplete capture or game send differs from Master")
	var high:=0.
	for sample in out:
		if not sample.is_finite():
			_check(false,"non-finite Master sample")
			break
		high=maxf(high,_level(sample))
	live_peak=maxf(live_peak,high)
	_check(high<=db_to_linear(Sound.CEILING_DB)+.00001,"limiter ceiling")
	return out

func _silence(out:PackedVector2Array,first:=0)->void:
	var top:=_peak(out,first,out.size())
	silent_frames+=out.size()-first
	worst_silence=maxf(worst_silence,top)
	_check(first>=0 and first<out.size() and top==0.,"digital zero required from frame %d, peak %s dBFS"%[first,_db(top)])
	if top>0.:
		var first_bad:=_first(out,first,out.size())
		printerr("First nonzero Master frame ",consumed-origin-out.size()+first_bad," (window +",first_bad,")")

func _span(out:PackedVector2Array)->int:
	var n:=out.size()
	while n and out[n-1]==Vector2.ZERO:n-=1
	return n

func _no_events()->bool:
	if not audio.staged.is_empty():return false
	for p in audio.operator_fx:
		if p.playing or p.stream_paused:return false
	for p in audio.one_shots:
		if p.playing or p.stream_paused:return false
	return true

# A nonempty window ends at the NEXT command, never at a stale read.
# Overshoot, including a whole extra callback, belongs to that window.
func _next(quanta:int,label:String,command:Callable)->PackedVector2Array:
	var target:=consumed+quanta*Q
	await _until(target)
	if stalled:return PackedVector2Array()
	var end:=_edge(label,command)
	_check(end>=target,label+" short window")
	return _read_to(end)

# Every previous case ended with a stamped clear. Verify the entire gap.
func _fresh(label:String)->void:
	trial=Command.Ops.VEHICLES[vehicle]+"/"+label
	_pose(vehicle)
	await _until(_mark()+Q)

func _start(first:Callable,garage:=false)->int:
	return _edge("start",func():
		audio.set_master(VOLUME)
		_screen(Mode.YARD if garage else Mode.SORTIE)
		_check(audio.get_child_count()==32 and app.focused,"clean pool and focus")
		audio.begin(yard if garage else driver.snapshot(),garage)
		first.call()
	)

func _gap(start:int)->void:
	_check(start-consumed>=Q,"short reset gap")
	var gap:=_read_to(start)
	if not stalled:_silence(gap)

func _fire()->void:
	var unit:=driver.snapshot()
	audio.report({"kind":"fire","id":0,"p":unit.muzzle},[unit])
	_check(audio.emitted==2 and audio.operator_fx[0].stream==audio.bank["heavy" if vehicle else "main"],"gun and breech")

func _manual()->void:
	# State on entry to _refresh() in pause_game(). Do not invoke the old
	# _refresh() here: its unconditional hold(true) must cancel a release.
	app.screen=Mode.BREAK
	app.previous=Mode.BREAK
	app.planning=false
	audio.pause_manual()

# Give both 2D takes the same individual 60 Hz updates at every callback.
# Fail on a missed deadline instead of skipping steps or trimming a take.
func _drive(start:int,length:int,label:String,finish:Callable)->int:
	var ticks:=1 # the first _tick was issued with start / shot / resume
	var at:=start
	for offset in range(Q,length+1,Q):
		var target:=start+offset
		if offset==length:
			at=_edge(label,finish,target)
		else:
			var due:=floori(offset*60./rate)+1
			at=_edge("drive",_ticks.bind(due-ticks),target)
			ticks=due
		if stalled:return at
		_check(at==target,"scheduled %s at %d, got %d"%[label,target-origin,at-origin])
	return at

func _ticks(count:int)->void:
	for i in count:_tick()

func _pair_cut(soft:bool)->void:
	saved_links=audio.streams.links.get_stream_playback()
	_check(saved_links!=null and audio.streams.links.volume_linear>.02,"active tracks")
	var frozen:=audio.clock
	saved_sent=audio.emitted
	if soft:_manual()
	else:app.pause_game()
	_check(audio.fade_down and audio.streams.links.stream_paused,"instant loop hold")
	audio.update(3.,listener.position,[driver.snapshot()],1.,false,false,[])
	audio.report({"kind":"fire","id":0},[driver.snapshot()])
	_check(audio.clock==frozen and audio.emitted==saved_sent,"paused clock and events")

func _resume_pair()->void:
	_check(_no_events(),"shot still paused or pending")
	app.close_page()
	_check(not audio.fade_down,"instant resume")
	_tick()

func _end_pair()->void:
	_check(audio.streams.links.get_stream_playback()==saved_links,"tracks were restarted")
	_check(_no_events() and audio.emitted==saved_sent,"resume with loops only")
	audio.clear()

func _pair(spec:Array)->void:
	var reference:=PackedVector2Array()
	var native:=PackedVector2Array()
	var hard:=0.
	var hard_cut:=0
	var lead:int=spec[2]*Q
	var shot:int=spec[3]*Q
	for soft:bool in [false,true]:
		await _fresh(spec[0])
		if stalled:return
		var start:=_start(_tick)
		var at:=start
		if shot:
			at=_drive(start,lead,"fire",func():
				_fire()
				_tick()
			)
			if stalled:return
		var cut:=_drive(at,shot if shot else lead,"pause",_pair_cut.bind(soft))
		if stalled:return
		_check(cut-start==lead+shot,"missed scheduled cut")
		_gap(start)
		if stalled:return
		var prior:=_read_to(cut)
		if stalled:return
		_check(_rms(prior,prior.size()-Q,prior.size())>0.,"missing movement")
		if shot:_check(_peak(prior,lead,lead+Q)>.2,"missing shot")
		await _until(cut+2*Q)
		if stalled:return
		var opened:=_edge("resume" if soft else "hard end",_resume_pair if soft else audio.clear)
		var end:=opened
		if soft:
			end=_drive(opened,2*Q,"resume end",_end_pair)
			if stalled:return
		_check(opened-cut>=2*Q,"short pause")
		var paused:=_read_to(opened)
		if stalled:return
		if not soft:
			_silence(paused)
			hard=_level(paused[0]-prior[-1])
			hard_cut=cut
			reference=prior
			native=upstream.slice(0,BLOCK)
			_check(_span(upstream)==BLOCK,"hard hold must hide one native release")
			continue
		var span:=_span(paused)
		_check(span==BLOCK and _first(paused,0,BLOCK)==0,"one native mix block")
		_silence(paused,BLOCK)
		_check(prior.size()==reference.size(),"unequal take lengths")
		var error:=0.
		for i in mini(reference.size(),prior.size()):error=maxf(error,_level(reference[i]-prior[i]))
		for i in BLOCK:error=maxf(error,_level(native[i]-paused[i]))
		max_error=maxf(max_error,error)
		_check(error<.00001,"different input or non-native fade: "+str(error))
		var entry:=_level(paused[0]-prior[-1])
		var exit:=_level(paused[BLOCK]-paused[BLOCK-1])
		_check(exit<db_to_linear(-55.),"large residual step to zero")
		if spec[0]=="attack1":_check(maxf(entry,exit)<hard*.25,"gun edge not reduced by 12 dB")
		var back:=_read_to(end)
		if stalled:return
		_check(_peak(back,0,back.size())>0.,"inaudible return")
		print("PAIR %s hard=%s start=%s end=%s span=%d ms=%.3f resume=%s error=%.9f lead=%d shot=%d hard_cut=%d cut=%d open=%d"%[
			trial,_db(hard),_db(entry),_db(exit),span,1000.*span/rate,_db(_level(back[0])),error,
			(at if shot else cut)-start,cut-at if shot else 0,hard_cut-origin,cut-origin,opened-origin])
		pairs+=1

func _isolated_start(kind:String)->void:
	var key:="heavy" if vehicle else "main"
	if kind in ["pending","playing"]:
		_fire()
		# Real nearby shot without ambient loops. Keep another in flight.
		audio.spot(key,listener.position+Vector3.FORWARD*7.)
		audio._discharge(audio.staged.pop_front())
		audio.spot(key,listener.position+Vector3.FORWARD*353.)
		_check(audio.staged.size()==1 and audio.one_shots[0].playing,"3D and queued gun")
	elif kind=="muted":
		audio.set_master(0.)
		audio.inside(key)
		audio.spot(key,listener.position)
		_check(audio.emitted==0,"events accepted at volume zero")
	# Pending play + Esc must be a single indivisible group.
	saved_sent=audio.emitted
	if kind!="playing":_manual()

func _late_focus()->void:
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_check(app.focused and audio.fade_down and app.screen==Mode.BREAK,"late focus auto-resume")

func _isolated(kind:String)->void:
	await _fresh(kind)
	if stalled:return
	var active:=kind=="playing"
	if active:await physics_frame
	var start:=_start(_isolated_start.bind(kind))
	_gap(start)
	if stalled:return
	if active:
		# Give the 3D player a real physics tick, even at very low render FPS.
		await process_frame
		await _until(_mark()+Q)
		if stalled:return
		var live:=await _next(2,"active shot pause",func():
			_check(audio.one_shots[0].get_playback_position()>.01,"active 3D gun")
			_manual()
		)
		if stalled:return
		_check(_peak(live,0,live.size())>.2,"active gun peak")
	var cut:=last_edge
	_check(cut-start>=2*Q if active else cut==start,"wrong play / pause spacing")
	_check(_no_events(),"transients survived Esc")
	var paused:=await _next(32 if active else 2,"focus or resume",_late_focus if active else app.close_page)
	if stalled:return
	_check(_span(paused)==(BLOCK if active else 0),"release with no previous signal or wrong span")
	_silence(paused,BLOCK if active else 0)
	if active:
		_silence(await _next(1,"resume after focus",app.close_page))
		if stalled:return
	var resumed:=await _next(3,"advance propagation",func():
		audio.update(2.2,listener.position,[driver.snapshot()],1.,false,false,[])
		_check(audio.emitted==saved_sent and _no_events(),"late shot after resume")
		if kind!="muted":audio.clear()
	)
	if stalled:return
	_silence(resumed)
	if kind=="muted":_silence(await _next(2,"muted end",audio.clear))
	guards+=1
	print("ISOLATED ",trial," span=",_span(paused)," paused_frames=",paused.size()," resume_peak=",_peak(resumed,0,resumed.size())," cut=",cut-origin)

func _interrupt_now(action:String)->void:
	if action=="garage":audio.pause_manual()
	else:_manual()
	match action:
		"hard":
			audio.hold(true)
			audio.pause_manual() # cannot soften an existing hard hold
		"focus":
			app._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
			app.close_page()
			_check(not app.focused and app.screen==Mode.BREAK,"unfocused resume")
		"zero":audio.set_master(0.)
		"clear":audio.clear()
		"yard":
			audio.begin(yard,true)
			_screen(Mode.YARD)
		"retry":
			audio.begin(driver.snapshot())
			_screen(Mode.SORTIE)
			_tick()
	_check(AudioServer.is_bus_mute(game_bus),"interrupt must close the bus before the next mix")

func _restore(action:String)->void:
	if action=="focus":
		app._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
		_check(app.focused and audio.fade_down and app.screen==Mode.BREAK,"focus alone resumed battle")
	elif action=="zero":audio.set_master(VOLUME)

func _interrupt(action:String)->void:
	var garage:=action=="garage"
	await _fresh(action)
	if stalled:return
	var first:=func():
		_tick()
		if garage:audio.inside("switch",.19)
		else:_fire()
	_gap(_start(first,garage))
	if stalled:return
	var live:=await _next(1,"Esc + "+action,_interrupt_now.bind(action))
	if stalled:return
	var cut:=last_edge
	_check(_peak(live,0,live.size())>(.001 if garage else .2),"missing input before interrupt")
	var quiet:PackedVector2Array
	if action=="retry":
		# Observe the entire first muted window before the engine's next
		# _process can reopen the bus for the replacement loops.
		var checkpoint:=_edge("restart gate",func():
			_check(AudioServer.is_bus_mute(game_bus),"restart opened before the next process step")
		,cut+Q)
		if stalled:return
		_check(checkpoint-cut>=Q,"short restart silence")
		quiet=_read_to(checkpoint)
	else:
		quiet=await _next(1,"restore "+action,_restore.bind(action))
	if stalled:return
	_silence(quiet)
	_check(_span(upstream)>0,"no release to intercept")
	var resume:=action in ["focus","zero","hard"]
	var finish:=func():
		if resume:
			app.close_page()
			_tick()
		else:
			if action=="retry":_check(audio.emitted==0 and _no_events(),"retry backlog")
			audio.clear()
	var later:=await _next(2,"return or clear",finish)
	if stalled:return
	if action=="retry":_check(_span(later)>0,"retry did not start cleanly")
	else:_silence(later)
	if resume:
		var back:=await _next(2,"return end",func():
			_check(_no_events(),"explicit return backlog")
			audio.clear()
		)
		if stalled:return
		_check(_span(back)>0,"inaudible explicit return")
	guards+=1
	print("STRICT ",trial," zero_from=0 frames=",quiet.size()+(0 if action=="retry" else later.size())," cut=",cut-origin)

func _burst(units:Array)->void:
	audio.report({"kind":"fire","id":0},units)
	audio.spot("heavy",listener.position+Vector3.FORWARD*7.)
	audio.spot("main",listener.position+Vector3.FORWARD*353.)
	audio.update(DT,listener.position,units,1.,false,false,[])

func _rapid_pause()->void:
	_check(audio.staged.size()==1,"missing pending shot")
	var nearby:=audio.one_shots[posmod(audio.slot-1,audio.one_shots.size())]
	_check(nearby.playing and nearby.get_playback_position()>.01,"nearby shot never reached the mixer")
	for j in 16:
		audio.pause_manual()
		audio.pause_manual()
		audio.hold(false)
	audio.pause_manual()
	_check(_no_events(),"rapid pause group")

func _rapid()->void:
	await _fresh("rapid")
	if stalled:return
	var other:=Vehicle.new(1,1-vehicle,1,driver.p+Vector2(0.,-10.),0.,"rival",1)
	other.ground(ground,true)
	var units:=[driver.snapshot(),other.snapshot()]
	var start:=_start(func():
		audio.update(.2,listener.position,units,1.,false,false,[])
		audio.pause_manual() # before the first 3D physics tick
	)
	_gap(start)
	if stalled:return
	var pending:=await _next(1,"motor resume",func():
		audio.hold(false)
		audio.update(DT,listener.position,units,1.,false,false,[])
	)
	if stalled:return
	_silence(pending)
	await _until(consumed+2*Q)
	if stalled:return
	var tracks:AudioStreamPlayback=audio.streams.links.get_stream_playback()
	var motor:AudioStreamPlayback=audio.motors[1].get_stream_playback()
	var pool:=audio.get_children()
	_check(pool.size()==33 and tracks!=null and motor!=null,"moving pool with a rival")
	var cuts:=PackedInt64Array()
	# Issue the local and spatial burst right before Godot's 3D physics
	# processing. Require a mixed 3D voice even with slow process frames.
	await physics_frame
	_read_to(_edge("first burst",_burst.bind(units)))
	if stalled:return
	for i in 8:
		await process_frame
		await _until(_mark()+Q)
		if stalled:return
		var live:=await _next(1,"rapid Esc group",_rapid_pause)
		if stalled:return
		cuts.append(last_edge-origin)
		_check(_peak(live,0,live.size())>.2,"inaudible rapid take")
		await _until(last_edge+Q)
		if stalled:return
		await physics_frame
		var paused:=await _next(1,"rapid return",func():
			audio.hold(false)
			_check(audio.get_children()==pool and audio.streams.links.get_stream_playback()==tracks and
				audio.motors[1].get_stream_playback()==motor,"player or playback churn")
			if i<7:_burst(units)
			else:
				audio.update(2.2,listener.position,units,1.,false,false,[])
				saved_sent=audio.emitted
				_check(saved_sent==8*3 and _no_events(),"rapid resume backlog")
				audio.clear()
		)
		if stalled:return
		_check(_span(paused)==BLOCK,"rapid release")
		_silence(paused,BLOCK)
	guards+=1
	print("RAPID ",trial," cycles=136 duplicate_calls=128 pool=",pool.size()," emitted=",saved_sent,
		" pending_cut=",start-origin," cuts=",cuts)

# Fire-and-forget only for the synchronous start of shutdown(). Godot runs
# clear() and starts releasing the bus before this helper first yields. The
# caller drops the mixer lock immediately and joins the completion below.
func _finish_shutdown(closing:Sound)->void:
	await closing.shutdown()
	shutdown_done=true

func _shutdown_test()->void:
	await _fresh("shutdown")
	if stalled:return
	var closing:=Sound.new()
	root.add_child(closing)
	closing.build(false)
	var bus:=closing._bus
	AudioServer.set_bus_send(AudioServer.get_bus_index(bus),AudioServer.get_bus_name(meter_bus))
	var unit:=driver.snapshot()
	var fired:=_start(func():
		closing.begin(unit)
		closing.report({"kind":"fire","id":0},[unit])
	)
	_gap(fired)
	shutdown_done=false
	var live:=await _next(1,"shutdown immediately after Esc",func():
		closing.pause_manual()
		_finish_shutdown(closing)
		_check(not closing.running and closing._bus==&"Master","shutdown did not start synchronously")
	)
	var cut:=last_edge
	if not stalled:_check(_peak(live,0,live.size())>.2,"live shot before shutdown")
	var deadline:=Time.get_ticks_msec()+4000
	while not shutdown_done and not stalled and Time.get_ticks_msec()<deadline:
		await process_frame
	_check(shutdown_done and AudioServer.get_bus_index(bus)<0,"released the closing instance")
	var freed:=_edge("free",func():closing.free())
	if stalled:return
	await _until(freed+Q)
	if stalled:return
	var quiet:=await _next(3,"shutdown end",audio.clear)
	if stalled:return
	_silence(quiet)
	guards+=1
	print("STRICT ",trial," zero_from=0 frames=",quiet.size()," fired=",fired-origin,
		" cut=",cut-origin," freed=",freed-origin," live_frames=",cut-fired,
		" before_peak=",_db(_peak(live,0,live.size())),
		" extra_before_peak=",_db(_peak(live,Q,live.size())) if live.size()>Q else "n/a",
		" after_peak=",_db(_peak(quiet,0,quiet.size())))

func _guards()->void:
	for tag in ["pending","playing","empty","muted"]:
		await _isolated(tag)
		if stalled:return
	for tag in ["hard","focus","zero","clear","yard","retry","garage"]:
		await _interrupt(tag)
		if stalled:return
	await _rapid()
	if not stalled:await _shutdown_test()

func run()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("Use --headless --audio-driver Dummy")
		quit(1)
		return
	for flag in OS.get_cmdline_user_args():
		if flag!="--require-bank":
			printerr("Only --require-bank is supported. The bank is always mandatory.")
			quit(1)
			return
	if not FileAccess.file_exists(Sound.SOURCE) or FileAccess.get_sha256(Sound.SOURCE)!=BANK_SHA:
		printerr("Expected the supplied TF01 bank at ",Sound.SOURCE)
		quit(1)
		return
	if AudioServer.bus_count!=1 or AudioServer.get_bus_effect_count(0)!=0 or AudioServer.is_bus_mute(0) or AudioServer.get_bus_volume_db(0)!=0.:
		printerr("Run separately in the original project with a clean unity Master")
		quit(1)
		return
	if not _setup():
		await _cleanup()
		quit(1)
		return
	master.buffer_length=6.
	AudioServer.lock()
	AudioServer.add_bus_effect(0,master)
	origin=post.get_pushed_frames()
	var aligned:=origin==pre.get_pushed_frames() and master.get_pushed_frames()==0
	AudioServer.unlock()
	_check(aligned,"initial tap alignment")
	# Only the two private taps may have frames predating Master installation.
	var warmup:=post.get_buffer(origin) if origin else PackedVector2Array()
	var raw:=pre.get_buffer(origin) if origin else PackedVector2Array()
	_check(warmup.size()==origin and raw==warmup and _span(warmup)==0,"unaccounted startup audio")
	consumed=origin
	for m in 2:
		vehicle=m
		await _guards()
		if stalled:break
		for spec in CASES:
			if spec[1]=="pause":await _pair(spec)
			if stalled:break
		if stalled:break
	_check(pairs==20,"all 5D pause pairs")
	_check(guards==26,"incomplete guard cases")
	if not stalled:await _until(consumed+Q)
	AudioServer.lock()
	var end:=post.get_pushed_frames()
	var aligned_end:=end==pre.get_pushed_frames() and end-origin==master.get_pushed_frames()
	AudioServer.remove_bus_effect(0,0)
	AudioServer.unlock()
	_check(aligned_end,"final tap alignment")
	if not stalled:_silence(_read_to(end))
	var lost:=master.get_discarded_frames()+pre.get_discarded_frames()+post.get_discarded_frames()
	_check(lost==0 and total==master.get_pushed_frames() and total==end-origin,"dropped or unread frames")
	await _cleanup()
	_check(AudioServer.get_bus_effect_count(0)==0 and AudioServer.get_bus_volume_db(0)==0. and not AudioServer.is_bus_mute(0),"Master cleanup")
	print("MASTER frames=",total," peak_db=",_db(live_peak)," silent_frames=",silent_frames," silence_peak=",worst_silence,
		" dropped=",lost," max_pair_error=",max_error," boundaries=",boundaries)
	print("RELEASE ",checked-failures,"/",checked," pairs=",pairs," guards=",guards," failures=",failures)
	quit(1 if failures else 0)
