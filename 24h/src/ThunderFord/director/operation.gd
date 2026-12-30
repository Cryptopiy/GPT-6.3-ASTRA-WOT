extends RefCounted
## Current settings and career statistics. Kept in the game's own user folder.
enum Screen { YARD, SORTIE, BREAK, RESULT, OPTIONS, KEYS, MECHANIC, BRIEF, RECORD }
const VEHICLES:=["М-36","Т-52"]
const NAMES:=["Стриж","Вепрь"]
const WEIGHT:=["Средний танк","Тяжёлый танк"]
const MODES:=["Переправа","Оборона двора","По северной дороге","Полигон"]
const MODE_TYPE:=["Наступление","Защита","Рейд","Учебный выезд"]
const MISSION_AT:=["Северный съезд","Каменный Двор","Сады","Стрельбище"]
const MAP_LABELS:=[
	["Сады",-330.,-300.],["Каменный Двор",0.,-290.],["Элеватор",330.,-290.],
	["Западный брод",-345.,-59.],["Железный мост",0.,54.],["Восточный брод",350.,-55.],
	["Лесной двор",-330.,356.],["Южный тракт",0.,371.],["Полигон",349.,381.]]
const BRIEF_TEXT:=[
	["Займи северный съезд с моста.","Удерживай круг 9 секунд без противника."],
	["Сохрани контроль над площадью.","Отрази три волны или продержись до конца."],
	["Пройди от садов до элеватора.","Захвати по порядку три рубежа."],
	["Три неподвижные и две подвижные цели.","Без ответного огня. Боезапас не ограничен."]]
const ADVICE:=[
	["Прямой путь идёт через мост.","Если дорога простреливается,","уходи западнее, к броду."],
	["Когда враг остаётся на площади","один, он занимает её за 22 секунды.","Вернись в круг и прерви захват."],
	["Выбери путь к западному броду.","На каждом рубеже удерживай круг","8 секунд без вражеской техники."],
	["Следи за кольцом наведения.","Пока башня поворачивается, выстрел","уйдёт в сторону от центра прицела."]]
const GOAL_TITLES:=["Сады","Каменный Двор","Элеватор"]
const LEVEL_NAMES:=["Спокойная","Обычная","Высокая"]
const QUALITY:=["Лёгкая","Средняя","Высокая"]
const CREW:=["Механик","Наводчик","Заряжающий","Командир"]
const SURNAMES:=["Котов","Зуев","Орлов","Ветров"]
const STATIONS:=["М","Н","З","К"]
const CELL_NAMES:=["crew0","crew1","crew2","crew3","left","right","gear","motor","ring","breech","gun","fuel","rack"]
const PART_NAMES:=["Механик","Наводчик","Заряжающий","Командир","Левая гусеница","Правая гусеница","Коробка передач","Двигатель","Поворот башни","Затвор","Ствол","Баки","Боеукладка"]
const MAIN:="crossing.ini"
const OPTIONS_PATH:="user://"+MAIN
const BACKUP:=MAIN+".bak"
const HEADER:="; ThunderFord crossing.ini"
const FOOTER:="; End ThunderFord crossing.ini"
const MAX_BYTES:=4*1024*1024
const MAX_COUNT:=9223372036854775807
const MAX_SECONDS:=9007199254740991. # Last consecutive whole seconds in a double.
# Repeated 1/60 s increments can put a whole second just either side of a boundary.
const CLOCK_EPSILON:=0.000001
var quality:=1
var level:=1
var sensitivity:=1.
var volume:=.72
var motion:=.65
var hints:=true
var auto_zero:=true
var show_fps:=false
var colourblind:=false
var mission:=0
var model:=0
var wins:=[0,0,0,0]
var best:=[0,0,0,0]
var attempts:=0
var targets:=0
var hits:=0
var rounds:=0
var elapsed:=.0
# Until initialize(false), even a stray save() can only affect this instance.
var in_memory:=true
var ok:=true
var notice:=""
var cfg:=ConfigFile.new()

# An absent file, an unreadable file and an empty file are different states.
class Slot:
	var present:=false
	var blocked:=false
	var raw:=PackedByteArray()
	var data:ConfigFile
	var complete:=false
	var owned:=false

	func matches(other:Slot)->bool:
		return not blocked and not other.blocked and present==other.present and raw==other.raw

var _dir:DirAccess
var _main:Slot
var _backup:Slot

func _open_directory()->DirAccess:
	# The isolated test substitutes the directory, never a path from the INI.
	return DirAccess.open(OPTIONS_PATH.get_base_dir())

func _warn(reason:String)->void:
	ok=false
	notice=reason

func _fields()->Dictionary:
	var view:={"preset":quality,"mouse":sensitivity,"volume":volume,"shake":motion,"tips":hints,"zero":auto_zero,"perf":show_fps,"palette":colourblind}
	var book:={"deploys":attempts,"targets":targets,"hits":hits,"fired":rounds,"hours_s":elapsed}
	for i in 4:
		book["won"+str(i)]=wins[i]
		book["best"+str(i)]=best[i]
	return {"view":view,"book":book,"sortie":{"area":mission,"vehicle":model,"level":level}}

func _read(name:String)->Slot:
	var slot:=Slot.new()
	if _dir.is_link(name) or _dir.dir_exists(name):
		slot.blocked=true
		return slot
	var stream:=FileAccess.open(_dir.get_current_dir().path_join(name),FileAccess.READ)
	if not stream:
		slot.blocked=FileAccess.get_open_error()!=ERR_FILE_NOT_FOUND or _dir.file_exists(name)
		return slot
	slot.present=true
	var length:=stream.get_length()
	if length>MAX_BYTES or length<0:
		slot.blocked=true
	else:
		if length>0:slot.raw=stream.get_buffer(length)
		slot.blocked=slot.raw.size()!=length or stream.get_error()!=OK
	stream.close()
	return slot

static func _compatible(value:Variant,example:Variant)->bool:
	if example is bool:return value is bool or (value is int and value in [0,1])
	if value is int:return true
	return value is float and is_finite(value) and (example is float or value==floor(value))

func _decode(slot:Slot)->void:
	if slot.blocked or not slot.present or slot.raw.is_empty() or 0 in slot.raw:return
	var text:=slot.raw.get_string_from_utf8()
	if text.to_utf8_buffer()!=slot.raw:return
	var marked:=text.begins_with(HEADER)
	slot.owned=marked
	# New sections may have been appended by a newer version after our footer.
	if marked and FOOTER not in text.replace("\r\n","\n").split("\n"):return
	if not marked and not ("[view]" in text or "[book]" in text or "[sortie]" in text):return
	# ConfigFile supports resources and serialized objects. Never resolve paths
	# or instantiate objects supplied by a settings file, even in extra fields.
	var tokens:=RegEx.create_from_string(r'"(?:[^"\\]|\\.)*"|;[^\n]*|\b(?:Object|Resource|ExtResource|SubResource)\s*\(')
	for token in tokens.search_all(text):
		if token.get_string()[0] not in ['"',';']:return
	var parsed:=ConfigFile.new()
	if parsed.parse(text)!=OK:return
	var fields:=_fields()
	var recognized:=0
	var full:=true
	for section in fields:
		var found:=false
		for key in fields[section]:
			if not parsed.has_section_key(section,key):
				full=false
				continue
			if _compatible(parsed.get_value(section,key),fields[section][key]):
				found=true
			else:
				# Retain usable legacy fields, never pass a container to int()/bool().
				parsed.erase_section_key(section,key)
				full=false
		if found:recognized+=1
	if recognized==0:return
	slot.data=parsed
	slot.owned=marked or recognized>=2
	slot.complete=full

func _count(key:String,source:ConfigFile=cfg)->int:
	var value:Variant=source.get_value("book",key,0)
	if value is float and value>=float(MAX_COUNT):return MAX_COUNT
	return maxi(0,int(value)) if value>0 else 0

func _restore()->void:
	quality=int(clamp(cfg.get_value("view","preset",1),0,2))
	level=int(clamp(cfg.get_value("sortie","level",1),0,2))
	sensitivity=clampf(float(cfg.get_value("view","mouse",1.)),.3,2.3)
	volume=clampf(float(cfg.get_value("view","volume",.72)),0.,1.)
	motion=clampf(float(cfg.get_value("view","shake",.65)),0.,1.)
	hints=bool(cfg.get_value("view","tips",true))
	auto_zero=bool(cfg.get_value("view","zero",true))
	show_fps=bool(cfg.get_value("view","perf",false))
	colourblind=bool(cfg.get_value("view","palette",false))
	mission=int(clamp(cfg.get_value("sortie","area",0),0,3))
	model=int(clamp(cfg.get_value("sortie","vehicle",0),0,1))
	for i in 4:
		wins[i]=_count("won"+str(i))
		best[i]=_count("best"+str(i))
	attempts=_count("deploys")
	targets=_count("targets")
	hits=_count("hits")
	rounds=_count("fired")
	elapsed=clampf(float(cfg.get_value("book","hours_s",0.)),0.,MAX_SECONDS)

func initialize(qa:bool)->void:
	in_memory=qa
	_dir=null
	_main=null
	_backup=null
	cfg=ConfigFile.new()
	ok=true
	notice=""
	_restore()
	if in_memory:return
	_dir=_open_directory()
	if not _dir:
		_warn("Нет доступа к папке сохранений.")
		return
	_main=_read(MAIN)
	_backup=_read(BACKUP)
	_decode(_main)
	_decode(_backup)
	if _main.complete:
		cfg=_main.data
	elif _backup.complete:
		cfg=_backup.data
		_warn("Загружена резервная копия.")
	elif _main.data:
		cfg=_main.data
		_warn("Файл неполный. Загружена часть данных.")
	elif _main.present or _backup.present or _main.blocked or _backup.blocked:
		_warn("Не удалось прочитать сохранение. Запись отключена.")
	_restore()

func _encode()->PackedByteArray:
	var next:=ConfigFile.new()
	# Preserve other versions' keys and sections, including their Variant types.
	for section in cfg.get_sections():
		for key in cfg.get_section_keys(section):
			next.set_value(section,key,cfg.get_value(section,key))
	var fields:=_fields()
	for section in fields:
		for key in fields[section]:next.set_value(section,key,fields[section][key])
	return (HEADER+"\n"+next.encode_to_text()+"\n"+FOOTER+"\n").to_utf8_buffer()

func _stage(name:String,raw:PackedByteArray)->bool:
	var stream:=FileAccess.open(_dir.get_current_dir().path_join(name),FileAccess.WRITE)
	if not stream:return false
	var written:=stream.store_buffer(raw)
	stream.flush()
	var good:=written and stream.get_error()==OK
	stream.close()
	return good

func _install(name:String,prior:Slot,raw:PackedByteArray,archive:=false)->Slot:
	# Reserve a new private staging area on the same volume. WRITE is never
	# opened on an existing save, backup, link or somebody else's .tmp.
	var scratch:=MAIN+".tmp-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	if _dir.make_dir(scratch)!=OK:return null
	var pending:=scratch.path_join("part")
	var installed:Slot
	if _stage(pending,raw):
		var copy:=_read(pending)
		if not archive:_decode(copy)
		if copy.present and not copy.blocked and copy.raw==raw and (archive or copy.complete):
			# A second process or an external editor may have changed the target.
			if prior.matches(_read(name)) and _dir.rename(pending,name)==OK:
				var final:=_read(name)
				if copy.matches(final):
					final.complete=copy.complete
					final.owned=copy.owned
					final.data=copy.data
					installed=final
	if _dir.file_exists(pending):_dir.remove(pending)
	_dir.remove(scratch)
	return installed

func _archive(slot:Slot)->bool:
	var name:=MAIN+".damaged-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	return _install(name,Slot.new(),slot.raw,true)!=null

func _commit()->bool:
	if not _dir or not _main.matches(_read(MAIN)):return false
	if _main.present:
		# Never replace an unrelated file or automatically turn a broken
		# profile into a blank one. A zero-byte save needs a proven backup.
		if not _main.owned and not _main.raw.is_empty():return false
		if not _main.data and not _backup.complete:return false
	var raw:=_encode()
	if raw.size()>MAX_BYTES:return false
	if _main.complete and raw==_main.raw:return true
	if not _backup.matches(_read(BACKUP)):return false
	if _backup.present and not _backup.complete:
		if not _main.complete or not _backup.owned or not _archive(_backup):return false
	# Keep the last complete generation until the new file passes readback.
	# On the very first write, seed the backup with the verified new profile.
	var fallback:=_main.raw if _main.complete else (_backup.raw if _backup.complete else raw)
	if not _backup.complete or _backup.raw!=fallback:
		# A transferred pair may be reversed. Compare the two saved profiles
		# before rotation, since tally() may already have advanced attempts.
		if _main.complete and _backup.complete and _count("deploys",_backup.data)>_count("deploys",_main.data):
			if not _archive(_backup):return false
		var previous:=_install(BACKUP,_backup,fallback)
		if not previous:return false
		_backup=previous
	if _main.present and not _main.complete and not _archive(_main):return false
	var saved:=_install(MAIN,_main,raw)
	if not saved:return false
	_main=saved
	cfg=saved.data
	return true

func save()->void:
	if in_memory:return
	if _commit():
		ok=true
		notice=""
	else:
		_warn("Не удалось сохранить изменения.")

static func _add(total:int,extra:int)->int:
	return total+clampi(extra,0,MAX_COUNT-total)

func tally(result:Dictionary)->void:
	if mission<0 or mission>=3 or result.result not in [1,2]:return
	attempts=_add(attempts,1)
	targets=_add(targets,int(result.kills))
	hits=_add(hits,int(result.hits))
	rounds=_add(rounds,int(result.shots))
	var duration:=clampf(result.clock,0.,MAX_SECONDS) if is_finite(result.clock) else 0.
	elapsed=minf(MAX_SECONDS,elapsed+duration)
	if result.result==1:
		wins[mission]=_add(wins[mission],1)
		var seconds:=maxi(1,ceili(duration-CLOCK_EPSILON))
		if best[mission]==0 or seconds<best[mission]:best[mission]=seconds
	save()

static func label(key:String)->String:
	var id:=CELL_NAMES.find(key)
	return PART_NAMES[id] if id>=0 else key

static func clock_text(t:float,countdown:=false)->String:
	if not is_finite(t) or t<=0.:return "00:00"
	t=minf(t,MAX_SECONDS)
	return seconds_text(ceili(t-CLOCK_EPSILON) if countdown else floori(t+CLOCK_EPSILON))

static func seconds_text(secs:int)->String:
	@warning_ignore("integer_division")
	return "%02d:%02d"%[secs/60,secs%60]

static func xz(p:Vector3)->Vector2:
	return Vector2(p.x,p.z)
