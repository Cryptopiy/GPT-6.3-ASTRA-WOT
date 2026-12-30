extends SceneTree
## From the project root, with the original TF01 bank:
## godot --headless --audio-driver Dummy --log-file audio/lab/listen.log --script res://audio/lab/listen.gd
## Optional -- before.wav or -- after.wav selects only the file name.
## To record the baseline use this same script in the unmodified project.
const Audio=preload("res://audio/engine.gd")
const Fight=preload("res://forces/battle.gd")
const Flat=preload("res://forces/lab/flat.gd")
const Sight=preload("res://director/observer.gd")
const Ops=preload("res://director/operation.gd")
const HZ:=60
const DT:=1./HZ
const PART:=585 # 9.75 s per vehicle, including a quiet gap at the end
const VOLUME:=.72
var audio:Audio
var camera:Camera3D
var rig:Sight
var sim:Fight
var capture:=AudioEffectCapture.new()
var rate:=0
var take:=PackedVector2Array()
var failures:=0

func _initialize()->void:call_deferred("run")

func expect(ok:bool,label:String)->void:
	if ok:return
	failures+=1
	printerr("FAILED ",label)

func _begin(model:int)->void:
	sim=Fight.new(Flat.new(),3,model,1)
	# Isolate the player from the range targets' engines and AI.
	for i in range(1,sim.vehicles.size()):sim.vehicles[i].active=false
	var s:Dictionary=sim.sample()[0]
	rig=Sight.new(camera)
	rig.reset(s)
	rig.tilt=.08 # aim clear of the ground for an unobscured report
	audio.begin(s)
	print(Ops.VEHICLES[model]," / ",Ops.NAMES[model]," at ",float(take.size())/rate," s")

func _step(tick:int)->void:
	var frame:=tick%PART
	if frame==0:_begin(0 if tick<PART else 1)
	if frame==573:
		expect(sim.shots==1 and sim.vehicles[0].faults.is_empty(),"shot / completed repair")
		expect(audio.staged.is_empty() and audio.slot==1,"one propagated gunshot")
		audio.clear()
	if frame>=573:return
	if frame==474:audio.hold(true)
	if frame>=474 and frame<501:return
	if frame==501:audio.hold(false)
	var state:Dictionary=sim.sample()[0]
	if frame==321 or frame==456:
		rig.change_scope(1 if frame==321 else 0,state)
		audio.inside("switch",.19)
	rig.advance(DT,state,sim.land,sim)
	# Drive, brake to a stop, pivot, accelerate through a shallow ford.
	var gas:=1. if (frame>=39 and frame<119) or (frame>=210 and frame<302) else 0.
	var steer:=1. if frame>=156 and frame<210 else 0.
	var brake:=(frame>=119 and frame<156) or frame>=302
	var wet:=frame>=234 and frame<317
	# Supply only the last part of a track repair. The simulation consumes
	# the repair control, the remaining work and the completion edge.
	if frame==513:sim.vehicles[0].faults["left"]=.55
	sim.step(DT,{"throttle":gas,"steer":steer,"brake":brake,"trigger":frame==357,
		"yaw":rig.target_angles.x,"pitch":rig.target_angles.y,"repair":frame==513})
	var units:=sim.sample()
	var sent:=audio.emitted
	for event in sim.events:
		audio.report(event,units)
		if event.kind=="fire":
			rig.trauma(.64,true)
			expect(audio.emitted==sent+2,"local gun and breech")
	if frame==396:
		# Matching gun on the left / right, 182 m away: 0.5 s of flight
		# in the game's sound model. Use the normal delayed 3D event path.
		var side:=-1. if sim.model==0 else 1.
		var offset:=camera.global_basis*Vector3(.6*side,0.,-.8)*182.
		audio.report({"kind":"fire","id":1+sim.model,"p":camera.global_position+offset},units)
		expect(audio.staged.size()==1 and absf(audio.staged[0].time-audio.clock-.5)<.005,"distant gun scheduled")
	audio.update(DT,camera.global_position,units,gas,wet,rig.scope>0,sim.shells)
	if frame==422:expect(audio.slot==0,"distant gun too early")
	if frame==429:expect(audio.slot==1,"distant gun late")
	if state.fixing and not units[0].fixing:
		expect(audio.emitted==sent+1 and audio.operator_fx[audio.slot2-1].stream==audio.bank.seat,"repair cue")
	if frame==201:expect(absf(units[0].speed)<.01 and absf(sim.vehicles[0].angular)>.6,"pivot")
	if frame==290:expect(audio.streams.ford.playing,"ford")
	if frame==355:expect(audio.mix<.78,"optic")
	if frame==513:expect(units[0].fixing,"repair began")

func _record()->void:
	var length:=roundi(2.*PART*rate/HZ)
	var tick:=0
	var deadline:=Time.get_ticks_msec()+3000
	# Sync to one complete driver callback before starting. The capture
	# clock, not render FPS or the wall clock, schedules the 60 Hz inputs.
	while capture.get_frames_available()==0:
		if Time.get_ticks_msec()>deadline:
			expect(false,"no audio clock")
			return
		await process_frame
	# A Dummy callback may push several mix blocks. Snapshot its boundary
	# under the driver lock, never while it is partway through a callback.
	AudioServer.lock()
	capture.clear_buffer()
	var origin:=capture.get_pushed_frames()
	AudioServer.unlock()
	while take.size()<length:
		var due:=mini(2*PART-1,roundi(float(take.size())*HZ/rate))
		while tick<=due:
			_step(tick)
			tick+=1
		while capture.get_frames_available()==0:
			if Time.get_ticks_msec()>deadline:
				expect(false,"stalled audio clock")
				return
			await process_frame
		deadline=Time.get_ticks_msec()+3000
		AudioServer.lock()
		var n:=mini(capture.get_frames_available(),length-take.size())
		AudioServer.unlock()
		var block:=capture.get_buffer(n)
		if block.size()!=n:
			expect(false,"incomplete audio block")
			return
		take.append_array(block)
	expect(capture.get_discarded_frames()==0 and capture.get_pushed_frames()-origin>=length,"lost frames")
	expect(tick>PART+573,"incomplete sequence")

func _measure(model:int,tag:String,a:float,b:float,silent:=false)->void:
	var start:=model*PART*DT
	var first:=roundi((start+a)*rate)
	var end:=roundi((start+b)*rate)
	var energy:=0.
	var side:=0.
	var channels:=Vector2.ZERO
	var high:=0.
	for i in range(first,end):
		var v:=take[i]
		energy+=v.length_squared()*.5
		channels+=v*v
		side+=(v.x-v.y)*(v.x-v.y)*.25
		high=maxf(high,maxf(absf(v.x),absf(v.y)))
	expect(high==0. if silent else high>0.,tag)
	if tag=="gun":expect(high>.2,"missing gun attack")
	if tag=="repair":expect(high>.13,"missing repair attack")
	if tag=="far":
		var balance:=linear_to_db(sqrt(maxf(channels.x,1.e-20)/maxf(channels.y,1.e-20)))
		expect(balance>.2 if model==0 else balance<-.2,"distant gun direction")
		print("Distant gun L/R %+.2f dB"%balance)
	var rms:=sqrt(energy/(end-first))
	print("%s %-8s RMS %6.2f  peak %6.2f dBFS  side %5.1f%%"%[Ops.VEHICLES[model],
		tag,linear_to_db(rms),linear_to_db(high),100.*sqrt(side/maxf(1.e-20,energy))])

func _save(path:String)->void:
	var pcm:=PackedByteArray()
	pcm.resize(take.size()*4)
	var high:=0.
	for i in take.size():
		var v:=take[i]
		if not v.is_finite():
			expect(false,"non-finite output")
			return
		high=maxf(high,maxf(absf(v.x),absf(v.y)))
		# Signed PCM conversion only. No gain, dither, fades or resampling.
		pcm.encode_s16(i*4,roundi(v.x*32768.))
		pcm.encode_s16(i*4+2,roundi(v.y*32768.))
	expect(high>0. and high<=db_to_linear(-1.2)+.00001,"Master peak")
	if failures:return
	var wav:=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=rate
	wav.stereo=true
	wav.data=pcm
	var error:=wav.save_to_wav(path)
	expect(error==OK,"write "+path+" "+error_string(error))
	if error!=OK:return
	var saved:=AudioStreamWAV.load_from_file(path)
	expect(saved!=null and saved.stereo and saved.mix_rate==rate and saved.format==wav.format and saved.data==pcm,"PCM readback")
	print("Master -> %s  %d frames  %d Hz  16-bit stereo  peak %.4f dBFS  dropped %d"%[
		path,take.size(),rate,linear_to_db(high),capture.get_discarded_frames()])

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("Use --headless --audio-driver Dummy")
		quit(1)
		return
	if args.size()>1 or (args.size()==1 and args[0] not in ["before.wav","after.wav"]):
		printerr("Optional output: -- before.wav or -- after.wav")
		quit(1)
		return
	if not FileAccess.file_exists(Audio.SOURCE):
		printerr("Missing ",Audio.SOURCE)
		quit(1)
		return
	var path:="res://audio/lab/listen.wav" if args.is_empty() else "res://"+args[0]
	audio=Audio.new()
	camera=Camera3D.new()
	root.add_child(audio)
	root.add_child(camera)
	audio.build(false)
	if audio.bank.size()!=24 or audio.streams.size()!=8 or audio.muted:
		printerr("Expected the live 24-sound bank")
		quit(1)
		return
	audio.set_master(VOLUME)
	rate=roundi(AudioServer.get_mix_rate())
	var slot:=AudioServer.get_bus_effect_count(0)
	capture.buffer_length=2.
	AudioServer.add_bus_effect(0,capture)
	await _record()
	AudioServer.remove_bus_effect(0,slot)
	await audio.shutdown()
	if not failures:
		for i in 2:
			_measure(i,"idle",.2,.6)
			_measure(i,"soil",1.3,1.95)
			_measure(i,"pivot",3.,3.5)
			_measure(i,"ford",4.45,5.1)
			_measure(i,"scope",5.7,5.94)
			_measure(i,"gun",5.95,6.4)
			_measure(i,"far",7.1,7.5)
			_measure(i,"pause",8.05,8.3,true)
			_measure(i,"resume",8.46,8.75)
			_measure(i,"repair",9.08,9.48)
			_measure(i,"reset",9.69,9.74,true)
		_save(path)
	print("LISTEN failures=",failures)
	quit(1 if failures else 0)
