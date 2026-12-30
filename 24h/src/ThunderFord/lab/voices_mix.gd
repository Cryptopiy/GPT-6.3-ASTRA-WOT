extends SceneTree
## godot --headless --audio-driver Dummy --path . --script res://lab/voices_mix.gd
const Sound = preload("res://audio/engine.gd")
const Battle = preload("res://forces/battle.gd")
const Flat = preload("res://forces/lab/flat.gd")
const BANK := "67f6f7843fb912d83c3c583e6544bb60c016b4b6ec107b5383650c4a68cbe706"
const N := 8192
const ROUNDS := 3

var audio: Sound
var full: Array
var thin: Array
var yard: Dictionary
var pool: Array
var voices := {}
var bank_ids := PackedInt64Array()
var flank := 0 # left, right and centre relative to the listener
var releases := 0
var bursts := 0
var tap := AudioEffectCapture.new()
var cursor := 0
var silent := 0
var peak := Vector2.ZERO
var maximum := 0
var checks := 0
var failures := 0
var trial := "build"

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", trial, " ", why)

func _counts() -> Vector3i:
	return Vector3i(Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

func _voices(expected: int) -> String:
	var playing := 0
	var valid := true
	for p in audio.get_children():
		valid = valid and p.bus == audio._bus and p.max_polyphony == 1 and not p.stream_paused
		if p.playing:
			playing += 1
			if not p.has_stream_playback():
				valid = false
				continue
			var voice: AudioStreamPlayback = p.get_stream_playback()
			valid = valid and voice.is_playing() and voice.get_playback_position() > 0.0
			if expected > 8: voices[voice.get_instance_id()] = true
	maximum = maxi(maximum, playing)
	_check(valid and playing == expected, "live players %d, expected %d" % [playing, expected])
	_check(audio.get_children() == pool + audio.motors.values(), "changed pool or leaked motor")
	_check(AudioServer.bus_count == 2 and AudioServer.get_bus_index(audio._bus) == 1
		and (expected == 0 or not AudioServer.is_bus_mute(1)), "private bus")
	if expected > 8:
		# Between waves replace 18 spatial and 6 local effects. Only the
		# last wave must also create six motors, leaving the other two intact.
		_check(voices.size() == [40, 64, 94][bursts % 3], "unexpected playback turnover")
		bursts += 1
		return "MIX %s active=%d motors=%d emitted=%d queued=%d" % [
			trial, playing, audio.motors.size(), audio.emitted, audio.staged.size()]
	return ""

# Close the whole previous interval at the command itself. No samples discarded
# between phases, including callbacks that arrive while the test is busy.
func _window(label: String, expected: int, command: Callable) -> PackedVector2Array:
	trial = label
	var deadline := Time.get_ticks_msec() + 5000
	await physics_frame
	await process_frame
	# Pending 3D play() needs a physics update and a real mixer callback.
	var target := maxi(cursor + N, tap.get_pushed_frames() + (4096 if expected > 8 else 0))
	# After a reset, let the real _process reopen the draining bus and
	# Godot retire stopped playbacks. Count this entire wait as strict silence.
	var resetting := expected == 0 and is_instance_valid(audio) and audio.running
	while tap.get_pushed_frames() < target or (resetting and AudioServer.is_bus_mute(1)):
		if Time.get_ticks_msec() > deadline:
			_check(false, "Dummy stalled or bus stayed muted")
			quit(1)
			return PackedVector2Array()
		await process_frame
	AudioServer.lock()
	var end := tap.get_pushed_frames()
	var info := _voices(expected) if is_instance_valid(audio) else ""
	command.call()
	var stop := tap.get_pushed_frames()
	AudioServer.unlock()
	if not info.is_empty(): print(info)
	_check(stop == end, "command crossed a mixer callback")
	var buf := tap.get_buffer(end - cursor)
	_check(buf.size() == end - cursor and buf.size() >= N, "incomplete Master capture")
	cursor = end
	var top := Vector2.ZERO
	var side := 0.0
	for frame in buf:
		if not frame.is_finite():
			_check(false, "non-finite stereo sample")
			break
		top = top.max(frame.abs())
		side = maxf(side, absf(frame.x - frame.y))
	peak = peak.max(top)
	_check(maxf(top.x, top.y) <= db_to_linear(-1.2) + 0.00001, "ceiling " + str(top))
	if expected == 0:
		silent += buf.size()
		_check(top == Vector2.ZERO, "leak from frame zero, peak " + str(top))
	else:
		_check(minf(top.x, top.y) > 0.0 and side > 0.0, "missing stereo")
	return buf.slice(0, N)

func _reset(menu: bool) -> void:
	audio.clear()
	full[0].blaze = 0.0
	audio.begin(yard if menu else full[0], menu)
	_check(audio.staged.is_empty() and audio.motors.is_empty() and audio.emitted == 0
		and audio.slot == 0 and audio.slot2 == 0 and audio.clock == 0.0, "old battle state")

func _start(menu: bool) -> void:
	if menu and not voices.is_empty():
		# Keep just IDs. A live reference in the probe would change lifetime.
		var retained := 0
		for id in voices:
			if is_instance_id_valid(id): retained += 1
		_check(retained == 0, "%d old playbacks retained" % retained)
		releases += voices.size() - retained
		voices.clear()
	# Pass the latest possible arrival of any old shot (680 m).
	audio.update(2.1, Vector3.ZERO, [yard if menu else full[0]], 0.0 if menu else 1.0, not menu, false, [])
	_check(audio.emitted == 0 and audio.staged.is_empty() and audio.menu == menu, "late battle event")

func _wave(k: int) -> void:
	# 37 immediate + 23 delayed, then a smaller formation when the 23 arrive.
	# Refill the freed slots, replace 3D voices again and leave 60 in flight.
	var near: int = [37, 0, 23][k]
	var room := 60 - audio.staged.size() # the next 12 near reports must be rejected
	for i in range(room + 12):
		var p := Vector3(6 * flank, 0, -6)
		if i >= near and i < room: p = Vector3.FORWARD * (353 if k == 0 else 675)
		audio.report({"kind":["fire","wreck","hit"][i % 3], "id":1 + i % 8, "p":p}, full)
	_check(audio.staged.size() == 60, "delay queue capacity")
	for i in 4: audio.report({"kind":"fire", "id":0}, full)
	audio.report({"kind":"smoke", "id":0}, full)
	for i in 3:
		audio.report({"kind":"hit", "victim":0, "ricochet":i == 1, "damage":{"through":i == 2}}, full)
	for i in 2: audio.report({"kind":"wreck", "id":0}, full)
	full[0].blaze = 1.0
	audio.update(1.0 if k == 1 else 1.0/60, Vector3.ZERO, thin if k == 1 else full, 1.0, true, false, [])
	var sent: int = [37, 60, 83][k]
	_check(audio.emitted == sent + 14 * (k + 1) and audio.slot == sent % 18
		and audio.slot2 == 14 * (k + 1) % 6, "wrong dispatch or slot wrap")
	_check(audio.staged.size() == (23 if k == 0 else 37), "wrong delayed cohort")
	_check(audio.motors.size() == (2 if k == 1 else 8) and audio.motors.has(5) and audio.motors.has(6), "motor culling")
	if k == 2:
		for i in 23: audio.report({"kind":"fire", "id":1, "p":Vector3.FORWARD * 675}, full)
		_check(audio.staged.size() == 60, "queue before exit")

func _session(model: int) -> void:
	# Use game snapshots with controlled positions, eligibility and damage.
	var battle := Battle.new(Flat.new(), 1, model, 2)
	yard = battle.pose_for_display(Vector2.ZERO, 0.0, 0.0, 0.0)
	full = battle.sample()
	for i in full.size():
		full[i].active = true
		full[i].live = true
		full[i].speed = 9.0
		full[i].pose.origin = Vector3(i * 4, 0, -i * 5)
	full[0].blaze = 1.0
	thin = full.slice(0, 7, 1, true)
	thin[1].pose.origin = Vector3.RIGHT * 161
	thin[2].live = false
	thin[3].active = false
	thin[4].faults.motor = 1.0
	thin[5].pose.origin = Vector3.RIGHT * 160
	audio = Sound.new()
	root.add_child(audio)
	audio.build(false)
	audio.set_master(1.0)
	pool = audio.get_children()
	for wav in audio.bank.values(): bank_ids.append(wav.get_instance_id())
	_check(pool.size() == 32 and audio.streams.size() == 8 and audio.bank.size() == 24
		and audio.one_shots.size() == 18 and audio.operator_fx.size() == 6 and not audio.muted, "live TF01 pools")
	_check(AudioServer.get_bus_effect(1, 0) is AudioEffectLimiter and Sound.CEILING_DB == -1.2, "game limiter")
	await _window("build", 0, _reset.bind(true))
	var reference: Array = []
	var base := Vector3i.ZERO
	for n in range(ROUNDS + 1):
		var tag := "%d/%d " % [model, n]
		await _window(tag + "enter garage", 0, _start.bind(true))
		var garage := await _window(tag + "garage", 4, _reset.bind(false))
		await _window(tag + "enter sortie", 0, _start.bind(false))
		var now := _counts()
		flank = [-1, 1, 0][n % ROUNDS]
		var sortie := await _window(tag + "sortie", 7, _wave.bind(0) if n < ROUNDS else audio.clear)
		if n == 0:
			reference = [garage, sortie]
			base = now
		else:
			_check(garage == reference[0], "garage differs from clean start")
			_check(sortie == reference[1], "sortie differs from clean start")
			_check(now == base, "resource growth " + str(now))
		print("RESET ", tag, "nodes/resources/orphans=", now, " reference=", n == 0)
		if n == ROUNDS: break
		await _window(tag + "full", 40, _wave.bind(1))
		await _window(tag + "culled", 34, _wave.bind(2))
		await _window(tag + "refilled", 40, _reset.bind(true))
	await audio.shutdown()
	audio.free()
	pool.clear()

func _run() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or \
			AudioServer.get_speaker_mode() != AudioServer.SPEAKER_MODE_STEREO or AudioServer.bus_count != 1 or \
			AudioServer.get_bus_effect_count(0) != 0 or not FileAccess.file_exists(Sound.SOURCE) or FileAccess.get_sha256(Sound.SOURCE) != BANK:
		printerr("Require headless, stereo Dummy, clean Master and supplied TF01 bank")
		quit(1)
		return
	var listener := Camera3D.new()
	root.add_child(listener)
	listener.current = true
	tap.buffer_length = 4.0
	AudioServer.add_bus_effect(0, tap)
	await process_frame
	var initial := _counts()
	print("Dummy ", AudioServer.get_mix_rate(), " Hz, bank=", BANK, " initial=", initial)
	for model in 2:
		await _session(model)
		await _window("shutdown", 0, func(): pass)
		for id in bank_ids: _check(not is_instance_id_valid(id), "bank resource retained")
		bank_ids.clear()
		_check(AudioServer.bus_count == 1 and _counts() == initial, "shutdown resources " + str(_counts()))
		print("CLOSED ", model, " counts=", _counts(), " buses=", AudioServer.bus_count)
	await _window("finish", 0, func(): AudioServer.remove_bus_effect(0, 0))
	listener.free()
	_check(AudioServer.get_bus_effect_count(0) == 0 and cursor == tap.get_pushed_frames()
		and tap.get_discarded_frames() == 0, "dropped or unread frames")
	_check(bursts == 6 * ROUNDS and voices.is_empty() and releases == 2 * ROUNDS * 94, "incomplete load test")
	_check(maximum == 40 and silent > 0 and minf(peak.x, peak.y) >= db_to_linear(-1.21), "load did not reach limiter")
	print("MASTER frames=", cursor, " zero=", silent, " dropped=", tap.get_discarded_frames(),
		" L=%.8f R=%.8f dBFS=(%.4f,%.4f)" % [peak.x, peak.y, linear_to_db(peak.x), linear_to_db(peak.y)])
	print("VOICES ", checks - failures, "/", checks, " max=", maximum, " windows=", bursts, " released=", releases, " failures=", failures)
	quit(1 if failures else 0)
