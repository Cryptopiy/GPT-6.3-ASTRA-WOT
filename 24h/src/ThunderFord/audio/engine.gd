extends Node3D
## Continuous engine envelopes are driven by actual motion and left/right belt speed.
## One-shots are bounded, delayed by distance, then spatialised by Godot.
const SOURCE:="res://audio/field.bin"
const FLOOR_DB:=-75.0
const SILENT:=.001
const CEILING_DB:=-1.2
var bank:Dictionary={}
var streams:Dictionary={}
var motors:Dictionary={}
var staged:Array[Dictionary]=[]
var one_shots:Array[AudioStreamPlayer3D]=[]
var operator_fx:Array[AudioStreamPlayer]=[]
var volume:=.72
var running:=false
var menu:=false
var muted:=false
var mix:=1.0
var clock:=.0
var last_break:=-1.
var last_track:=Vector2.ZERO
var prev_load:=-1.
var rev:=.0
var strain:=0.
var slot:=0
var slot2:=0
var fade_down:=false
var emitted:=0
var last_flyby:=-3.
var cam_position:=Vector3.ZERO
var local_id:=0
var old_damage:=0
var old_crew:=4
var _air:=.046
var _pull:=0.
var _turn:=0.
var _water:=0.
var _dip:=0.
var _bus:StringName=&"Master"
var _stop_us:=-1
var _wreck:AudioStreamPlayer
var _tail_start_us:=0

func _load_bank()->void:
	var f:=FileAccess.open(SOURCE,FileAccess.READ)
	if not f:
		push_error("Missing field sound bank")
		return
	if f.get_buffer(4).get_string_from_ascii()!="TF01":return
	var rate:=f.get_32()
	var n:=f.get_32()
	for j in n:
		var id:=f.get_buffer(16).get_string_from_ascii()
		var looped:=f.get_8()==1
		var count:=f.get_32()
		var wave:=AudioStreamWAV.new()
		wave.mix_rate=rate
		wave.format=AudioStreamWAV.FORMAT_16_BITS
		wave.stereo=false
		wave.data=f.get_buffer(count*2)
		if looped:
			wave.loop_mode=AudioStreamWAV.LOOP_FORWARD
			wave.loop_end=count
		bank[id]=wave
	f.close()

# Only diffuse local textures get width. A high-passed, offset part of the
# same loop supplies the side signal. L+R remains twice the original sample.
# Prepare once, with no extra players or work on the audio thread.
func _spread(wave:AudioStreamWAV,width:float)->void:
	if wave.stereo or wave.format!=AudioStreamWAV.FORMAT_16_BITS:return
	var mono:=wave.data
	var n:=wave.loop_end
	if n<128 or n*2!=mono.size():return
	var stereo:=PackedByteArray()
	stereo.resize(4*n)
	var offset:=roundi(n*.381966)
	var pole:=1.-exp(-TAU*185./wave.mix_rate)
	var low:=0.
	# Warm up from the loop tail so the side filter also wraps smoothly.
	var warm:=mini(offset,ceili(.01*wave.mix_rate))
	for i in range(-warm,n):
		var source:=mono.decode_s16(2*((i+offset)%n))
		low+=pole*(source-low)
		if i<0:continue
		var mid:=mono.decode_s16(2*i)
		var room:=maxi(0,32767-absi(mid))
		var side:=clampi(roundi((source-low)*width),-room,room)
		stereo.encode_s16(4*i,mid+side)
		stereo.encode_s16(4*i+2,mid-side)
	wave.stereo=true
	# Give the resampler the first eight stereo frames across the seam.
	# Keep loop_end and the playback period in original sample frames.
	wave.data=stereo+stereo.slice(0,32)

func build(test_only:=false)->void:
	if not one_shots.is_empty():return
	# command.gd selects the dry QA path. Dummy can also run the real mixer.
	muted=test_only
	set_process(false)
	if bank.is_empty():_load_bank()
	if bank.is_empty():return
	if not muted:
		var index:=AudioServer.bus_count
		AudioServer.add_bus()
		_bus=StringName("ThunderFord_"+str(get_instance_id()))
		AudioServer.set_bus_name(index,_bus)
		AudioServer.set_bus_send(index,&"Master")
		AudioServer.set_bus_mute(index,true)
		var limiter:=AudioEffectLimiter.new()
		limiter.ceiling_db=CEILING_DB
		AudioServer.add_bus_effect(index,limiter)
	for id in bank:
		if bank[id].loop_mode==AudioStreamWAV.LOOP_DISABLED:continue
		match id:
			"links":_spread(bank[id],.38)
			"ford":_spread(bank[id],.43)
			"air":_spread(bank[id],.19)
		var player:=AudioStreamPlayer.new()
		add_child(player)
		player.bus=_bus
		player.stream=bank[id]
		player.volume_db=FLOOR_DB
		streams[id]=player
	for j in 18:
		var player:=AudioStreamPlayer3D.new()
		add_child(player)
		player.bus=_bus
		player.max_distance=690.
		player.unit_size=23.
		player.max_db=-2.
		player.attenuation_model=AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		player.panning_strength=1.4
		player.attenuation_filter_cutoff_hz=4700.
		one_shots.append(player)
	for j in 6:
		var player:=AudioStreamPlayer.new()
		add_child(player)
		player.bus=_bus
		operator_fx.append(player)

func _notification(what:int)->void:
	# The bus belongs to this instance, even when detached and reattached.
	if running and (what==NOTIFICATION_EXIT_TREE or what==NOTIFICATION_PREDELETE):clear()
	if what==NOTIFICATION_PREDELETE and _bus!=&"Master":
		_release_bus(_bus,_stop_us)

static func _draining(stopped:int)->bool:
	return stopped>=0 and Time.get_ticks_usec()-stopped<=AudioServer.get_time_since_last_mix()*1.e6

static func _release_bus(bus:StringName,stopped:int)->void:
	# Deleting a bus too soon redirects the last fade block to Master.
	# Don't block closing the window if the audio driver is suspended.
	var tree:=Engine.get_main_loop() as SceneTree
	var deadline:=Time.get_ticks_msec()+250
	while tree and _draining(stopped) and Time.get_ticks_msec()<deadline:
		await tree.process_frame
	var index:=AudioServer.get_bus_index(bus)
	if index>0:AudioServer.remove_bus(index)

func shutdown()->void:
	clear()
	if _bus==&"Master":return
	var bus:=_bus
	_bus=&"Master"
	await _release_bus(bus,_stop_us)

func _accepting()->bool:
	return running and not fade_down and volume>SILENT

func _sync_output()->void:
	if _bus==&"Master":return
	# stop() fades the old voices over one mixer block. Even a same-frame
	# restart must leave that block on the muted side of the game bus.
	var tail:=fade_down and _wreck!=null
	var allow:=_accepting() or tail
	var draining:=allow and _draining(_stop_us)
	set_process(draining or tail)
	if allow and not draining:_stop_us=-1
	AudioServer.set_bus_mute(AudioServer.get_bus_index(_bus),not allow or draining)

func _process(_dt:float)->void:
	if fade_down and _wreck!=null:
		# The simulation clock is frozen. Only travel delays use elapsed time.
		if not staged.is_empty():
			_arrivals(clock+(Time.get_ticks_usec()-_tail_start_us)*.000001)
		# Follow the actual pitched playback, including the first pending 3D mix.
		var pending:=_wreck.has_stream_playback() or not staged.is_empty() or one_shots.any(func(p):return p.playing)
		if not pending:_wreck=null
		elif _stop_us<0:return
	_sync_output()

func _drop_motor(i:int)->void:
	var player:AudioStreamPlayer3D=motors[i]
	player.stop()
	player.queue_free()
	motors.erase(i)

func _stop_events(keep:AudioStreamPlayer=null)->void:
	_wreck=keep
	for p in one_shots:
		if keep==null or p.stream!=bank.eruption:p.stop()
	for p in operator_fx:
		if p!=keep:p.stop()
	# Only blasts already in flight may arrive. Never discharge a delayed gun.
	if keep!=null:staged=staged.filter(func(note):return note.key=="eruption")
	else:staged.clear()

func _stop_voices(keep:AudioStreamPlayer=null)->void:
	if keep==null and _bus!=&"Master":AudioServer.set_bus_mute(AudioServer.get_bus_index(_bus),true)
	_stop_events(keep)
	for p in streams.values():
		p.stop()
		p.volume_db=FLOOR_DB
	for i in motors.keys():_drop_motor(i)
	_dip=0.
	if running and keep==null:_stop_us=Time.get_ticks_usec()

func clear()->void:
	_stop_voices()
	set_process(false)
	running=false
	menu=false
	cam_position=Vector3.ZERO
	last_track=Vector2.ZERO
	prev_load=-1.
	rev=0.
	strain=.0
	clock=0.
	slot=0
	slot2=0
	emitted=0
	last_break=-1.
	last_flyby=-3.
	old_damage=0
	old_crew=4
	fade_down=false
	mix=0.
	_air=.046
	_pull=0.
	_turn=0.
	_water=0.

func begin(s:Dictionary,is_menu:=false)->void:
	clear()
	menu=is_menu
	running=true
	last_track=s.belts
	cam_position=s.get("pose",Transform3D.IDENTITY).origin
	prev_load=s.get("loading",-1.)
	old_damage=s.get("faults",{}).size()
	if s.has("crew"):old_crew=s.crew.size()-s.crew.count(-1)
	_sync_output()

func set_master(v:float)->void:
	var was_audible:=volume>SILENT
	volume=clampf(v,0.,1.)
	if was_audible and volume<=SILENT:_stop_voices()
	_sync_output()

func _hold_spatial(player:AudioStreamPlayer3D,value:bool)->void:
	# A pending 3D play() cannot be paused until its first physics tick.
	player.stream_paused=value
	if value and player.playing and not player.stream_paused:player.stop()

func _hold_loops(value:bool)->void:
	for p in streams.values():p.stream_paused=value
	for p in motors.values():_hold_spatial(p,value)

# Opt in only for a focused Esc in battle. Resume with hold(false).
func pause_manual()->void:
	if fade_down:return
	if menu or not _accepting():
		hold(true)
		return
	fade_down=true
	# Leave the private bus as it is. Commit all voices between mixes so
	# only Godot's one-block release passes. One-shots must never resume.
	AudioServer.lock()
	_stop_events()
	_hold_loops(true)
	AudioServer.unlock()

func finish_battle()->void:
	# A second UI refresh must neither stop nor restart a terminal blast.
	if fade_down and _wreck!=null:return
	if _wreck==null or not _wreck.has_stream_playback():
		hold(true)
		return
	_tail_start_us=Time.get_ticks_usec()
	fade_down=true
	AudioServer.lock()
	_stop_voices(_wreck)
	_sync_output()
	AudioServer.unlock()

func hold(value:bool)->void:
	if _wreck!=null:
		if fade_down:_stop_voices()
		_wreck=null
	if value==fade_down:
		# A strict hold (e.g. focus loss) overrides even a pending release.
		if value:_sync_output()
		return
	fade_down=value
	if value:_sync_output()
	for p in operator_fx:p.stream_paused=value
	for p in one_shots:_hold_spatial(p,value)
	_hold_loops(value)
	if not value:_sync_output()

func _db(gain:float)->float:
	return clampf(linear_to_db(maxf(.00001,gain*volume)),FLOOR_DB,-1.)

func inside(key:String,gain:float=.4,speed:=1.)->AudioStreamPlayer:
	if not _accepting() or (menu and key!="switch") or not bank.has(key):return null
	# Leave a little space in the running gear for transients in the cab.
	match key:
		"main","heavy","punch","clang","glance":_dip=maxf(_dip,.28)
		"seat","load","hiss","pass":_dip=maxf(_dip,.21)
	emitted+=1
	var player:=operator_fx[slot2]
	if player==_wreck:_wreck=null
	slot2=(slot2+1)%operator_fx.size()
	player.stream=bank[key]
	player.volume_db=_db(gain)
	player.pitch_scale=clampf(speed,.35,2.3)
	if not muted:player.play()
	return player

func spot(key:String,pos:Vector3,gain:=.78,speed:=1.)->void:
	if not _accepting() or menu or not bank.has(key) or staged.size()>=60:return
	var dist:=cam_position.distance_to(pos)
	if dist>680.:return
	staged.append({"time":clock+maxf(0.,(dist-11.)/342.),"key":key,"pos":pos,"gain":gain,"speed":speed})
	
func _arrivals(now:float)->void:
	for i in range(staged.size()-1,-1,-1):
		if staged[i].time<=now:
			_discharge(staged[i])
			staged.remove_at(i)

func _discharge(note:Dictionary)->void:
	emitted+=1
	var player:=one_shots[slot]
	slot=(slot+1)%one_shots.size()
	player.global_position=note.pos
	player.stream=bank[note.key]
	# Godot already applies 1/r and a fade at max_distance. Ease the
	# falloff of distant cannon reports only. Reset every reused slot.
	var gun:bool=note.key=="main" or note.key=="heavy"
	var distance:=cam_position.distance_to(note.pos)
	player.unit_size=23.*pow(clampf(distance/23.,1.,12.),.28) if gun else 23.
	player.attenuation_filter_cutoff_hz=lerpf(4700.,1350.,smoothstep(25.,335.,distance))
	if gun:_dip=maxf(_dip,.18*(1.-smoothstep(190.,350.,distance)))
	player.volume_db=_db(note.gain)
	player.pitch_scale=clampf(note.speed,.38,2.45)
	player.stream_paused=false
	if not muted:player.play()
	
func _layer(tag:String,gain:float,pitch:float)->void:
	var node:AudioStreamPlayer=streams.get(tag)
	if node:
		node.pitch_scale=clampf(pitch,.3,2.45)
		node.volume_db=_db(mix*gain*(1.-_dip))
		if node.volume_db<=FLOOR_DB or volume<=SILENT:
			if node.playing:node.stop()
		elif not muted and not node.playing:
			# Re-enter a stopped texture at a different point on the loop.
			var wave:=node.stream as AudioStreamWAV
			node.play(fposmod(clock,float(wave.loop_end)/wave.mix_rate))

func shatter(where:Vector3,material:String)->void:
	if not _accepting() or menu or clock-last_break<.058:return
	last_break=clock
	var key:="timber"
	if material in ["pane","glass","window"]:key="glass"
	elif material in ["stone","wall","brick"]:key="stone"
	elif material in ["steel","sheet","metal"]:key="clang"
	spot(key,where,.39,.85+fposmod(absf(where.x*.57+where.z),.31))

func report(e:Dictionary,units:Array)->void:
	if not _accepting() or menu:return
	var id:int=e.get("id",-1)
	var at:Vector3=e.get("p",Vector3.ZERO)
	var me:=id==local_id
	var heavy:=false
	if id>=0 and id<units.size():heavy=units[id].type==1
	var variation:=1.+sin(clock*27.+float(id)*5.72)*.052
	match e.kind:
		"fire":
			var cue:="heavy" if heavy else "main"
			var pitch:=(.955 if heavy else 1.025)+(variation-1.)*.48
			if me:
				inside(cue,.78 if heavy else .7,pitch)
				inside("seat",.20,.67 if heavy else .76)
			else:spot(cue,at,.99,pitch)
		"hit":
			var victim:int=e.get("victim",-1)
			var bounce:bool=e.get("ricochet",false)
			var cue:="earthburst"
			if victim>=0:
				cue="glance" if bounce else ("punch" if e.get("damage",{}).get("through",false) else "clang")
			elif e.get("mat","")=="water":cue="splash"
			elif e.get("ammo",0)==1:cue="eruption"
			elif e.get("mat","") in ["wood","leaf"]:cue="timber"
			elif e.get("mat","")=="glass":cue="glass"
			elif e.get("mat","")=="stone":cue="stone"
			if victim==0:inside(cue,.68,variation)
			else:spot(cue,at,.69 if victim>=0 else .52,variation)
		"wreck":
			if me:_wreck=inside("eruption",.75,.87)
			else:spot("eruption",at,.9,.89)
		"smoke":
			if me:inside("hiss",.44,.82)
			else:spot("hiss",at,.38,.94)

func _rivals(units:Array,dt:float)->void:
	for i in motors.keys():
		if i>=units.size():_drop_motor(i)
	for i in range(1,units.size()):
		var s:Dictionary=units[i]
		var origin:Vector3=s.pose.origin
		var d:=cam_position.distance_to(origin)
		if d>160. or not s.live or not s.get("active",true) or s.faults.has("motor"):
			if motors.has(i):_drop_motor(i)
			continue
		var node:AudioStreamPlayer3D=motors.get(i)
		if node==null:
			node=AudioStreamPlayer3D.new()
			node.bus=_bus
			node.stream=bank["labour" if s.type==1 else "drive"]
			node.unit_size=9.2
			node.max_distance=160.
			node.max_db=-6.
			node.volume_db=FLOOR_DB
			node.panning_strength=1.25
			add_child(node)
			motors[i]=node
		var amount:=smoothstep(.3,10.8 if s.type==1 else 13.6,absf(s.speed))
		var target:=.66+amount*.52 if s.type==1 else .74+amount*.72
		node.pitch_scale=lerpf(node.pitch_scale,target,1.-exp(-dt*6.))
		node.global_position=origin+Vector3.UP*1.4
		node.volume_db=_db((.14+amount*.27)*mix*(1.-_dip))
		if not muted and not node.playing:node.play(.43*i-floor(.43*i))

func _running_gear(s:Dictionary,dt:float,throttle:float,wet:bool)->void:
	var heavy:bool=s.type==1
	var pace:=absf(s.speed)
	var travel:Vector2=s.belts-last_track
	last_track=s.belts
	# Integrate differential travel before mapping it to load. At high render
	# FPS several frames can share a single physics sample of the belts.
	var differential:=absf(travel.x-travel.y)*.5/maxf(.001,dt)
	_turn=lerpf(_turn,differential,1.-exp(-dt*10.))
	var pivot:=smoothstep(.06,.90 if heavy else 1.15,_turn)
	var grip:=maxf(smoothstep(.18,8.6,pace),.39*pivot)
	strain=lerpf(strain,grip,1.-exp(-dt*8.))
	if strain<.0001 and grip==0.:strain=0.
	_water=lerpf(_water,1. if wet else 0.,1.-exp(-dt*(12. if wet else 7.)))
	var active:float=1. if s.live and not s.faults.has("motor") else 0.
	var demand:=clampf(absf(throttle),0.,1.) if not s.get("fixing",false) else 0.
	_pull=lerpf(_pull,maxf(demand,.72*pivot)*active,1.-exp(-dt*(5.2 if heavy else 8.)))
	# Same forward and reverse limits as Vehicle.drive. The heavier engine
	# responds more slowly and keeps more of its low loaded layer.
	var top:=10.8 if heavy else 13.6
	if s.speed<0.:top=4.6 if heavy else 5.5
	var speed:=minf(1.,pace/top)
	var goal:=.35*_pull+.65*speed*(1.45-.45*speed)+.075*_water*strain
	rev=lerpf(rev,minf(goal,1.),1.-exp(-dt*(4.6 if heavy else 7.)))
	# Small independent speed fluctuations keep the short recordings from
	# repeating in lockstep during long, steady runs.
	var drift:=sin(clock*1.57+.43*sin(clock*.93))
	var texture:=sqrt(strain)
	var load_flutter:=sin(clock*.87+.58*sin(clock*2.66))
	var shaft:=sin(clock*1.11+.53*sin(clock*2.36))
	if heavy:
		_layer("idle",(.128-.087*rev)*active,.82+.59*rev+.012*drift)
		_layer("labour",(.054+.071*_pull+.026*rev)*active,.68+.55*rev-.012*load_flutter)
		_layer("drive",(.021+.084*rev)*active,.60+.63*rev+.012*shaft)
	else:
		_layer("idle",(.124-.088*rev)*active,.99+.79*rev+.015*drift)
		_layer("labour",(.024+.052*_pull+.023*rev)*active,.78+.81*rev-.012*load_flutter)
		_layer("drive",(.035+.117*rev)*active,.74+.81*rev+.014*shaft)
	var pitch:=.86 if heavy else 1.
	_layer("links",(.108*texture+.036*pivot)*(1.-.26*_water),pitch*(.71+.89*strain+.013*drift))
	_layer("earth",(.081*strain+.024*pivot)*(1.-.74*_water),pitch*(.79+.78*strain-.018*shaft))
	_layer("ford",.163*texture*_water,.79+.42*strain-.018*drift)

func update(dt:float,eye:Vector3,units:Array,throttle:float,wet:bool,optic:bool,shells:Array)->void:
	if not running or fade_down or bank.is_empty() or units.is_empty():return
	cam_position=eye
	clock+=dt
	mix=lerpf(mix,.27 if menu else (.76 if optic else 1.),minf(dt*7.,1.))
	_air=lerpf(_air,.023 if optic and not menu else .046,minf(dt*7.,1.))
	_dip*=exp(-dt*5.)
	_arrivals(clock)
	var s:Dictionary=units[0]
	_running_gear(s,dt,throttle,wet)
	_layer("air",_air,.88+.08*sin(.51*clock))
	_layer("fire",.15 if s.blaze>0. or not s.live else 0.,.86+.013*sin(clock*1.26))
	if not menu and volume>SILENT:
		_rivals(units,dt)
		if prev_load>.001 and s.loading<=.001 and s.live:inside("load",.34,.81 if s.type==1 else .94)
		if old_damage>0 and s.faults.is_empty() and s.live:inside("seat",.345,1.03 if s.type==1 else 1.12)
		if old_crew>s.crew.size()-s.crew.count(-1):inside("punch",.25,.59)
		if clock-last_flyby>.62:
			for projectile in shells:
				var offset:Vector3=projectile.p-eye
				if offset.dot(projectile.v)<0. and offset.length()<14.:
					last_flyby=clock
					inside("pass",.24,1.14)
					break
	old_damage=s.faults.size()
	old_crew=s.crew.size()-s.crew.count(-1)
	prev_load=s.loading
