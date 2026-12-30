extends SceneTree
## godot --headless --path . --script res://lab/future_profile.gd
## 0 — все инварианты выполнены, 1 — нарушение, 2 — сбой стенда.
const Ops=preload("res://director/operation.gd")
const M=Ops.MAIN
const B=Ops.BACKUP
const PREV:=[3,3,9,15,283.875,[0,0,3,0],[0,0,85,0]]
const LAST:=[4,4,12,20,345.25,[0,0,4,0],[0,0,62,0]]

# Никакого запасного пути к профилю игрока.
class Private extends Ops:
	var folder:DirAccess
	func _init(d:DirAccess)->void:folder=d
	func _open_directory()->DirAccess:return folder

# Настоящие временные файлы. Для проверки отказа меняется только одна
# запись части файла, проверка прочитанных байтов остаётся в Operation.
class Interrupted extends Private:
	var refuse_at:=0
	var truncate:=false
	var writes:Array[PackedByteArray]=[]
	func _stage(name:String,raw:PackedByteArray)->bool:
		writes.append(raw)
		if writes.size()==refuse_at:
			if truncate:return super._stage(name,raw.slice(0,raw.size()-1))
			return false
		return super._stage(name,raw)

var older:String
var newer:String
var checks:=0
var failed:=0
var folders:=0
var io_error:=false

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failed+=1
		print("FAIL ",label)

func path(d:DirAccess,key:String)->String:
	return d.get_current_dir().path_join(key)

func same(d:DirAccess,key:String,text:String)->bool:
	return d.file_exists(key) and FileAccess.get_file_as_bytes(path(d,key))==text.to_utf8_buffer()

func pair(main:="",backup:="")->DirAccess:
	var d:=DirAccess.create_temp("TF1H")
	if not d:
		io_error=true
		return null
	folders+=1
	for name:String in [M,B]:
		var s:=main if name==M else backup
		if s.is_empty():continue
		var file:=FileAccess.open(path(d,name),FileAccess.WRITE)
		if not file or not file.store_buffer(s.to_utf8_buffer()):
			io_error=true
			return null
		file.close()
		if not same(d,name,s):io_error=true
	return d

func read(d:DirAccess)->Private:
	var c:=Private.new(d)
	c.initialize(false)
	return c

func book(c:Private)->Array:
	return [c.attempts,c.targets,c.hits,c.rounds,c.elapsed,c.wins.duplicate(),c.best.duplicate()]

func generations()->bool:
	var d:=pair()
	if not d:return false
	var c:=read(d)
	c.mission=2
	for t:float in [84.125,97.5,102.25,61.375]:
		c.tally({"result":1,"kills":1,"hits":3,"shots":5,"clock":t})
		if not c.ok:return false
	older=FileAccess.get_file_as_string(path(d,B))
	newer=FileAccess.get_file_as_string(path(d,M))
	return book(read(pair(older)))==PREV and book(read(pair(newer)))==LAST

func copies(d:DirAccess,source:String)->PackedStringArray:
	var result:=PackedStringArray()
	for name in d.get_files():
		if name.begins_with(M+".damaged-") and same(d,name,source):result.append(name)
	return result

func transfer(reverse:bool)->void:
	var main:=older if reverse else newer
	var backup:=newer if reverse else older
	var d:=pair(main,backup)
	var c:=read(d)
	var before:=book(c)
	check(c.ok and before==(PREV if reverse else LAST),"primary stays authoritative")
	c.save()
	check(c.ok and d.get_files().size()==2 and same(d,M,main) and same(d,B,backup),"no-op leaves pair intact")
	c.hints=false
	c.save()
	var after:=read(d)
	check(c.ok and c.notice.is_empty() and after.ok and not after.hints and book(after)==before,"settings only")
	check(same(d,B,main) and d.get_directories().is_empty(),"normal rotation and cleanup")
	var archived:=copies(d,backup)
	check(archived.size()==int(reverse) and d.get_files().size()==2+int(reverse),"archive only newer backup")
	if reverse and archived.size()==1:
		var restored:=read(pair(FileAccess.get_file_as_string(path(d,archived[0]))))
		check(restored.ok and book(restored)==LAST,"archived fourth victory and record recover independently")
		after.model=1
		after.save()
		check(after.ok and copies(d,backup)==archived and d.get_files().size()==3,"subsequent save keeps a single archive")
	print("TRANSFER reversed=",reverse," active=",after.attempts," best2=",after.best[2]," archives=",archived.size())

func catch_up()->void:
	# При tally счётчик в памяти достигает четырёх. На диске до записи было три.
	var source:=newer.replace("deploys=4","deploys=4.0")+"\n[tour]\nname=\"Север\"\n"
	source=source.replace("\n","\r\n")
	var d:=pair(older,source)
	var c:=read(d)
	c.tally({"result":2,"kills":0,"hits":1,"shots":3,"clock":13.625})
	var q:=read(d)
	check(c.ok and q.ok and book(q)==[4,3,10,18,297.5,PREV[5],PREV[6]] and not q.cfg.has_section("tour"),"no merge on tally")
	check(same(d,B,older) and copies(d,source).size()==1,"compare disk counts, preserve CRLF and unknown fields")
	print("TALLY active=",q.attempts," best2=",q.best[2]," archives=",copies(d,source).size())

func refused(stage:int,short_write:=false)->void:
	var d:=pair(older,newer)
	var c:=Interrupted.new(d)
	c.initialize(false)
	c.refuse_at=stage
	c.truncate=short_write
	c.hints=false
	c.save()
	var label:=" stage="+str(stage)+" short="+str(short_write)
	check(not c.ok and not c.notice.is_empty() and c.writes.size()==stage,"write refusal reported"+label)
	check(not c.writes.is_empty() and c.writes[0]==newer.to_utf8_buffer(),"archive goes first"+label)
	var n:=int(stage>1)
	check(same(d,M,older) and same(d,B,older if stage==3 else newer),"safe generations"+label)
	check(copies(d,newer).size()==n and d.get_files().size()==2+n and d.get_directories().is_empty(),"verified copies only"+label)
	print("REFUSAL",label," ok=",c.ok," backup_original=",same(d,B,newer)," archives=",copies(d,newer).size())
	if stage==1:
		c.refuse_at=0
		c.save()
		var q:=read(d)
		check(c.ok and c.notice.is_empty() and q.ok and not q.hints and book(q)==PREV,"retry applies pending edit"+label)
		check(same(d,B,older) and copies(d,newer).size()==1,"retry archives once"+label)

func read_only()->void:
	if OS.get_name()!="Linux":return
	var d:=pair(older,newer)
	if not d:return
	var c:=read(d)
	var folder:=d.get_current_dir()
	var mode:=FileAccess.get_unix_permissions(folder)
	var limited:=FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_EXECUTE_OWNER
	if FileAccess.set_unix_permissions(folder,limited)!=OK:
		print("READ_ONLY skipped: permissions unavailable")
		return
	# Привилегированный процесс может писать даже в каталог с режимом 0500.
	var writable:=d.make_dir("probe")==OK
	if writable:d.remove("probe")
	else:
		c.hints=false
		c.save()
	if FileAccess.set_unix_permissions(folder,mode)!=OK:io_error=true
	if writable:
		print("READ_ONLY skipped: write access retained")
		return
	check(not c.ok and not c.notice.is_empty() and same(d,M,older) and same(d,B,newer),"read-only originals")
	check(d.get_files().size()==2 and d.get_directories().is_empty(),"no partial archive")
	print("READ_ONLY ok=",c.ok," files=",d.get_files().size())
	c.save()
	check(c.ok and not read(d).hints and copies(d,newer).size()==1,"retry after permission restored")

func counter_order()->void:
	# Соседние int64 неразличимы при переводе обоих в float.
	for n:int in [Ops.MAX_COUNT-2,Ops.MAX_COUNT-1,Ops.MAX_COUNT]:
		var main:=older.replace("deploys=3","deploys="+str(Ops.MAX_COUNT-1))
		var backup:=newer.replace("deploys=4","deploys="+str(n))
		var d:=pair(main,backup)
		var c:=read(d)
		c.model=1
		c.save()
		check(c.ok and same(d,B,main) and copies(d,backup).size()==int(n==Ops.MAX_COUNT),"int64 order "+str(n))

func legacy()->void:
	var text:=newer.trim_prefix(Ops.HEADER+"\n").trim_suffix(Ops.FOOTER+"\n")
	text=text.replace("preset=1","preset=2.0").replace("mouse=1.0","mouse=2.3").replace("tips=true","tips=0")
	text=text.replace("hits=12","hits=9007199254740993").replace("fired=20","fired=9223372036854775806")
	text=text.replace("[sortie]","won4=7\nbest4=51\n[sortie]")
	text+='\n[route]\ncell=Vector2i(8, 12)\nmode=&"рейд"\nstops=PackedInt64Array(5, 9007199254740993)\n'
	text=text.replace("\n","\r\n")
	var d:=pair(text,older)
	var expected:=LAST.duplicate(true)
	expected[2]=9007199254740993
	expected[3]=9223372036854775806
	for j in 6:
		var c:=read(d)
		var loaded:=c.ok and c.notice.is_empty()
		var prev:=FileAccess.get_file_as_bytes(path(d,M))
		c.model=j%2
		c.level=j%3
		c.save()
		var q:=read(d)
		var label:=" cycle "+str(j+1)
		check(loaded and c.ok and q.ok and q.model==j%2 and q.level==j%3 and q.quality==2 and
			q.sensitivity==2.3 and not q.hints and book(q)==expected,"legacy values"+label)
		var stops:Variant=q.cfg.get_value("route","stops",[])
		var mode:Variant=q.cfg.get_value("route","mode","")
		check(q.cfg.get_value("book","won4",0)==7 and q.cfg.get_value("book","best4",0)==51 and
			q.cfg.get_value("route","cell",Vector2i.ZERO)==Vector2i(8,12) and mode is StringName and
			mode==&"рейд" and stops is PackedInt64Array and stops==PackedInt64Array([5,9007199254740993]),"future data"+label)
		check(FileAccess.get_file_as_bytes(path(d,B))==prev and FileAccess.get_file_as_bytes(path(d,M))!=prev,"rotation"+label)
	print("LEGACY cycles=6 hits=",read(d).hits," rounds=",read(d).rounds)

func limits()->void:
	# Три равные записи последней точно представимой целой секунды диапазона.
	for token:String in ["9007199254740991","9007199254740991.0","9.007199254740991e15"]:
		var d:=pair(newer.replace("hours_s=345.25","hours_s="+token),older)
		var plain:=ConfigFile.new()
		if plain.load(path(d,M))!=OK:
			io_error=true
			return
		var c:=read(d)
		var first:=int(c.elapsed)
		var loaded:=c.ok and c.notice.is_empty()
		c.show_fps=true
		c.save()
		var q:=read(d)
		print("SECONDS token=",token," ConfigFile=",int(plain.get_value("book","hours_s",-1)),
			" load=",first," restart=",int(q.elapsed)," clock=",Ops.clock_text(q.elapsed)," ok=",loaded and c.ok and q.ok)
		var parsed:=int(plain.get_value("book","hours_s",-1))
		var known:=token=="9007199254740991.0" and parsed==9007199254740990
		if known:print("KNOWN Godot ConfigFile decimal limit: -1 s")
		check((known or parsed==9007199254740991) and loaded and c.ok and q.ok and
			first==parsed and int(q.elapsed)==parsed,"preserve parsed seconds "+token)

func salvage()->void:
	var bad:=newer.replace("volume=0.72","volume=nan").replace("mouse=1.0","mouse=-inf").replace("shake=0.65","shake=inf")
	bad=bad.replace("tips=true","tips=1.0").replace("preset=1","preset=1.5")
	# Полная копия старее. У повреждённой сохранилась вся статистика.
	for primary in [true,false]:
		var d:=pair(bad,older) if primary else pair(older,bad)
		var c:=read(d)
		check(c.ok==(not primary) and (not primary or not c.notice.is_empty()) and book(c)==PREV,"choose complete copy")
		c.model=1
		c.save()
		var archive:=""
		for name in d.get_files():
			if name.begins_with(M+".damaged-") and same(d,name,bad):archive=name
		check(c.ok and same(d,B,older) and not archive.is_empty(),"archive invalid view byte for byte")
		if archive.is_empty():continue
		var rescue:=pair(FileAccess.get_file_as_string(path(d,archive)))
		var q:=read(rescue)
		check(not q.ok and book(q)==LAST and q.quality==1 and q.hints and
			q.sensitivity==1. and q.volume==.72 and q.motion==.65,"recover intact book")
		for key in ["preset","tips","mouse","volume","shake"]:
			check(not q.cfg.has_section_key("view",key),"reject incompatible "+key)
		q.save()
		var fixed:=read(rescue)
		check(q.ok and fixed.ok and book(fixed)==LAST,"archive recovery after restart")
		print("ARCHIVE bad_primary=",primary," restored=",fixed.attempts," best2=",fixed.best[2])
	# Недописанный маркер и резервная копия без последнего раздела.
	var torn:=older.left(older.find(Ops.FOOTER)+3)
	var partial:=newer.trim_prefix(Ops.HEADER+"\n").get_slice("[sortie]",0)
	for main:String in ["",torn]:
		var d:=pair(main,partial)
		var c:=read(d)
		check(not c.ok and not c.notice.is_empty() and c.attempts==0,"no complete source")
		c.save()
		check(not c.ok and same(d,B,partial) and (not d.file_exists(M) if main=="" else same(d,M,torn)),"no overwrites")
	var d:=pair(partial)
	var c:=read(d)
	c.save()
	check(c.ok and read(d).ok and book(read(d))==LAST,"manual salvage of partial backup")

func byte_limits()->void:
	# После пересохранения редактором допустим явный отказ без потери оригиналов.
	var bom:="\uFEFF"+newer
	var box:=pair(bom,older)
	var p:=read(box)
	var accepted:=p.ok and book(p)==LAST
	var fallback:=not p.ok and not p.notice.is_empty() and book(p)==PREV
	p.model=1
	p.save()
	check((accepted and p.ok and book(read(box))==LAST) or (fallback and not p.ok and
		same(box,M,bom) and same(box,B,older)),"BOM handled without silent rollback")
	print("BOM loaded_latest=",accepted," fallback=",fallback," save=",p.ok)
	for extra in [0,1]:
		var text:=newer+";"+"x".repeat(Ops.MAX_BYTES-newer.to_utf8_buffer().size()-2+extra)+"\n"
		var d:=pair(text,older)
		var c:=read(d)
		check(c.ok==(extra==0) and book(c)==(LAST if extra==0 else PREV),"byte limit selection")
		c.model=1
		c.save()
		if extra==0:check(c.ok and same(d,B,text) and book(read(d))==LAST,"inclusive byte limit")
		else:check(not c.ok and not c.notice.is_empty() and same(d,M,text) and same(d,B,older),"oversize protected")
		print("BYTES ",text.to_utf8_buffer().size()," save=",c.ok)

func _initialize()->void:
	if not generations():io_error=true
	if not io_error:
		transfer(false)
		transfer(true)
		catch_up()
		counter_order()
		refused(1)
		refused(1,true)
		refused(2)
		refused(3)
		read_only()
		legacy()
		limits()
		salvage()
		byte_limits()
	print("TF1H checks=",checks," failed=",failed," temporary_dirs=",folders," io_error=",io_error)
	quit(2 if io_error else (1 if failed else 0))

