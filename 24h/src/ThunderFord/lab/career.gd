extends "res://lab/first_run.gd"
## godot --headless --script lab/career.gd
## Every disk profile uses a fresh, automatically removed DirAccess.create_temp().
## Do not read, move or restore a player's actual save, even for comparison.
const MAIN:="crossing.ini"
const BAK:="crossing.ini.bak"
const LEGACY:="""[view]
preset=2
mouse=1.4
volume=0.35
shake=0.55
tips=false
zero=false
perf=true
palette=true
extra="чужое поле"

[book]
deploys=12
targets=5
hits=21
fired=37
hours_s=741.125
won0=2
best0=103
won1=4
best1=139
won2=0
best2=0
won3=0
best3=0
extra=1234567890123

[sortie]
area=1
vehicle=1
level=2
extra=[6, 7]

[future]
note="Строка Resource(test) остаётся строкой"
flags={"new": true, "sequence": [2, 3]}
"""

class Local extends Ops:
	var folder:DirAccess
	var opens:=0
	var writes:=0
	var fail_write:=-1
	var truncate_write:=-1

	func _init(box:DirAccess)->void:folder=box

	func _open_directory()->DirAccess:
		opens+=1
		return folder

	func _stage(name:String,raw:PackedByteArray)->bool:
		writes+=1
		if writes==fail_write:return false
		# A short write that claimed success must still fail the readback.
		if writes==truncate_write:return super._stage(name,raw.slice(0,raw.size()-12))
		return super._stage(name,raw)

class ExitBench extends Command:
	var closed:=false
	func _quit_after_audio()->void:closed=true

func _load_profile(box:DirAccess)->Local:
	var c:=Local.new(box)
	c.initialize(false)
	return c

func _put(box:DirAccess,name:String,text:String)->void:
	var stream:=FileAccess.open(box.get_current_dir().path_join(name),FileAccess.WRITE)
	test(stream!=null,"create fixture "+name)
	if stream:
		test(stream.store_string(text),"write fixture "+name)
		stream.close()

func _read_text(box:DirAccess,name:String)->String:
	if not box.file_exists(name):return ""
	return FileAccess.get_file_as_string(box.get_current_dir().path_join(name))

func _archived(box:DirAccess,contents:String)->bool:
	for name in box.get_files():
		if name.begins_with(MAIN+".damaged-") and _read_text(box,name)==contents:return true
	return false

func _round_data(outcome:int,seconds:float)->Dictionary:
	return {"result":outcome,"clock":seconds,"hits":4,"shots":7,"kills":2}

func _first_and_legacy()->void:
	var box:=DirAccess.create_temp("ThunderFord-first")
	var c:=_load_profile(box)
	test(c.ok and not c.in_memory and c.attempts==0 and c.model==0 and c.mission==0,"fresh career")
	test(c.volume==.72 and c.motion==.65 and c.quality==1 and c.level==1 and c.sensitivity==1.,"fresh sliders")
	test(c.hints and c.auto_zero and not c.colourblind and not c.show_fps,"fresh switches")
	test(box.get_files().is_empty() and not c.cfg.has_section("sortie"),"no implicit file on first run")
	c.save()
	test(c.ok and box.file_exists(MAIN) and box.file_exists(BAK),"first committed save has fallback")
	var rounds_written:=c.writes
	c.save()
	test(c.writes==rounds_written and c.ok,"unchanged state does not rotate the backup")
	c=_load_profile(box)
	test(c.cfg.has_section("sortie") and c.attempts==0,"saved first run is distinct from a new profile")

	box=DirAccess.create_temp("ThunderFord-legacy")
	_put(box,MAIN,LEGACY)
	c=_load_profile(box)
	test(c.ok and c.model==1 and c.mission==1 and c.level==2,"0.1.0 sortie")
	test(c.quality==2 and c.volume==.35 and c.motion==.55 and c.sensitivity==1.4,"0.1.0 view")
	test(not c.hints and not c.auto_zero and c.show_fps and c.colourblind,"0.1.0 flags")
	test(c.attempts==12 and c.targets==5 and c.hits==21 and c.rounds==37 and c.elapsed==741.125,"legacy counters in seconds")
	test(c.wins==[2,4,0,0] and c.best==[103,139,0,0],"legacy per-mission records")
	test(_read_text(box,MAIN)==LEGACY and not box.file_exists(BAK),"load is read-only")
	c.tally(_round_data(2,25.5))
	test(_read_text(box,BAK)==LEGACY,"exact original survives the first upgrade")
	c=_load_profile(box)
	test(c.ok and c.attempts==13 and c.targets==7 and c.hits==25 and c.rounds==44 and c.elapsed==766.625,"loss counts once")
	test(c.wins==[2,4,0,0] and c.best==[103,139,0,0],"loss cannot set a record")
	c.tally(_round_data(1,137.+Ops.CLOCK_EPSILON*.5))
	c.model=0
	c.tally(_round_data(1,137.1))
	c.mission=2
	c.tally(_round_data(1,60.+Ops.CLOCK_EPSILON*2.))
	c.mission=0
	c.tally(_round_data(1,0.))
	c=_load_profile(box)
	test(c.model==0 and c.attempts==17 and c.wins==[3,6,1,0] and c.best==[1,137,61,0],"both vehicles, separate missions, fastest win")
	test(c.hits==41 and c.rounds==72 and c.targets==15,"hits, rounds and disabled vehicles stay independent")
	var saved:=ConfigFile.new()
	test(saved.load(box.get_current_dir().path_join(MAIN))==OK,"readable by plain ConfigFile")
	test(saved.get_value("book","deploys",-1)==17 and saved.get_value("book","best2",-1)==61,"original keys")
	test(saved.get_value("view","extra","")=="чужое поле" and saved.get_value("book","extra",0)==1234567890123,"unknown keys")
	test(saved.get_value("sortie","extra",[])==[6,7] and saved.get_value("future","flags",{})=={"new":true,"sequence":[2,3]},"typed extension data")
	test(saved.get_value("future","note","")=="Строка Resource(test) остаётся строкой","quoted extra content")
	var last:=_read_text(box,MAIN)
	var old_time:=c.elapsed
	c.tally(_round_data(0,90.))
	c.mission=3
	c.tally(_round_data(1,98.))
	c.tally(_round_data(2,84.))
	test(c.elapsed==old_time and c.attempts==17 and _read_text(box,MAIN)==last,"aborted and practice runs never count or save")
	c.save()
	c=_load_profile(box)
	test(c.mission==3 and c.attempts==17 and c.wins[3]==0 and c.best[3]==0,"range choice can persist separately")
	_put(box,MAIN,_read_text(box,MAIN)+"\n[newer]\nlabel=\"добавлено\"\n")
	c=_load_profile(box)
	c.volume=.2
	c.save()
	test(c.ok and _load_profile(box).cfg.get_value("newer","label","")=="добавлено","extension appended after the marker")

func _limits()->void:
	var box:=DirAccess.create_temp("ThunderFord-limits")
	var text:=LEGACY.replace("preset=2","preset=90").replace("vehicle=1","vehicle=-9").replace("area=1","area=15").replace("level=2","level=-42")
	text=text.replace("volume=0.35","volume=3.0").replace("mouse=1.4","mouse=-7.0").replace("shake=0.55","shake=2")
	text=text.replace("targets=5","targets=-5").replace("won0=2","won0=-7").replace("best0=103","best0=-33").replace("hours_s=741.125","hours_s=-1234")
	_put(box,MAIN,text)
	var c:=_load_profile(box)
	test(c.quality==2 and c.level==0 and c.model==0 and c.mission==3,"bounded selectors")
	test(c.sensitivity==.3 and c.motion==1. and c.volume==1.,"bounded sliders")
	test(c.targets==0 and c.wins[0]==0 and c.best[0]==0 and c.elapsed==0.,"no negative career values")
	c.mission=0
	c.attempts=Ops.MAX_COUNT
	c.hits=Ops.MAX_COUNT-1
	c.rounds=Ops.MAX_COUNT
	c.targets=Ops.MAX_COUNT-1
	c.wins[0]=Ops.MAX_COUNT
	c.best[1]=Ops.MAX_COUNT
	c.elapsed=Ops.MAX_SECONDS-2.
	c.tally(_round_data(1,5.75))
	c=_load_profile(box)
	test(c.ok and c.attempts==Ops.MAX_COUNT and c.targets==Ops.MAX_COUNT and c.hits==Ops.MAX_COUNT and c.rounds==Ops.MAX_COUNT,"no signed overflow")
	test(c.wins[0]==Ops.MAX_COUNT and c.best[0]==6 and c.best[1]==Ops.MAX_COUNT,"full-width records")
	test(c.elapsed==Ops.MAX_SECONDS and Ops.clock_text(c.elapsed)=="150119987579016:31","safe elapsed limit")
	test(Ops.seconds_text(c.best[1])=="153722867280912930:07","exact integer minutes")
	test(Ops.clock_text(60.00001,true)=="01:01" and Ops.clock_text(60.0000005,true)=="01:00","countdown boundary")

	box=DirAccess.create_temp("ThunderFord-types")
	text=LEGACY.replace("mouse=1.4","mouse=nan").replace("shake=0.55","shake=inf").replace("zero=false","zero=[]")
	text=text.replace("hours_s=741.125","hours_s=-inf").replace("deploys=12","deploys=[3]").replace("vehicle=1","vehicle=\"wrong\"")
	_put(box,MAIN,text)
	c=_load_profile(box)
	test(not c.ok and c.model==0 and c.auto_zero and c.sensitivity==1. and c.motion==.65,"bad types and non-finite values")
	test(c.elapsed==0. and c.attempts==0 and c.hits==21 and c.wins[1]==4,"usable values survive invalid neighbors")
	c.save()
	test(c.ok and _archived(box,text) and _load_profile(box).ok,"repair keeps the exact damaged input")

func _failures_and_recovery()->void:
	var box:=DirAccess.create_temp("ThunderFord-failure")
	var c:=_load_profile(box)
	c.fail_write=1
	c.save()
	test(not c.ok and box.get_files().is_empty() and not c.cfg.has_section("sortie"),"failure on first write")
	c.save()
	test(c.ok and c.notice.is_empty(),"retry clears failure")
	c.tally(_round_data(1,101.2))
	var old:=_read_text(box,MAIN)
	var earlier:=_read_text(box,BAK)
	c.fail_write=c.writes+1
	c.tally(_round_data(2,22.))
	test(not c.ok and c.attempts==2 and _read_text(box,MAIN)==old and _read_text(box,BAK)==earlier,"failed backup leaves both generations")
	c.truncate_write=c.writes+2
	c.save()
	test(not c.ok and _read_text(box,MAIN)==old and _read_text(box,BAK)==old,"short primary rejected with good backup")
	test(box.get_directories().is_empty() and _load_profile(box).attempts==1,"failure cleanup and restart")
	c.save()
	test(c.ok and _load_profile(box).attempts==2,"retry retains the in-memory tally exactly once")
	# Simulate a stopped process, first with a partial stage, then during replacement.
	var orphan:=MAIN+".tmp-orphan"
	test(box.make_dir(orphan)==OK,"reserve interrupted stage")
	_put(box,orphan.path_join("part"),old.left(67))
	test(_load_profile(box).attempts==2,"committed file wins over an abandoned write")
	test(box.remove(MAIN)==OK,"simulate missing primary")
	c=_load_profile(box)
	test(not c.ok and c.attempts==1 and not box.file_exists(MAIN),"backup recovery with no load-time writes")
	c.save()
	test(c.ok and _read_text(box,MAIN)==old and _read_text(box,BAK)==old,"recover missing primary")
	test(_read_text(box,orphan.path_join("part"))==old.left(67),"unowned staging names are left alone")
	for damaged in [old.left(old.find("level=")+6),old.left(old.find(Ops.FOOTER)),LEGACY.left(LEGACY.find("[sortie]")),""]:
		_put(box,MAIN,damaged)
		c=_load_profile(box)
		test(not c.ok and c.attempts==1 and c.best[0]==102 and _read_text(box,MAIN)==damaged,"incomplete primary uses verified backup")
		c.save()
		test(c.ok and _archived(box,damaged) and _read_text(box,BAK)==old,"preserve damaged bytes before repair")
		test(_load_profile(box).ok and _read_text(box,MAIN)==old,"repair survives restart")
	var torn_backup:=old.left(53)
	_put(box,BAK,torn_backup)
	c=_load_profile(box)
	c.volume=.15
	c.save()
	test(c.ok and _archived(box,torn_backup) and _read_text(box,BAK)==old and _load_profile(box).volume==.15,"damaged backup repaired from intact primary")

	box=DirAccess.create_temp("ThunderFord-partial")
	var partial:=LEGACY.left(LEGACY.find("[sortie]"))
	_put(box,MAIN,partial)
	c=_load_profile(box)
	test(not c.ok and c.attempts==12 and c.mission==0,"salvage incomplete legacy file without backup")
	c.save()
	test(c.ok and _archived(box,partial) and _load_profile(box).attempts==12,"salvaged profile and original both retained")
	box=DirAccess.create_temp("ThunderFord-broken")
	var broken:=old.left(32)
	_put(box,MAIN,broken)
	c=_load_profile(box)
	c.save()
	test(not c.ok and _read_text(box,MAIN)==broken and not box.file_exists(BAK),"no blank overwrite of unrecoverable save")

func _unrelated_files()->void:
	var foreign:="[other]\nimportant=42\n"
	for name in [MAIN,BAK]:
		var box:=DirAccess.create_temp("ThunderFord-unrelated")
		_put(box,name,foreign)
		var c:=_load_profile(box)
		c.tally(_round_data(1,28.))
		c.save()
		test(not c.ok and _read_text(box,name)==foreign and box.get_files().size()==1,"unrelated "+name)
		box=DirAccess.create_temp("ThunderFord-conflict")
		c=_load_profile(box)
		test(box.make_dir(name)==OK,"create actual destination conflict")
		c.save()
		test(not c.ok and box.dir_exists(name) and not box.file_exists(MAIN),"destination unavailable "+name)
		test(box.remove(name)==OK,"remove test conflict")
		c.save()
		test(c.ok and _load_profile(box).ok,"retry destination "+name)
	var box:=DirAccess.create_temp("ThunderFord-stale")
	var first:=_load_profile(box)
	var stale:=_load_profile(box)
	first.tally(_round_data(1,12.))
	stale.tally(_round_data(2,17.))
	test(not stale.ok and _load_profile(box).wins[0]==1,"late first launch cannot replace a newer save")
	_put(box,MAIN,LEGACY)
	first.model=1
	first.save()
	test(not first.ok and _read_text(box,MAIN)==LEGACY,"external replacement protected")
	# Both ends of a test link are inside the same private temporary directory.
	if OS.get_name()=="Linux":
		for name in [MAIN,BAK]:
			box=DirAccess.create_temp("ThunderFord-link")
			_put(box,"neighbor",LEGACY)
			var path:=box.get_current_dir()
			test(box.create_link(path.path_join("neighbor"),path.path_join(name))==OK,"prepare local link")
			var c:=_load_profile(box)
			c.save()
			test(not c.ok and c.attempts==0 and box.is_link(name) and _read_text(box,"neighbor")==LEGACY,"no following links "+name)

func _closing()->void:
	var box:=DirAccess.create_temp("ThunderFord-exit")
	var game:=ExitBench.new()
	game.audio=Command.Sound.new()
	game.add_child(game.audio)
	game.cfg=_load_profile(box)
	game.ready_for_input=true
	game.cfg.mission=2
	game.cfg.model=1
	game.cfg.volume=.25
	game._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var after:=_load_profile(box)
	test(game.closed and after.ok and after.mission==2 and after.model==1 and after.volume==.25,"window close and restart")
	game.closed=false
	game.cfg=after
	after.hints=false
	after.model=0
	game.prompt="exit"
	game.act("yes")
	after=_load_profile(box)
	test(game.closed and not after.hints and after.model==0,"confirmed exit and restart")
	game.free()

func _qa_actions()->void:
	var box:=DirAccess.create_temp("ThunderFord-qa")
	_put(box,MAIN,LEGACY)
	var c:=Local.new(box)
	c.save()
	c.initialize(true)
	test(c.in_memory and c.opens==0 and c.attempts==0,"pre-init and QA cannot access the store")
	app.cfg=c
	app.yard()
	key(KEY_TAB)
	key(KEY_2)
	app.act("settings")
	app.act("cfg+6")
	key(KEY_ESCAPE)
	key(KEY_ENTER)
	app.sim.hits=3
	app.sim.shots=9
	app.sim.kills=1
	app.sim.result=1
	app.sim.clock=90.
	_ticks(4)
	test(app.screen==M.RESULT and c.wins[1]==1 and c.attempts==1 and c.hits==3 and c.targets==1 and c.rounds==9,"controller scores just once in memory")
	key(KEY_ESCAPE)
	key(KEY_4)
	key(KEY_ENTER)
	_ticks(2)
	key(KEY_ESCAPE)
	app.act("home")
	app.act("yes")
	app.act("exit")
	app.act("yes")
	app._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	test(app.qa and not c.hints and c.model==1 and c.attempts==1 and c.mission==3,"QA input, range, menu and window close")
	test(c.opens==0 and c.writes==0 and _read_text(box,MAIN)==LEGACY and box.get_files().size()==1,"QA never opens the save directory")
	c.initialize(false)
	c.initialize(true)
	c.save()
	test(c.attempts==0 and c.opens==1 and c.writes==0 and not c.cfg.has_section("sortie"),"reinitializing as QA discards disk state")

func _settings_return()->void:
	# Apply the real controller's save-on-close path on a substituted disk profile.
	var box:=DirAccess.create_temp("ThunderFord-options")
	var c:=_load_profile(box)
	app.qa=false
	app.cfg=c
	app.yard()
	app.act("settings")
	app.act("cfg+1")
	c.fail_write=c.writes+1
	key(KEY_ESCAPE)
	await draw(M.YARD,"failed settings close")
	test(not c.ok and _shown("Не удалось сохранить изменения."),"error visible after closing options")
	app.act("settings")
	await draw(M.OPTIONS,"failed settings retry")
	test(_shown(c.notice),"options retain warning")
	key(KEY_ESCAPE)
	await draw(M.YARD,"successful retry")
	test(c.ok and not _shown("Не удалось сохранить изменения.") and is_equal_approx(_load_profile(box).volume,.75),"retry persists settings and removes warning")
	key(KEY_TAB)
	key(KEY_3)
	key(KEY_ENTER)
	var launched:=_load_profile(box)
	test(launched.mission==2 and launched.model==1 and launched.attempts==0,"start persists selection only")
	app.sim.wreck(app.sim.vehicles[0],2,"Машина потеряна")
	c.fail_write=c.writes+1
	_ticks(3)
	await draw(M.RESULT,"failed result write")
	test(not c.ok and _shown(c.notice) and c.attempts==1 and _load_profile(box).attempts==0,"failed tally visible on result")
	key(KEY_ESCAPE)
	app.act("service")
	await draw(M.RECORD,"unsaved journal")
	test(_shown(c.notice),"unsaved journal warning")
	key(KEY_ESCAPE)
	key(KEY_4)
	key(KEY_ENTER)
	_ticks(1)
	key(KEY_ESCAPE)
	app.act("settings")
	app.act("cfg+4")
	c.fail_write=c.writes+1
	key(KEY_ESCAPE)
	await draw(M.BREAK,"failed return from options")
	test(not c.ok and _shown(c.notice),"error also visible on pause")
	app.act("home")
	app.act("yes")
	c.save()
	var resumed:=_load_profile(box)
	test(resumed.attempts==1 and resumed.mission==3 and resumed.model==1 and not resumed.auto_zero,"range exit, retry and restart")
	test(box.remove(MAIN)==OK,"interrupt during replacement")
	app.cfg=_load_profile(box)
	app.yard()
	await draw(M.YARD,"recover backup")
	test(_shown("Загружена резервная копия."),"recovery is visible")
	app.qa=true

func _layout_matrix()->void:
	for size in SIZES+[Vector2(1280,960)]:
		await size_at(size)
		_launch()
		app.act("service")
		await draw(M.RECORD,"new journal")
		test(_shown("0 / 0") and _shown("—") and _shown("00:00"),"empty record and ratio")
		key(KEY_ESCAPE)
		var c:Ops=app.cfg
		c.show_fps=true
		c.colourblind=true
		c.attempts=Ops.MAX_COUNT
		c.elapsed=Ops.MAX_SECONDS
		c.hits=Ops.MAX_COUNT-11
		c.rounds=Ops.MAX_COUNT
		c.targets=Ops.MAX_COUNT-97
		c.wins=[Ops.MAX_COUNT-1,0,1234567890123456789,0]
		c.best=[Ops.MAX_COUNT,0,987654321098765432,0]
		c.ok=false
		c.notice="Не удалось прочитать сохранение. Запись отключена."
		await draw(M.YARD,"large wins")
		_legibility("garage",14)
		test(_shown("×9223372036854775806") and _shown("×1234567890123456789") and _shown("Победы"),"full win labels")
		test(_shown(c.notice) and _shown(Ops.MODES[2]),"garage warning clear of task list")
		key(KEY_ESCAPE)
		await draw(M.YARD,"exit warning")
		test(_shown("Изменения могут быть потеряны. Всё равно выйти?"),"no false assurance on exit")
		key(KEY_ESCAPE)
		app.act("service")
		await draw(M.RECORD,"64-bit career")
		_legibility("career",14)
		test(_shown("Попадания") and _shown("/ выстрелы") and _shown("Выведено из боя"),"clear column captions")
		test(_shown("9223372036854775796 / 9223372036854775807") and _shown("9223372036854775710"),"full career totals")
		test(_shown("150119987579016:31") and _shown("153722867280912930:07") and _shown("—"),"full duration, best and no record")
		var wins_box:=_bounds("9223372036854775806")
		var best_box:=_bounds("153722867280912930:07")
		test(wins_box.has_area() and best_box.has_area() and wins_box.end.x+20.<best_box.position.x,"wins and best time separated")
		test(absf(wins_box.end.x-_bounds("ПОБЕДЫ").end.x)<1. and absf(best_box.end.x-_bounds("ЛУЧШЕЕ ВРЕМЯ").end.x)<1.,"records aligned with headers")
		test(_shown(c.notice),"journal warning")
		key(KEY_ESCAPE)
		app.act("settings")
		await draw(M.OPTIONS,"settings warning")
		_legibility("options",14)
		test(_shown(c.notice),"settings warning")
		key(KEY_ESCAPE)
		key(KEY_ENTER)
		key(KEY_ESCAPE)
		await draw(M.BREAK,"pause warning")
		test(_shown(c.notice),"pause warning")
		key(KEY_ESCAPE)
		app.sim.hits=c.hits
		app.sim.shots=c.rounds
		app.sim.kills=c.targets
		app.sim.clock=c.elapsed
		app.book.distance=9007199254740991.
		app.sim.result=2
		app.sim.reason="Машина потеряна"
		_ticks(1)
		await draw(M.RESULT,"64-bit outcome")
		result_columns()
		_legibility("outcome",14)
		test(_shown("/ выстрелы") and _shown(c.notice) and _shown("9007199254740991 м"),"large result and warning")
		print("CAREER UI ",size," pages=",pages," failures=",failures)

func run()->void:
	_first_and_legacy()
	_limits()
	_failures_and_recovery()
	_unrelated_files()
	_closing()
	print("CAREER DATA ",checks-failures,"/",checks)
	_set_up()
	await size_at(Vector2(960,540))
	_launch()
	_qa_actions()
	await _settings_return()
	await _layout_matrix()
	for issue in issues.keys().slice(0,15):prints(issue,issues[issue])
	test(issues.is_empty(),"bounds, intersections and label sizes")
	print("CAREER ",checks-failures,"/",checks," failures=",failures," pages=",pages," issues=",issues.size())
	ui.queue_free()
	app.camera.queue_free()
	app.free()
	await process_frame
	quit(1 if failures else 0)
