extends SceneTree
## godot --headless --audio-driver Dummy --script res://audio/lab/lifecycle.gd
## Append -- --require-bank to fail if the production TF01 bank is absent.
## -- --test-logic also exercises deployment.tscn with the full project data.
const Command=preload("res://command.gd")
const M=Command.Mode
const Audio=preload("res://audio/engine.gd")
const Flat=preload("res://forces/lab/flat.gd")
const Vehicle=preload("res://forces/vehicle.gd")
const LOOPS:=["idle","labour","drive","links","earth","air","ford","fire"]
const CUES:=["main","heavy","seat","clang","punch","glance","earthburst","eruption",
	"splash","timber","glass","stone","hiss","load","pass","switch"]
const TAGS:=LOOPS+CUES
const DT:=1./60.
const CYCLES:=10
var audio:Audio
var app:Command
var listener:Camera3D
var capture:=AudioEffectCapture.new()
var checks:=0
var failures:=0
var frames:=0
var peak:=0.
var silent_frames:=0
var silent_peak:=0.
var zero_frames:=0
var zero_peak:=0.
var probe:=false
var cycle:=0
var completed:=0
var scene_cycles:=0

func _initialize()->void:call_deferred("run")

func expect(ok:bool,label:String)->void:
	checks+=1
	if ok:return
	failures+=1
	printerr("FAILED [",cycle,"] ",label)

# Distinct periodic probes and short decaying pulses. Test memory only, never
# written to res:// and never substituted for a present but invalid bank.
func _probe_bank()->void:
	const RATE:=16000
	for tag in TAGS:
		var looped:bool=tag in LOOPS
		var count:=RATE if looped else RATE/2
		var hz:=_frequency(tag)
		var pcm:=PackedByteArray()
		pcm.resize(2*count)
		for n in count:
			var envelope:=1. if looped else 1.-float(n)/count
			pcm.encode_s16(2*n,roundi(28000.*envelope*sin(TAU*hz*n/RATE)))
		var wave:=AudioStreamWAV.new()
		wave.format=AudioStreamWAV.FORMAT_16_BITS
		wave.mix_rate=RATE
		wave.data=pcm
		if looped:
			wave.loop_mode=AudioStreamWAV.LOOP_FORWARD
			wave.loop_end=count
		audio.bank[tag]=wave

func _frequency(tag:String)->float:
	return 113.+137.*TAGS.find(tag)

func _tones()->Dictionary:
	var tones:={}
	for player in audio.get_children():
		if not player.playing:continue
		var tag:String=audio.bank.find_key(player.stream)
		tones[_frequency(tag)*player.pitch_scale]=tag
	expect(tones.size()==12,"twelve distinct voices, including both seat pitches")
	return tones

# A playing flag alone cannot prove that a voice reached Master. Measure the
# amplitude at each probe frequency using a Hann window on the stereo sum.
func _check_tones(samples:PackedVector2Array,tones:Dictionary)->void:
	var rate:=AudioServer.get_mix_rate()
	var n:=mini(samples.size(),ceili(rate*.36))
	var mono:=PackedFloat32Array()
	mono.resize(n)
	for i in n:
		mono[i]=(samples[i].x+samples[i].y)*(1.-cos(TAU*i/n))
	var heard:=0
	for hz:float in tones:
		var step:=TAU*hz/rate
		var total:=Vector2.ZERO
		for i in n:total+=Vector2.from_angle(step*i)*mono[i]
		var present:=total.length()/n>.001
		if present:heard+=1
		expect(present,"missing %s at %.1f Hz on Master"%[tones[hz],hz])
	print("SPECTRUM ",heard,"/",tones.size()," voices on Master")

# Read both channels after the game's limiter. Only the steady-state RMS
# excludes settling frames. Peak checks include every captured frame.
func _read(skip:=0,tones:Dictionary={})->Vector2:
	var n:=capture.get_frames_available()
	if n==0:return Vector2.ZERO
	var samples:=capture.get_buffer(n)
	frames+=samples.size()
	var high:=0.
	var energy:=0.
	for i in samples.size():
		var pair:=samples[i]
		if not pair.is_finite():
			expect(false,"non-finite Master sample")
			break
		high=maxf(high,maxf(absf(pair.x),absf(pair.y)))
		if i>=skip:energy+=pair.length_squared()
	peak=maxf(peak,high)
	expect(high<=db_to_linear(-1.2)+.00001,"Master peak %.7f exceeds -1.2 dBFS"%high)
	if not tones.is_empty():
		expect(high<db_to_linear(-1.2),"probe mix saturated")
		_check_tones(samples,tones)
	return Vector2(high,sqrt(energy/(2.*maxi(1,n-skip))))

func _window(label:String,audible:=true,skip:=0,tones:Dictionary={})->Vector2:
	# The producer is the audio clock, independent of render FPS. Never
	# count an empty or stalled capture as silence.
	if not audible:_read() # close the preceding interval at the state change
	var deadline:=Time.get_ticks_msec()+3000
	var needed:=8192+skip if tones.is_empty() else ceili(AudioServer.get_mix_rate()*.36)
	while not capture.can_get_buffer(needed):
		if Time.get_ticks_msec()>deadline:
			expect(false,"no Master frames: "+label)
			quit(1)
			return Vector2.ZERO
		await process_frame
	var before:=frames
	var level:=_read(skip,tones)
	expect(frames-before>=needed,"incomplete capture: "+label)
	if audible:
		expect(level.y>0.,"no signal: "+label)
	else:
		silent_frames+=frames-before
		silent_peak=maxf(silent_peak,level.x)
		if is_instance_valid(audio) and audio.volume==0.:
			zero_frames+=frames-before
			zero_peak=maxf(zero_peak,level.x)
		expect(level.x==0.,"expected digital silence: "+label+" peak="+str(level.x))
	return level

func _screen(screen:int,previous:int=-1)->void:
	app.screen=screen
	app.previous=screen if previous<0 else previous
	app._refresh()

func _tick(units:Array,dt:=DT,optic:=false)->void:
	audio.update(dt,listener.position,units,0. if audio.menu else .8,false,optic,[])

func _idle_players()->bool:
	for p in audio.operator_fx:
		if p.playing or p.stream_paused:return false
	for p in audio.one_shots:
		if p.playing or p.stream_paused:return false
	for p in audio.streams.values():
		if p.playing or p.stream_paused:return false
	return audio.motors.is_empty() and audio.staged.is_empty()

func _blocked(units:Array)->void:
	var sent:=audio.emitted
	var pending:=audio.staged.duplicate(true)
	var last_break:=audio.last_break
	for j in 80:
		audio.report({"kind":"fire","id":0},units)
		audio.report({"kind":"smoke","id":1,"p":listener.position},units)
		audio.spot("main",listener.position)
		audio.inside("hiss")
		audio.shatter(listener.position,"glass")
	expect(audio.emitted==sent and audio.staged==pending and audio.last_break==last_break,"blocked events accumulated")

func _mono_compatibility()->void:
	# Read the source PCM independently. Check every frame, including the
	# loudest peaks, without relying on the game's stereo conversion.
	var f:=FileAccess.open(Audio.SOURCE,FileAccess.READ)
	f.seek(8)
	var checked:=0
	for record in f.get_32():
		var tag:=f.get_buffer(16).get_string_from_ascii()
		f.get_8()
		var count:=f.get_32()
		var raw:=f.get_buffer(2*count)
		if tag not in ["links","ford","air"]:continue
		var wave:AudioStreamWAV=audio.bank[tag]
		var pcm:=wave.data
		var valid:=wave.stereo and wave.loop_end==count and pcm.size()>=4*count
		expect(valid,tag+" stereo format and loop duration")
		if not valid:continue
		var different:=0
		var error:=0
		for i in count:
			var left:=pcm.decode_s16(i*4)
			var right:=pcm.decode_s16(i*4+2)
			if left!=right:different+=1
			error=maxi(error,absi(left+right-2*raw.decode_s16(i*2)))
		expect(error==0 and different>count/2,tag+" width and exact mono sum")
		checked+=count
	f.close()
	print("MONO compared source frames=",checked)

func _motion_response()->void:
	# Fixed 60 Hz vehicle physics, sampled by a slower or faster renderer.
	var terrain:=Flat.new()
	var pitches:=[]
	for model in 2:
		var reference:=Vector2.ZERO
		for fps:int in [60,15,144]:
			var tank:=Vehicle.new(0,model,0,Vector2.ZERO,0.,"player",1)
			tank.ground(terrain,true)
			audio.begin(tank.snapshot())
			var physics:=0
			for frame in range(1,fps+1):
				while (physics+1)*fps<=frame*60:
					tank.drive(terrain,DT,{"steer":1.})
					physics+=1
				audio.update(1./fps,Vector3.ZERO,[tank.snapshot()],0.,false,false,[])
			var response:=Vector2(audio.streams.links.volume_linear,audio.streams.idle.pitch_scale)
			if fps==60:reference=response
			expect(physics==60 and tank.speed==0. and response.x>.07,"audible pivot at %d fps"%fps)
			expect(response.distance_to(reference)<.025,"pivot depends on render rate at %d fps"%fps)
		pitches.append(reference.y)
		var s:=Vehicle.new(0,model,0,Vector2.ZERO,0.,"player",1).snapshot()
		s.speed=8.
		audio.begin(s)
		for i in 90:_tick([s])
		var dry:float=audio.streams.earth.volume_linear
		var drive:AudioStreamPlayback=audio.streams.drive.get_stream_playback()
		audio.update(DT,Vector3.ZERO,[s],.8,true,false,[])
		var entry:float=audio.streams.ford.volume_linear
		for i in 60:audio.update(DT,Vector3.ZERO,[s],.8,true,false,[])
		var wet:float=audio.streams.ford.volume_linear
		expect(entry>0. and entry<wet*.4 and wet>.08,"gradual water entry")
		expect(audio.streams.earth.volume_linear<dry*.5,"submerged soil")
		_tick([s])
		expect(audio.streams.ford.volume_linear>wet*.6 and audio.streams.ford.volume_linear<wet,"water tail")
		for i in 90:_tick([s])
		expect(not audio.streams.ford.playing and is_equal_approx(audio.streams.earth.volume_linear,dry),"dry recovery")
		expect(audio.streams.drive.get_stream_playback()==drive,"continuous drive across ford")
		print("MOTION model=",model," pivot=",reference," wet=",wet)
	expect(pitches[0]>pitches[1]*1.12,"distinct engine registers")
	audio.clear()

func _optics()->void:
	var s:=Vehicle.new(0,0,0,Vector2.ZERO,0.,"player",1).snapshot()
	s.speed=8.
	audio.begin(s)
	var levels:=[]
	var gains:=[]
	var drive:AudioStreamPlayback
	for phase in 3:
		var optic:=phase==1
		var smooth:=true
		# Let the engine speed settle before comparing steady-state gains.
		for step in 180:
			var old:=audio.mix
			var wind:float=audio.streams.air.volume_linear
			_tick([s],DT,optic)
			if optic and (audio.mix>old or audio.mix<.75999):smooth=false
			if not optic and (audio.mix<old or audio.mix>1.):smooth=false
			if phase>0:
				if absf(audio.streams.air.volume_linear-wind)>.005:smooth=false
				if step==0:expect(audio.mix>.76 and audio.mix<1.,"scope changed in one frame")
				# Render the audible part of each transition on real physics ticks.
				if step<30:await physics_frame
		expect(smooth and is_equal_approx(audio.mix,.76 if optic else 1.),"scope envelope")
		if phase==0:drive=audio.streams.drive.get_stream_playback()
		else:
			expect(_read().x>0.,"silent scope transition")
			expect(drive==audio.streams.drive.get_stream_playback(),"scope restarted the engine")
		gains.append(Vector2(audio.streams.drive.volume_linear,audio.streams.air.volume_linear))
		levels.append(await _window("optics",true,8192))
	expect((gains[1]/gains[0]).is_equal_approx(Vector2(.76,.38)),"scope drive/air gains")
	expect(gains[2].is_equal_approx(gains[0]) and audio.emitted==0,"scope exit restores mix")
	if probe:
		expect(levels[1].y<levels[0].y*.85 and absf(levels[2].y/levels[0].y-1.)<.04,"scope output RMS")
	print("OPTICS Master RMS ",levels[0].y," -> ",levels[1].y," -> ",levels[2].y)

func _pause(units:Array)->void:
	var t:=audio.clock
	var sent:=audio.emitted
	if cycle%2:
		app._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		expect(not app.focused and app.screen==M.BREAK,"blur enters pause")
		app.close_page()
		expect(app.screen==M.BREAK,"no background resume")
	else:app.pause_game()
	app._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	expect(app.focused and audio.fade_down and app.screen==M.BREAK,"focus must not resume a sortie")
	_screen(M.MECHANIC,M.BREAK)
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_blocked(units)
	_tick(units,3.)
	expect(audio.clock==t and audio.staged.size()==1 and audio.emitted==sent,"frozen propagation")
	expect(audio.streams.idle.stream_paused and audio.motors[1].stream_paused,"paused engines")
	for p in audio.operator_fx:expect(not p.playing,"operator still playing")
	for p in audio.one_shots:expect(not p.playing,"3D still playing")
	await _window("pause / review",false)
	app.close_page()
	expect(app.screen==M.BREAK and audio.fade_down,"return to pause")
	app.close_page()
	expect(app.screen==M.SORTIE and not audio.fade_down,"explicit resume")
	_tick(units,.25)
	expect(audio.staged.size()==1 and audio.emitted==sent,"early delayed shot")
	_tick(units,.8)
	_tick(units)
	expect(audio.staged.is_empty() and audio.emitted==sent+1,"exactly one delayed shot")
	await _window("resume")

func _sortie()->void:
	# Resolve each voice below the limiter on both chassis, then test full gain.
	var resolve_voices:=probe and cycle<=2
	audio.set_master(.17 if resolve_voices else 1.)
	# Real repair, smoke and shot edges on the project's asset-free test terrain.
	var sim:=Command.Fight.new(Flat.new(),0,cycle%2,1)
	var me:=sim.vehicles[0]
	me.faults["left"]=.02
	sim.step(DT,{"repair":true})
	var units:=sim.sample()
	expect(me.fixing,"repair started")
	listener.position=me.pose.origin+Vector3(0,2,4)
	_screen(M.SORTIE)
	audio.begin(units[0])
	_tick(units,.2)
	expect(audio.motors.size()==1 and audio.emitted==0,"fresh sortie")
	await _window("running engines",true,8192)
	sim.step(DT,{"trigger":true,"smoke":true})
	units=sim.sample()
	expect(not me.fixing and me.faults.is_empty() and sim.shots==1 and sim.clouds.size()==1,"repair completion, shot and smoke")
	for event in sim.events:audio.report(event,units)
	# Overlap the completed repair with a new penetrating hit and a nearby 3D hit.
	units[0].blaze=2.
	audio.report({"kind":"hit","victim":0,"damage":{"through":true}},units)
	audio.report({"kind":"hit","victim":1,"p":listener.position+Vector3.FORWARD*8.},units)
	_tick(units)
	var tags:=["hiss","heavy" if me.type else "main","seat","punch","seat"]
	for i in tags.size():
		var p:=audio.operator_fx[i]
		expect(p.stream==audio.bank[tags[i]] and p.playing,"overlap "+tags[i])
	expect(audio.streams.fire.playing and audio.streams.idle.playing and audio.motors[1].playing,"fire and engines")
	expect(audio.one_shots[0].playing and audio.one_shots[0].stream==audio.bank.clang,"spatial impact")
	_tick(units)
	expect(audio.emitted==6,"repair must sound once")
	var mixed:=await _window("combined events",true,0,_tones() if resolve_voices else {})
	audio.report({"kind":"fire","id":1,"p":listener.position+Vector3.FORWARD*353.},units)
	await _pause(units)
	# Include both a pending physics play and an in-flight wave at the reset.
	audio.inside("main")
	audio.spot("heavy",listener.position+Vector3.FORWARD*8.)
	audio.spot("main",listener.position+Vector3.FORWARD*675.)
	_tick(units)
	expect(audio.staged.size()==1,"queue primed before reset")
	if cycle%2:app.pause_game()
	elif cycle%4==0:
		_screen(M.RESULT)
		_screen(M.MECHANIC,M.RESULT)
		expect(audio.fade_down,"hold on post-battle review")
		app.close_page()
		expect(audio.fade_down and app.screen==M.RESULT,"result remains frozen")
		await _window("result",false)
	var old_motor:AudioStreamPlayer3D=audio.motors[1]
	var yard:=sim.pose_for_display(Vector2.ZERO,0.,0.,0.)
	audio.begin(yard,true)
	_screen(M.YARD)
	expect(not old_motor.playing and old_motor.is_queued_for_deletion(),"old motor stopped immediately")
	expect(_idle_players() and audio.slot==0 and audio.slot2==0 and audio.clock==0.,"clean reset")
	_blocked(units)
	await _window("reset before first garage frame",false)
	expect(not is_instance_valid(old_motor) and audio.get_child_count()==32,"no leaked voices")
	_tick([yard],2.1)
	expect(audio.motors.is_empty() and audio.staged.is_empty() and audio.emitted==0,"no delayed battle events")
	expect(audio.mix==.27 and not audio.streams.fire.playing,"garage ambience only")
	await _window("garage")
	if cycle==1:
		app._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		audio.inside("switch")
		expect(audio.emitted==0,"unfocused switch")
		await _window("unfocused garage",false)
		app._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
		audio.inside("switch")
		expect(audio.emitted==1,"garage switch")
		await _window("refocused garage")
	completed+=1
	print("CYCLE ",cycle,"/",CYCLES," combined peak %.6f (%.3f dBFS)"%[mixed.x,linear_to_db(mixed.x)]," failures=",failures)

func _mute_and_stress()->void:
	var sim:=Command.Fight.new(Flat.new(),0,0,1)
	var units:=sim.sample()
	listener.position=units[0].pose.origin
	audio.begin(units[0])
	audio.spot("main",listener.position+Vector3.FORWARD*8.)
	_tick(units)
	audio.hold(true)
	audio.hold(true)
	await _window("hold before 3D physics",false)
	expect(not audio.one_shots[0].playing and not audio.motors[1].playing,"pending 3D hold")
	audio.hold(false)
	_tick(units)
	expect(audio.motors[1].playing and audio.emitted==1,"motor resumes once")
	audio.begin(units[0])
	_tick(units,.2)
	await _window("before load",true,8192)
	for i in 96:
		audio.inside("main",1.)
		audio.spot("heavy",listener.position+Vector3.FORWARD*7.,1.)
	expect(audio.staged.size()==60,"bounded delay queue")
	_tick(units)
	expect(audio.emitted==156 and audio.staged.is_empty(),"bounded burst dispatch")
	var loud:=await _window("saturated pools")
	if probe:expect(loud.x>=db_to_linear(-1.21),"stress did not reach limiter")
	audio.spot("main",listener.position+Vector3.FORWARD*360.)
	audio.set_master(0.)
	_blocked(units)
	units[0].loading=.5
	units[0].faults["gear"]=.5
	_tick(units)
	units[0].loading=0.
	units[0].faults.clear()
	_tick(units,2.1)
	expect(_idle_players(),"mute clears active and pending voices")
	await _window("master zero",false)
	audio.hold(true)
	audio.set_master(1.)
	await _window("unmute while paused",false)
	audio.hold(false)
	_tick(units,2.1)
	expect(audio.emitted==156 and audio.motors.size()==1,"no unmute backlog")
	await _window("unmuted")
	audio.set_master(0.)
	audio.begin(units[0])
	_tick(units,.2)
	expect(_idle_players(),"begin at zero")
	await _window("zero at restart",false)
	audio.set_master(1.)
	audio.clear()
	_blocked(units)
	_tick(units,3.)
	expect(not audio.running and _idle_players(),"clear is terminal")
	await _window("clear",false)
	print("STRESS Master peak %.6f (%.3f dBFS)"%[loud.x,linear_to_db(loud.x)])

func _scene_transitions()->void:
	# Let the scene initialize in QA mode (no saves, no terrain renderer).
	# Replace its dry player with the same live mixer used above.
	var game:Command=load("res://deployment.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.set_process_input(false)
	if not game.ready_for_input or not game.qa or not game.cfg.in_memory:
		expect(false,"scene QA startup")
		game.free()
		return
	game.audio.free()
	game.audio=audio
	game.land.broken.connect(audio.shatter)
	game.apply_options()
	game.yard()
	# Loading the scene can fill an entire capture window before the first
	# drive command. Account for these frames as a separate silent interval.
	var before_setup:=frames
	var setup:=_read()
	expect(setup.x==0.,"unexpected output during scene setup")
	print("SCENE setup frames=",frames-before_setup," peak=",setup.x)
	for i in CYCLES:
		cycle=i+1
		game.act("model")
		game.act("drive")
		game._process(.05)
		expect(game.screen==M.SORTIE and not audio.menu and not audio.motors.is_empty(),"scene start")
		await _window("scene engines",true,8192)
		game.scripted={"trigger":true,"smoke":true}
		game._physics_process(DT)
		game.scripted.clear()
		game._process(DT)
		expect(game.stats.shots==1 and game.smoke_seen and audio.emitted>=3,"scene fire/smoke")
		audio.spot("heavy",game.camera.position+Vector3.FORWARD*630.)
		game.qa=false # deliver both window notifications to the real handler
		game._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		game._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
		game.qa=true
		expect(game.screen==M.BREAK and audio.fade_down,"scene focus")
		game.act("examine")
		expect(game.screen==M.MECHANIC and audio.fade_down,"scene review")
		await _window("scene review",false)
		game.act("back")
		game.act("retry")
		game.act("yes")
		expect(game.screen==M.SORTIE and _idle_players() and audio.emitted==0,"scene retry")
		game._process(.05)
		await _window("scene retry engines",true,8192)
		audio.spot("main",game.camera.position+Vector3.FORWARD*630.)
		if i%2:
			game.sim.wreck(game.sim.vehicles[0],1,"Проверка")
			game._physics_process(DT)
			expect(game.screen==M.RESULT and audio.fade_down,"scene result")
			var sent:=audio.emitted
			var frozen:=audio.clock
			game.sim.shells.append({"p":game.camera.position+Vector3.FORWARD*8.,"v":Vector3.BACK*210.})
			for j in 32:game._process(.067)
			expect(audio.clock==frozen and audio.emitted==sent,"no flyby from frozen shell")
			game.act("examine")
			expect(audio.fade_down,"scene result review")
			game.act("back")
			game.act("home")
		else:
			game.pause_game()
			game.act("home")
			game.act("yes")
		expect(game.screen==M.YARD and audio.menu and _idle_players(),"scene garage reset")
		await _window("scene reset",false)
		for j in 32:game._process(.067)
		expect(audio.emitted==0 and audio.motors.is_empty() and audio.get_child_count()==32,"scene garage clean")
		await _window("scene garage")
		scene_cycles+=1
	audio.clear()
	await _window("scene shutdown",false)
	game.free()
	print("SCENE ",scene_cycles,"/",CYCLES," failures=",failures)

func _teardown()->void:
	var s:=Vehicle.new(0,0,0,Vector2.ZERO,0.,"player",1).snapshot()
	for i in 2:
		audio.begin(s)
		audio.update(.2,Vector3.ZERO,[s],.0,false,false,[])
		await _window("live before teardown",true,8192)
		if i==0:
			root.remove_child(audio)
			await _window("detached",false)
			root.add_child(audio)
		else:
			audio.free()
			await _window("freed",false)

func run()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("Run with --headless --audio-driver Dummy")
		quit(1)
		return
	var args:=OS.get_cmdline_user_args()
	var with_scene:="--test-logic" in args
	probe=not FileAccess.file_exists(Audio.SOURCE)
	if probe and ("--require-bank" in args or with_scene):
		printerr("Missing ",Audio.SOURCE)
		quit(1)
		return
	if with_scene:
		for path in Command.Vehicle.FILES+["res://garage/foundry.dat","res://garage/stencil.dat",
				"res://valley/river.bin","res://valley/map.bin","res://vfx/clouds.dat"]:
			if not FileAccess.file_exists(path):
				printerr("Missing scene resource ",path)
				quit(1)
				return
	listener=Camera3D.new()
	audio=Audio.new()
	root.add_child(listener)
	listener.current=true
	root.add_child(audio)
	var buses:=AudioServer.bus_count
	if probe:_probe_bank()
	audio.build(false)
	print("BANK ", "synthetic PCM probes (no field.bin)" if probe else Audio.SOURCE," / Dummy ",AudioServer.get_mix_rate()," Hz")
	expect(audio.bank.size()==24 and audio.streams.size()==8 and not audio.muted,"live bank")
	expect(audio.one_shots.size()==18 and audio.operator_fx.size()==6,"voice pools")
	for id in TAGS:
		expect(audio.bank.has(id) and audio.bank[id].data.size()>0 and audio.streams.has(id)==(id in LOOPS),"bank "+id)
	if failures:
		quit(1)
		return
	if not probe:_mono_compatibility()
	# Exercise the actual command handlers without loading the map or vehicle meshes.
	app=Command.new()
	app.audio=audio
	app.rig=Command.Sight.new(listener)
	app.ui=Command.UI.new()
	app.section=Command.XRay.new()
	app.ready_for_input=true
	capture.buffer_length=4.
	var slot:=AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0,capture)
	audio.set_master(1.)
	await _optics()
	for i in CYCLES:
		cycle=i+1
		await _sortie()
	expect(completed==CYCLES,"incomplete sortie loop")
	await _mute_and_stress()
	_motion_response()
	await _window("clear after motion",false)
	app.ui.free()
	app.section.free()
	app.free()
	listener.free()
	if with_scene:
		await _scene_transitions()
		expect(scene_cycles==CYCLES,"incomplete scene loop")
	await _teardown()
	AudioServer.remove_bus_effect(0,slot)
	_read()
	expect(capture.get_discarded_frames()==0 and frames==capture.get_pushed_frames() and peak>0.,"complete nonempty capture")
	expect(silent_frames>0 and silent_peak==0. and zero_frames>0 and zero_peak==0.,"silence")
	expect(AudioServer.bus_count==buses and AudioServer.get_bus_effect_count(0)==slot,"mixer cleanup")
	print("MASTER frames=",frames," peak=%.8f (%.4f dBFS)"%[peak,linear_to_db(peak)]," silent_frames=",silent_frames," silent_peak=",silent_peak," dropped=",capture.get_discarded_frames())
	print("VOLUME 0 frames=",zero_frames," peak=",zero_peak)
	print("LIFECYCLE ",checks-failures,"/",checks," cycles=",completed,"/",CYCLES," failures=",failures)
	quit(1 if failures else 0)
