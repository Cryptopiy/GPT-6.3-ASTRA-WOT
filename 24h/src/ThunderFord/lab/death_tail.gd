extends SceneTree
## godot --headless --audio-driver Dummy --path . --script res://lab/death_tail.gd
## The production controller, simulation and mixer. No saves, artwork or audio files written.
const Command=preload("res://command.gd")
const M=Command.Mode
const BANK:="67f6f7843fb912d83c3c583e6544bb60c016b4b6ec107b5383650c4a68cbe706"
const DT:=1./60.
const Q:=4096

# Only replace presentation setup and model drawing. Drive the real game ticks by hand.
class Session extends Command:
	func _ready()->void:
		set_process(false)
		set_physics_process(false)
		qa=true
		cfg.initialize(true)
		land=Land.new()
		chart.setup(land)
		camera=Camera3D.new()
		section=XRay.new()
		audio=Sound.new()
		effects=Plumes.new()
		effects.quality=0
		ui=UI.new()
		ui.game=self
		ui.visible=false
		for node in [camera,section,audio,effects,ui]:add_child(node)
		rig=Sight.new(camera)
		audio.build(false)
		audio.set_master(.72)
		ready_for_input=true
	func _new_squad()->void:pass
	func _sync_models(_dt:float,_conceal:=false)->void:pass
	func _mount_showcase()->void:
		gallery_state=sim.pose_for_display(START,PI-.085,.295,.06)
		audio.begin(gallery_state,true)

var game:Session
var sound:Command.Sound
var master:=AudioEffectCapture.new()
var cursor:=0
var checks:=0
var failures:=0
var trial:="setup"
var rate:=0
var duration:=0
var reference:=PackedVector2Array()
var closed:=false

func _initialize()->void:call_deferred("_run")

func _check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",trial," ",what)

func _wait(frames:int,open_bus:=false)->void:
	var deadline:=Time.get_ticks_msec()+7000
	while master.get_pushed_frames()<cursor+frames or (open_bus and AudioServer.is_bus_mute(1)):
		if Time.get_ticks_msec()>deadline:
			_check(false,"mixer stalled or bus stayed muted")
			quit(1)
			return
		await process_frame

# Every sample up to the command belongs to the previous window. No arbitrary discard.
func _edge(action:Callable)->PackedVector2Array:
	AudioServer.lock()
	var end:=master.get_pushed_frames()
	action.call()
	var after:=master.get_pushed_frames()
	AudioServer.unlock()
	var n:=end-cursor
	var data:=master.get_buffer(n)
	cursor=end
	_check(end==after and data.size()==n and n>=Q,"invalid capture boundary")
	var peak:=0.
	for f in data:
		if not f.is_finite():
			_check(false,"nonfinite output")
			break
		peak=maxf(peak,maxf(absf(f.x),absf(f.y)))
	_check(peak<=db_to_linear(-1.2)+.00001,"Master ceiling")
	return data

func _peak(data:PackedVector2Array,start:=0)->float:
	var peak:=0.
	for i in range(start,data.size()):
		peak=maxf(peak,maxf(absf(data[i].x),absf(data[i].y)))
	return peak

func _silent(data:PackedVector2Array)->void:
	_check(_peak(data)==0.,"digital silence required from frame zero")

func _begin(model:int,mission:=0)->void:
	game.cfg.model=model
	game.cfg.mission=mission
	game.start(false)
	await _wait(2*Q,true)
	_check(game.screen==M.SORTIE and game.units[0].live and not sound.fade_down,"live sortie")

func _die()->void:
	# Let Battle._maintain generate wreck inside step(), before Mission checks the loss.
	game.sim.vehicles[0].blaze=DT*.5
	game.sim.vehicles[0].arson=2
	game._physics_process(DT)
	_check(game.screen==M.RESULT and game.stats.result==2 and not game.units[0].live,"real loss")
	var wrecks:=0
	for event in game.sim.events:
		if event.kind=="wreck" and event.id==0:wrecks+=1
	_check(wrecks==1 and sound.fade_down,"one wreck and frozen game audio")

func _reference()->void:
	trial="uninterrupted"
	await _begin(0)
	_silent(_edge(func():sound.report({"kind":"wreck","id":0},game.units)))
	var p:=sound.operator_fx[0]
	_check(p.playing and p.stream==sound.bank.eruption and is_equal_approx(p.pitch_scale,.87)
		and p.stream.loop_mode==AudioStreamWAV.LOOP_DISABLED,"bank voice")
	duration=ceili(p.stream.get_length()*rate/p.pitch_scale)
	await _wait(duration+4*Q)
	reference=_edge(sound.clear)
	_check(_peak(reference)>.3 and _peak(reference,int(.92*duration))>0.,"audible reference and late decay")
	print("CONTROL seconds=",p.stream.get_length()," pitch=",p.pitch_scale," expected_frames=",duration,
		" peak_db=",linear_to_db(_peak(reference)))

func _full(model:int)->void:
	trial=Command.Ops.VEHICLES[model]
	await _begin(model)
	if model==1:
		_silent(_edge(func():game._process(.06)))
		await _wait(2*Q)
		_check(sound.streams.idle.playing and not sound.motors.is_empty(),"engines before loss")
	var prior:=_edge(func():
		if model==1:
			var eye:=game.camera.position
			sound.spot("heavy",eye+Vector3.FORWARD*7.)
			sound.spot("main",eye+Vector3.FORWARD*353.)
			game._process(DT)
			_check(sound.one_shots[0].playing and sound.staged.size()==1,"pending 3D and delayed shot")
		_die()
	)
	if model==0:_silent(prior)
	else:_check(_peak(prior)>0.,"live engines")
	var sent:=sound.emitted
	var frozen:=sound.clock
	var player:AudioStreamPlayer=sound.operator_fx[0]
	_check(player.playing and not player.stream_paused and player.stream==sound.bank.eruption,"live eruption")
	_check(sent==model+1 and sound.staged.is_empty() and sound.motors.is_empty(),"no motor or delayed shot")
	_check(sound.streams.values().all(func(p):return not p.playing),"all loops stopped")
	await _wait(2*Q)
	game._refresh()
	game._sync_audio()
	sound.report({"kind":"fire","id":0},game.units)
	sound.spot("heavy",game.camera.position)
	for i in 90:game._process(.067)
	await _wait(duration+4*Q)
	_check(sound.clock==frozen and sound.emitted==sent and sound.staged.is_empty(),"frozen result")
	_check(not player.playing and AudioServer.is_bus_mute(1),"natural finish and closed bus")
	var out:=_edge(game._refresh)
	var last:=out.size()
	while last>0 and out[last-1]==Vector2.ZERO:last-=1
	var err:=0.
	# Existing motors stop with a single native 512-frame release on the busy run.
	for i in range(512 if model else 0,mini(out.size(),reference.size())):
		var diff:=out[i]-reference[i]
		err=maxf(err,maxf(absf(diff.x),absf(diff.y)))
	_check(_peak(out.slice(0,512))>0.,"start of blast")
	_check(_peak(out)>.3 and last>.98*duration and last<=duration+512,"missing or prolonged decay")
	_check(err<.00001,"stock waveform mismatch")
	_check(_peak(out,duration+512)==0.,"post-tail noise")
	print("TAIL ",trial," peak_db=",linear_to_db(_peak(out))," last_nonzero_end=",last,
		" ms=",1000.*last/rate," silent_suffix=",out.size()-last," error=",err)
	await _wait(2*Q)
	_silent(_edge(sound.clear))

func _scheduled()->void:
	trial="spatial"
	await _begin(0)
	var far:=sound.cam_position+Vector3.FORWARD*353. # one second at 342 m/s after the first 11 m
	_silent(_edge(func():
		sound.report({"kind":"wreck","id":1,"p":sound.cam_position},game.units)
		sound.report({"kind":"wreck","id":2,"p":far},game.units)
		sound.spot("heavy",far)
		game._process(DT)
		_check(sound.one_shots[0].playing and sound.staged.size()==2,"pending and scheduled voices")
		_die()
	))
	var frozen:=sound.clock
	_check(sound.one_shots[0].playing and sound.staged.size()==1 and sound.staged[0].key=="eruption",
		"preserve only existing blasts")
	await _wait(2*Q)
	_check(sound.emitted==2,"delayed blast too early")
	game._sync_audio()
	await _wait(rate+4*Q)
	var distant:=sound.one_shots[1]
	_check(distant.playing and distant.stream==sound.bank.eruption and is_equal_approx(distant.pitch_scale,.89),
		"3D arrival at bank pitch")
	await _wait(duration+2*Q)
	game._sync_audio()
	_check(not sound.operator_fx[0].playing and distant.playing,"distant blast outlives local voice")
	var end:=ceili((1.+sound.bank.eruption.get_length()/.89)*rate)
	await _wait(end+5*Q)
	_check(sound.clock==frozen and sound.emitted==3 and sound.staged.is_empty(),"exactly three explosions")
	_check(not distant.playing and AudioServer.is_bus_mute(1),"spatial finish")
	var out:=_edge(sound.clear)
	_check(_peak(out,duration+Q)>0. and _peak(out,out.size()-Q)==0.,"spatial decay then silence")
	print("SPATIAL post_local_peak_db=",linear_to_db(_peak(out,duration+Q)))

func _victory()->void:
	trial="victory"
	await _begin(0,1)
	_silent(_edge(func():
		game.sim.remaining=DT*.5
		game.sim.vehicles[1].bottles=0 # no AI extinguisher available
		game.sim.vehicles[1].blaze=DT*.5
		game._physics_process(DT)
	))
	_check(game.screen==M.RESULT and game.stats.result==1 and game.units[0].live and not game.units[1].live,
		"victory with another vehicle destroyed")
	await _wait(3*Q)
	_silent(_edge(sound.clear))

func _before_mix()->void:
	trial="focus before first mix"
	await _begin(1)
	_silent(_edge(func():
		sound.inside("seat")
		_die()
		_check(sound.operator_fx[1].playing and not sound.operator_fx[0].playing,"keep the actual wreck slot")
		game._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		game._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	))
	await _wait(3*Q)
	_silent(_edge(sound.clear))
	trial="already muted"
	await _begin(1)
	_silent(_edge(func():
		sound.set_master(0.)
		_die()
		sound.set_master(.72)
		game._sync_audio()
	))
	await _wait(3*Q)
	_silent(_edge(sound.clear))

func _close()->void:
	await sound.shutdown()
	closed=true

func _interrupt(kind:String)->void:
	trial=kind
	await _begin(0)
	_silent(_edge(func():
		sound.spot("eruption",sound.cam_position+Vector3.FORWARD*182.)
		_die()
	))
	await _wait(2*Q)
	var live:=_edge(func():
		match kind:
			"focus":game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			"page":game.act("help")
			"zero":sound.set_master(0.)
			"retry":game.act("retry")
			"yard":game.act("home")
			"shutdown":_close()
	)
	_check(_peak(live)>.3,"interrupted an audible blast")
	_check(not sound.operator_fx[0].playing and sound.staged.is_empty(),"cancelled current and scheduled blasts")
	if kind=="page":_check(game.screen==M.KEYS,"opened help")
	if kind=="focus":_check(not game.focused,"lost focus")
	if kind=="zero":_check(sound.volume==0.,"zero volume")
	await _wait(2*Q)
	var quiet:=_edge(func():
		match kind:
			"focus":game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
			"page":game.act("back")
			"zero":sound.set_master(.72)
		if kind!="shutdown":game._sync_audio()
	)
	_silent(quiet)
	var expected:int={"retry":M.SORTIE,"yard":M.YARD}.get(kind,M.RESULT)
	_check(game.screen==expected and game.focused and sound.volume>0.,"destination")
	await _wait(5*Q)
	var later:=_edge(sound.clear)
	_silent(later)
	if kind=="shutdown":_check(closed and AudioServer.bus_count==1,"shutdown completed")
	print("INTERRUPT ",kind," frames=",quiet.size()+later.size()," peak=",maxf(_peak(quiet),_peak(later)))

func _run()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or AudioServer.bus_count!=1 or AudioServer.get_bus_effect_count(0)!=0 or FileAccess.get_sha256(Command.Sound.SOURCE)!=BANK:
		printerr("Use headless, Dummy, a clean Master and the supplied field.bin")
		quit(2)
		return
	game=Session.new()
	root.add_child(game)
	sound=game.audio
	rate=roundi(AudioServer.get_mix_rate())
	master.buffer_length=8.
	AudioServer.add_bus_effect(0,master)
	_check(game.cfg.in_memory and not sound.muted and sound.bank.size()==24,"live bank, private profile")
	await _reference()
	for model in 2:await _full(model)
	await _scheduled()
	await _victory()
	await _before_mix()
	for kind in ["focus","page","zero","retry","yard","shutdown"]:await _interrupt(kind)
	game.free()
	await _wait(2*Q)
	_silent(_edge(func():AudioServer.remove_bus_effect(0,0)))
	_check(AudioServer.bus_count==1 and AudioServer.get_bus_effect_count(0)==0,"bus cleanup")
	_check(master.get_discarded_frames()==0 and cursor==master.get_pushed_frames(),"capture loss")
	print("DEATH ",checks-failures,"/",checks," frames=",cursor," Hz=",rate," dropped=",master.get_discarded_frames()," failures=",failures)
	quit(1 if failures else 0)
