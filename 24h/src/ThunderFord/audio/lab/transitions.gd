extends SceneTree
## Sound boundary measurements. Headless + Dummy only, no playback device.
## godot --headless --audio-driver Dummy --script res://audio/lab/transitions.gd
## Optional: -- --wav=before.wav   (or after.wav, audio/lab/listen.wav)
## The live run always requires field.bin. A WAV is an additional cross-check.
const Command=preload("res://command.gd")
const Mode=Command.Mode
const Sound=preload("res://audio/engine.gd")
const Flat=preload("res://forces/lab/flat.gd")
const Vehicle=preload("res://forces/vehicle.gd")
const DT:=1./60.
const VOLUME:=.72 # same as listen.gd
const Q:=4096 # scheduling unit in stereo frames. Actual cut offsets are measured.
const BANK_SHA:="67f6f7843fb912d83c3c583e6544bb60c016b4b6ec107b5383650c4a68cbe706"
# Tag, action, lead in Q, Q from local fire to command (0 = no shot).
# Every case starts a fresh take. No scanning for a favourable phase.
const CASES:=[
	["drive1","pause",4,0],["drive2","pause",7,0],
	["drive3","pause",11,0],["drive4","pause",16,0],
	["attack1","pause",5,1],["attack2","pause",5,2],["attack3","pause",5,3],
	["decay1","pause",5,6],["decay2","pause",5,11],["decay3","pause",5,19],
	["yard-drive","menu",6,0],["yard-shot","menu",5,2],
	["clear-drive","clear",8,0],["clear-tail","clear",5,7],
	["focus-drive","blur",9,0],["focus-shot","blur",5,1],
	["focus-yard","yard_blur",8,0],["zero-shot","zero",5,2],
	["live-yard","live_menu",5,2],["live-retry","live_retry",7,0]
]

var app:Command
var audio:Sound
var listener:Camera3D
var ground:=Flat.new()
var driver:Vehicle
var yard:Dictionary
var vehicle:=0
var trial:=""
var rate:=0
var game_bus:=-1
var meter_bus:=-1
var tap_slot:=-1
var old_send:StringName
var initial_buses:=0
var pre:=AudioEffectCapture.new()
var post:=AudioEffectCapture.new()
var consumed:=0
var checked:=0
var failures:=0
var stalled:=false
var silent_frames:=0
var zero_frames:=0
var live_peak:=0.
var worst_silence:=0.
var results:Array[Dictionary]=[]

func _initialize()->void:call_deferred("run")

func _check(ok:bool,reason:String)->void:
	checked+=1
	if ok:return
	failures+=1
	printerr("FAIL ",trial," ",reason)

static func _level(v:Vector2)->float:
	return maxf(absf(v.x),absf(v.y))

static func _db(value:float)->String:
	return "%.2f"%linear_to_db(value) if value>0. else "-inf"

static func _peak(data:PackedVector2Array,a:int,b:int)->float:
	var top:=0.
	for i in range(a,b):top=maxf(top,_level(data[i]))
	return top

static func _rms(data:PackedVector2Array,a:int,b:int)->float:
	var sum:=0.
	for i in range(a,b):sum+=data[i].length_squared()
	return sqrt(sum/(2.*maxi(1,b-a)))

static func _p95(data:PackedVector2Array,cut:int,hz:int)->float:
	var steps:=PackedFloat32Array()
	for i in range(maxi(1,cut-roundi(.005*hz)),cut):
		steps.append(_level(data[i]-data[i-1]))
	steps.sort()
	return steps[ceili(.95*steps.size())-1]

static func _first(data:PackedVector2Array,a:int,b:int)->int:
	for i in range(a,b):
		if data[i]!=Vector2.ZERO:return i
	return b

func _setup()->bool:
	initial_buses=AudioServer.bus_count
	rate=roundi(AudioServer.get_mix_rate())
	listener=Camera3D.new()
	root.add_child(listener)
	listener.current=true
	# Higher-numbered buses send to lower-numbered buses. This unity relay
	# observes the game AFTER its mute control, with no effects added to Master.
	meter_bus=initial_buses
	AudioServer.add_bus()
	AudioServer.set_bus_name(meter_bus,"TF5D_meter_"+str(get_instance_id()))
	audio=Sound.new()
	root.add_child(audio)
	audio.build(false)
	game_bus=AudioServer.get_bus_index(audio._bus)
	_check(game_bus>meter_bus and not audio.muted,"live private game bus")
	_check(audio.bank.size()==24 and audio.streams.size()==8,"TF01 bank")
	_check(audio.get_child_count()==32,"original voice pools")
	if failures:return false
	old_send=AudioServer.get_bus_send(game_bus)
	tap_slot=AudioServer.get_bus_effect_count(game_bus)
	_check(tap_slot>=1 and AudioServer.get_bus_effect(game_bus,0) is AudioEffectLimiter,"game limiter")
	pre.buffer_length=6.
	post.buffer_length=6.
	# Install both clocks together. 'pre' sees the limiter output BEFORE
	# mute. 'post' sees exactly what this game would send downstream.
	AudioServer.lock()
	AudioServer.set_bus_send(meter_bus,old_send)
	AudioServer.set_bus_send(game_bus,AudioServer.get_bus_name(meter_bus))
	AudioServer.add_bus_effect(game_bus,pre)
	AudioServer.add_bus_effect(meter_bus,post)
	AudioServer.unlock()
	_check(AudioServer.get_bus_send(game_bus)==AudioServer.get_bus_name(meter_bus),"capture route")
	_check(AudioServer.get_bus_volume_db(meter_bus)==0. and not AudioServer.is_bus_mute(meter_bus),"unity relay")
	# As in lifecycle.gd, use the real screen/focus handlers without the
	# renderer, profile, window or map. This Command never enters the tree.
	app=Command.new()
	app.audio=audio
	app.rig=Command.Sight.new(listener)
	app.ui=Command.UI.new()
	app.section=Command.XRay.new()
	app.ready_for_input=true
	audio.set_master(VOLUME)
	print("GODOT ",Engine.get_version_info().string," Dummy Hz=",rate," volume=",VOLUME," Q=",Q)
	print("BANK ",Sound.SOURCE," SHA256=",FileAccess.get_sha256(Sound.SOURCE))
	return not failures

func _cleanup()->void:
	if is_instance_valid(app):
		app.ui.free()
		app.section.free()
		app.free()
	if is_instance_valid(audio):
		audio.clear()
		if tap_slot>=0:
			AudioServer.lock()
			AudioServer.remove_bus_effect(game_bus,tap_slot)
			AudioServer.set_bus_send(game_bus,old_send)
			AudioServer.remove_bus_effect(meter_bus,0)
			AudioServer.unlock()
		await audio.shutdown()
		audio.free()
	if meter_bus>0:AudioServer.remove_bus(meter_bus)
	if is_instance_valid(listener):listener.free()
	_check(AudioServer.bus_count==initial_buses,"private buses released")

# No sleep, polling spin or render-time approximation. Use a short counter
# snapshot between callbacks, with no audio lock around gameplay or awaits.
func _mark()->int:
	AudioServer.lock()
	var a:=pre.get_pushed_frames()
	var b:=post.get_pushed_frames()
	AudioServer.unlock()
	_check(a==b,"tap clocks differ")
	return b

func _until(at_least:int)->void:
	var deadline:=Time.get_ticks_msec()+4000
	while post.get_pushed_frames()<at_least:
		if Time.get_ticks_msec()>deadline:
			_check(false,"Dummy stalled")
			stalled=true
			return
		await process_frame

func _screen(mode:int)->void:
	app.screen=mode
	app.previous=mode
	app._refresh()

func _pose(model:int)->void:
	driver=Vehicle.new(0,model,0,Vector2.ZERO,0.,"player",1)
	driver.ground(ground,true)
	driver.articulate()
	yard=driver.snapshot()
	# Bring the actual transmission up to speed, identically for every take.
	for i in 210:driver.drive(ground,DT,{"throttle":1.})
	driver.articulate()
	_check(driver.speed>9.,"moving fixture")
	listener.position=driver.pose.origin+Vector3(0,2,4)

func _tick()->void:
	if audio.menu:
		audio.update(DT,Vector3.ZERO,[yard],0.,false,false,[])
		return
	driver.drive(ground,DT,{"throttle":1.})
	driver.articulate()
	listener.position=driver.pose.origin+Vector3(0,2,4)
	audio.update(DT,listener.position,[driver.snapshot()],1.,false,false,[])

func _live(start:int,frames:int)->void:
	var ticks:=0
	var at:=start
	while at-start<frames:
		var due:=floori((at-start)*60./rate)
		while ticks<=due:
			_tick()
			ticks+=1
		await _until(at+1)
		if stalled:return
		at=_mark()

func _cut(action:String)->void:
	match action:
		"pause":app.pause_game()
		"blur":app._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		"yard_blur":app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		"menu","live_menu":
			audio.begin(yard,true)
			_screen(Mode.YARD)
		"clear":audio.clear()
		"live_retry":audio.begin(driver.snapshot())
		"zero":audio.set_master(0.)

func _resume(action:String)->void:
	match action:
		"blur","pause":app.close_page()
		"yard_blur":app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		"clear":audio.begin(driver.snapshot())
		"zero":audio.set_master(VOLUME)
		"menu":pass # the first garage update starts the new loops

func _case(spec:Array)->void:
	var tag:String=spec[0]
	var action:String=spec[1]
	var lead:int=spec[2]*Q
	var shot:int=spec[3]*Q
	var instant:=action in ["live_retry","live_menu"]
	trial="%s/%s"%[Command.Ops.VEHICLES[vehicle],tag]
	audio.clear()
	await _until(_mark()+Q)
	if stalled:return
	_pose(vehicle)
	var garage:=action=="yard_blur"
	_screen(Mode.YARD if garage else Mode.SORTIE)
	var start:=_mark()
	audio.begin(yard if garage else driver.snapshot(),garage)
	await _live(start,lead)
	if stalled:return
	var fired:=_mark()
	if shot:
		var snapshot:=driver.snapshot()
		audio.report({"kind":"fire","id":0,"p":snapshot.muzzle},[snapshot])
		_check(audio.emitted==2 and audio.operator_fx[0].stream==audio.bank["main" if vehicle==0 else "heavy"],"shot and breech")
		await _live(fired,shot)
		if stalled:return
	var frozen:=audio.clock
	var loop:AudioStreamPlayback=audio.streams.idle.get_stream_playback()
	_check(loop!=null,"live engine before transition")
	var cut:=_mark()
	_cut(action)
	_check(cut==_mark(),"command crossed a driver callback, rerun this take")
	if action=="clear":_check(not audio.running and audio.clock==0.,"stopped before restart")
	if action=="zero":_check(audio.volume==0. and not audio.streams.idle.playing,"zero stopped the loop")
	if action in ["menu","live_menu","live_retry"]:
		_check(audio.clock==0. and audio.emitted==0 and not audio.streams.idle.playing,"clean replacement state")
	var opened:=cut
	if not instant:
		if action in ["pause","blur","yard_blur"]:
			_check(audio.fade_down and audio.streams.idle.stream_paused,"paused loop immediately")
			audio.update(.25,listener.position,[driver.snapshot()],1.,false,false,[])
			_check(audio.clock==frozen,"held audio clock")
		if action=="zero":
			audio.report({"kind":"fire","id":0},[driver.snapshot()])
			_tick()
			_check(audio.emitted==2 and audio.staged.is_empty(),"muted shot rejected")
		await _until(cut+2*Q)
		if stalled:return
		if action=="blur":
			_check(not app.focused and app.screen==Mode.BREAK,"focus loss enters pause")
			app.close_page()
			app._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
			_check(app.focused and app.screen==Mode.BREAK and audio.fade_down,"focus alone must not resume")
			await _until(_mark()+Q)
			if stalled:return
		opened=_mark()
		_resume(action)
		_check(opened==_mark(),"return crossed a driver callback")
	_check(app.focused and audio.running and not audio.fade_down and audio.volume==VOLUME,"return state")
	_check(audio.menu==(action in ["menu","live_menu","yard_blur"]),"correct destination")
	await _live(opened,4*Q if instant else 2*Q)
	if stalled:return
	if action in ["pause","blur","yard_blur"]:
		_check(audio.streams.idle.get_stream_playback()==loop,"resume kept the same playback")
	else:
		_check(audio.streams.idle.get_stream_playback()!=loop,"old playback cleared")
	var end:=_mark()
	var count:=end-consumed
	var ready:=count>0 and pre.can_get_buffer(count) and post.can_get_buffer(count)
	_check(ready,"paired contiguous capture")
	if not ready:
		stalled=true
		return
	var raw:=pre.get_buffer(count)
	var out:=post.get_buffer(count)
	_check(raw.size()==count and out.size()==count,"all frames read")
	if raw.size()==count and out.size()==count:
		_measure(action,raw,out,start-consumed,fired-consumed if shot else -1,cut-consumed,opened-consumed)
	consumed=end
	_check(audio.get_child_count()==32,"stable player count")

func _measure(action:String,raw:PackedVector2Array,out:PackedVector2Array,start:int,fired:int,cut:int,opened:int)->void:
	var live_start:=start+Q
	var instant:=opened==cut
	var end:=out.size()
	var finite:=true
	var mismatch:=0.
	for i in end:
		if not out[i].is_finite() or not raw[i].is_finite():
			finite=false
			break
		live_peak=maxf(live_peak,_level(out[i]))
		if i>=start and i<cut:mismatch=maxf(mismatch,_level(raw[i]-out[i]))
	_check(finite,"non-finite capture")
	_check(mismatch==0.,"unity path before the command")
	_check(_rms(out,cut-Q,cut)>0.,"audible before cut")
	if fired>=0:
		_check(_peak(out,fired,mini(cut,fired+3*Q))>.2,"real gun attack")
		if trial.ends_with("/attack1"):
			# Sensitivity to phase within one callback. These are readings
			# from the uninterrupted shot, NOT eight separate pause calls.
			var points:=PackedStringArray()
			for k in range(512,Q+1,512):points.append(_db(_level(out[fired+k-1])))
			print("PHASE ",trial," last L/R max every 512 captured frames, dBFS: ",", ".join(points))
	# For a same-frame begin+update only the first muted output quantum
	# belongs to the old take. The next sound is the newly started vehicle.
	var silence_end:=cut+Q if instant else opened
	var silent:=_peak(out,cut,silence_end)
	worst_silence=maxf(worst_silence,silent)
	silent_frames+=silence_end-cut
	if action=="zero":zero_frames+=silence_end-cut
	_check(silent==0.,"output must be exactly zero from first sample")
	var onset:=_first(out,silence_end,end)
	_check(onset<end and _rms(out,end-Q,end)>0.,"audible return")
	_check(_peak(out,onset,end)<=db_to_linear(Sound.CEILING_DB)+.00001,"peak on return")
	# Use the sample immediately before the recorded command even if it
	# happens to be zero. Do not hunt backwards for a larger discontinuity.
	var last:=out[cut-1]
	var hard:=_level(out[cut]-last)
	var local_step:=_p95(out,cut,rate)
	var whole:=_rms(out,live_start,cut)
	var first:=_level(out[onset]) if onset<end else 0.
	var entry:=_level(out[silence_end])
	var delay:=onset-opened
	var age:=cut-(fired if fired>=0 else start)
	var record:={"tag":trial,"action":action,"model":vehicle,"step":hard,"p95":local_step,
		"entry":entry,"first":first,"delay":delay,"rms":whole,"instant":instant}
	var detail:="new mix in same frame"
	if not instant:
		# The native release exists upstream of the mute, and is NEVER sent
		# to the output. Measure both its end and the number of violations
		# it would cause if used as a substitute for immediate silence.
		var n:=0
		var tail_end:=cut
		for i in range(cut,opened):
			if raw[i]!=Vector2.ZERO:
				n+=1
				tail_end=i+1
		var native_end:=_level(raw[tail_end-1]) if n else hard
		var native_start:=_level(raw[cut]-last)
		var tail_peak:=_peak(raw,cut,opened)
		record["native"]=native_end
		record["native_start"]=native_start
		record["nonzero"]=n
		record["tail_peak"]=tail_peak
		record["span"]=tail_end-cut
		detail="native_start=%s native_end=%s internal_peak=%s nonzero=%d span=%d"%[
			_db(native_start),_db(native_end),_db(tail_peak),n,tail_end-cut]
		if action in ["pause","blur","yard_blur"]:
			_check(audio.streams.idle.playing,"resumed idle loop")
		if action in ["menu","clear","zero"]:
			_check(audio.staged.is_empty() and audio.motors.is_empty(),"no stale queue or motors")
	results.append(record)
	print("EDGE %s %s=%d (%.2f ms) L=%.8f R=%.8f step=%s p95=%s rms=%s silent=%d peak=%.8f return0=%s first=%s lag=%d %s"%[
		trial,"shot" if fired>=0 else "drive",age,1000.*age/rate,last.x,last.y,_db(hard),_db(local_step),
		_db(whole),silence_end-cut,silent,_db(entry),_db(first),delay,detail])

func _summary()->void:
	for model in 2:
		var hard:=PackedFloat32Array()
		var native:=PackedFloat32Array()
		var tails:=PackedInt32Array()
		var return_max:=0.
		var first_max:=0.
		var tail_max:=0.
		var release_start:=0.
		var release_span:=0
		var higher:=0
		var worst:=""
		var max_step:=-1.
		for row in results:
			if row.model!=model:continue
			hard.append(row.step)
			if row.step>max_step:
				max_step=row.step
				worst=row.tag
			if row.step>row.p95:higher+=1
			return_max=maxf(return_max,row.entry)
			first_max=maxf(first_max,row.first)
			if not row.instant:
				native.append(row.native)
				tails.append(row.nonzero)
				tail_max=maxf(tail_max,row.tail_peak)
				release_start=maxf(release_start,row.native_start)
				release_span=maxi(release_span,row.span)
		if native.is_empty():continue
		hard.sort()
		native.sort()
		tails.sort()
		print("MODEL %s cuts=%d above_p95=%d worst=%s max_step=%s p50_step=%s return0_max=%s first_max=%s"%[
			Command.Ops.VEHICLES[model],hard.size(),higher,worst,_db(hard[-1]),_db(hard[(hard.size()-1)/2]),_db(return_max),_db(first_max)])
		print("PRE-MUTE isolated=%d start_max=%s end_max=%s p50_end=%s internal_peak=%s nonzero_min=%d nonzero_max=%d span_max=%.3f ms"%[
			native.size(),_db(release_start),_db(native[-1]),_db(native[(native.size()-1)/2]),
			_db(tail_max),tails[0],tails[-1],1000.*release_span/rate])
	print("OUTPUT paired_frames=",consumed," silent_frames=",silent_frames," zero_volume_frames=",zero_frames,
			" silence_peak=",worst_silence," peak_db=",_db(live_peak)," dropped=",pre.get_discarded_frames()+post.get_discarded_frames())

static func _sample(pcm:PackedByteArray,frame:int)->Vector2:
	return Vector2(pcm.decode_s16(4*frame),pcm.decode_s16(4*frame+2))/32768.

# Read the file written by the *unmodified* listen.gd. Find the long
# stereo-zero interval around its known silent window. The edge may differ
# by a PCM quantisation zero from an exact live mixer command timestamp.
func _wav(path:String)->void:
	trial="WAV"
	var wav:=AudioStreamWAV.load_from_file(path)
	if wav==null or wav.format!=AudioStreamWAV.FORMAT_16_BITS or not wav.stereo:
		_check(false,"expected 16-bit interleaved stereo from listen.gd")
		return
	var hz:=wav.mix_rate
	var pcm:=wav.data
	var size:=pcm.size()/4
	if hz<=0 or size!=roundi(19.5*hz):
		_check(false,"listen.gd duration must be 19.5 s")
		return
	print("LISTEN WAV stereo frames=",size," Hz=",hz," PCM16")
	for m in 2:
		for pos in [8.16,9.71]:
			var pause:bool=pos<9.
			var probe:=roundi((m*9.75+pos)*hz)
			var a:=probe
			var b:=probe
			while a>0 and pcm.decode_s32((a-1)*4)==0:a-=1
			while b<size and pcm.decode_s32(b*4)==0:b+=1
			trial=Command.Ops.VEHICLES[m]+("/pause" if pause else "/clear")
			var target:float=m*9.75+(7.9 if pause else 9.55)
			var valid:=a>hz*.01 and absi(a-roundi(target*hz))<hz*.125 and b-a>hz*.09
			_check(valid,"missing or misplaced stereo-zero interval")
			if not valid:continue
			var left:=_sample(pcm,a-1)
			var right:=_sample(pcm,a)
			var before:=PackedVector2Array()
			for i in range(a-roundi(.005*hz)-1,a):before.append(_sample(pcm,i))
			var step:=_level(right-left)
			var typical:=_p95(before,before.size(),hz)
			_check(step>0. and right==Vector2.ZERO and typical>0.,"measurable edge")
			if pause:_check(b<size and b-a>hz*.25,"pause did not lead to a return")
			var after:=_db(_level(_sample(pcm,b))) if b<size else "EOF"
			print("WAV %s frame=%d time=%.6f L=%d R=%d step=%s p95=%s zero=%d next=%s"%[
				trial,a,float(a)/hz,pcm.decode_s16((a-1)*4),pcm.decode_s16((a-1)*4+2),_db(step),_db(typical),b-a,after])

func run()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("Use --headless --audio-driver Dummy. No hardware output allowed.")
		quit(1)
		return
	if not FileAccess.file_exists(Sound.SOURCE) or FileAccess.get_sha256(Sound.SOURCE)!=BANK_SHA:
		printerr("Expected original TF5D bank ",Sound.SOURCE," with SHA-256 ",BANK_SHA)
		quit(1)
		return
	var path:=""
	var only:=false
	for flag in OS.get_cmdline_user_args():
		if flag=="--require-bank":continue # mandatory even without the flag
		if flag=="--wav-only":only=true
		elif flag in ["--wav=before.wav","--wav=after.wav","--wav=audio/lab/listen.wav"]:
			path="res://"+flag.get_slice("=",1)
		else:
			printerr("Use --wav=before.wav, --wav=after.wav or --wav=audio/lab/listen.wav, optionally --wav-only")
			quit(1)
			return
	if only and path.is_empty():
		printerr("--wav-only needs --wav=...")
		quit(1)
		return
	if not path.is_empty():
		if not FileAccess.file_exists(path):
			printerr("Run listen.gd first. Missing ",path)
			quit(1)
			return
		_wav(path)
		if only or failures:
			print("WAV CHECK ",checked-failures,"/",checked)
			quit(1 if failures else 0)
			return
	if not _setup():
		await _cleanup()
		quit(1)
		return
	for m in 2:
		vehicle=m
		for spec in CASES:
			await _case(spec)
			if stalled:break
		if stalled:break
	_check(results.size()==CASES.size()*2,"all transitions")
	_check(pre.get_discarded_frames()==0 and post.get_discarded_frames()==0,"no dropped frames")
	_check(live_peak>.2 and live_peak<=db_to_linear(Sound.CEILING_DB)+.00001,"unscaled live mix and ceiling")
	_check(silent_frames>0 and zero_frames>0 and worst_silence==0.,"strict mute and pause")
	_summary()
	await _cleanup()
	print("TRANSITIONS ",checked-failures,"/",checked," cases=",results.size()," failures=",failures)
	quit(1 if failures else 0)
