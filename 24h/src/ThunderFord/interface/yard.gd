extends "res://interface/paint.gd"
## A vehicle in the valley is the title screen. Navigation is kept along the left edge.
const HIT_LABEL:="Попадания"
const KILL_LABEL:="Выведено из боя"
const Flight=preload("res://forces/trajectory.gd")

func _save_notice(x:float,y:float,span:float,right:=false)->void:
	var c:Ops=game.cfg
	if c.ok:return
	var msg:=c.notice if not c.notice.is_empty() else "Не удалось сохранить изменения."
	var w:=minf(span,measure(msg,18,strong)+68.)
	if right:x-=w
	block(x,y,w,51.,Color(BLACK,.94))
	border(Rect2(x,y,w,51.),Color(GOLD,.67))
	var p:=Vector2(x+26.,y+25.)
	draw_polyline(PackedVector2Array([p+Vector2(0,-12),p+Vector2(13,11),p+Vector2(-13,11),p+Vector2(0,-12)]),GOLD,2.,true)
	stroke(p+Vector2(0,-4),p+Vector2(0,3),GOLD,2.5)
	disk(p+Vector2(0,7),1.6,GOLD)
	word(x+51.,y+32.,msg,18,GOLD,strong,0,false,w-65.)

func _tasks(x:float,y:float,cfg:Ops)->void:
	var first:bool=game.sequence<=1 and cfg.attempts==0 and not cfg.cfg.has_section("sortie")
	var accent:=Color("ffd16b") if cfg.colourblind else Color("ff9962")
	word(x,y-15.,"БОЕВАЯ ЗАДАЧА",16,GOLD,head,0,true)
	var victories:bool=cfg.wins[0]>0 or cfg.wins[1]>0 or cfg.wins[2]>0
	if victories:word(x+404.,y-15.,"Победы",15,LIME,strong,2,true)
	else:rule(x+160.,y-21.,140.,Color(BONE,.44))
	word(x+(310. if victories else 432.),y-15.,"W / S   Выбор",15,BONE,strong,2,true,120.)
	for i in Ops.MODES.size():
		var row:=y+i*51.
		var selected:=i==cfg.mission
		var over:=click("task_"+str(i),x-6.,row,447.,49.)
		var cue:=accent if selected else (GOLD if over or i==3 else BONE)
		if selected or over:
			wash(Rect2(x-8.,row,441.,49.),Color(BLACK,.86),Color(INK,.23))
		# Only the current mission gets a solid key and a diamond. Hover never
		# moves the text or obscures the choice that Enter will start.
		if selected:
			block(x-8.,row+4.,4.,41.,accent)
			diamond(Vector2(x+424.,row+25.),5.7,accent)
		rule(x,row+49.,432.,GOLD if over else Color(BONE,.21))
		var key:=Rect2(x+6.,row+11.,32.,27.)
		draw_rect(key,cue if selected else Color(BLACK,.66))
		border(key,Color(cue,1. if over or i==3 else .72),1.5)
		word(key.get_center().x,row+31.,str(i+1),17,INK if selected else cue,numeric,1)
		var tail:=""
		if i==3:tail="Первая тренировка" if first else "Тренировка"
		elif cfg.wins[i]>0:tail="×%d"%cfg.wins[i]
		if i<3 and measure(tail,16,numeric)>126.:
			word(x+55.,row+21.,Ops.MODES[i],18,cue,strong,0,true,349.)
			word(x+404.,row+42.,tail,16,LIME,numeric,2,true,349.)
			continue
		var available:=349.
		if not tail.is_empty():
			available-=word(x+404.,row+31.,tail,16,GOLD if i==3 else LIME,strong if i==3 else numeric,2,true,209. if i==3 else 126.)+14.
		word(x+55.,row+32.,Ops.MODES[i],21,cue if selected or over else BONE,strong,0,true,available)

func _vehicle_strip(r:float)->void:
	# Command rebuilds the simulation on each mission/model selection.
	# Read the actual, untouched starting vehicle, including the range cycle.
	var tank:Flight.Vehicle=game.sim.vehicles[0]
	var v:=tank.type
	var training:=tank.role=="range_player"
	var labels:=["Перезарядка","Скорость ББ" if tank.ammo==0 else "Скорость ОФ","Боезапас" if training else "Боезапас в бою"]
	var values:=[("%.2f с"%tank.reload_time()).replace(".",","),"%d м/с"%roundi(Flight.speed(tank)),
			"Не ограничен" if training else "%d снарядов"%(tank.stock[0]+tank.stock[1])]
	var x:=r-480.
	var y:=height-165.
	var over:=click("change",x,y,480.,105.)
	var tint:=GOLD if over else BONE
	word(x+6.,y+35.,Ops.VEHICLES[v]+"  "+Ops.NAMES[v].to_upper(),32,tint,display,0,true,263.)
	block(x+284.,y+11.,1.5,24.,Color(GOLD,.78))
	word(r-5.,y+31.,Ops.WEIGHT[v].to_upper(),17,tint,head,2,true,174.)
	rule(x,y+44.,480.,GOLD if over else Color(BONE,.51))
	for i in 3:
		var cx:=x+80.+160.*i
		if i>0:block(cx-80.,y+54.,1.,42.,Color(GOLD,.59))
		word(cx,y+67.,labels[i],16,BONE,strong,1,true,150.)
		word(cx,y+95.,values[i],24,tint,head,1,true,151.)
	rule(x,y+105.,480.,Color(BONE,.47))
	tab(x+6.,y+133.,"X","Устройство","examine",192.)
	tab(r-194.,y+133.,"TAB","Другой танк","model",198.)

func yard()->void:
	var cfg:Ops=game.cfg
	var m:=cfg.mission
	var x:=maxf(59.,width*.052)
	var y:=mid.y-405.
	var end:=x+438.
	var r:=width-x
	wash(Rect2(0.,0.,end+300.,height),Color("08100fff"),Color("09131100"))
	wash(Rect2(0.,0.,end+118.,height),Color(.031,.048,.043,.94),Color(.037,.055,.044,0.))
	wash(Rect2(0.,0.,width,181.),Color(.03,.043,.036,.65),Color(.023,.036,.031,0.),true)
	wash(Rect2(0.,height-269.,width,269.),Color(.024,.038,.03,0.),Color(.015,.029,.025,.98),true)
	wash(Rect2(0.,height-195.,width,195.),Color(BLACK,0.),Color(BLACK,.62),true)
	insignia(Vector2(x+17.,y+36.),17.7,FIRE)
	word(x+55.,y+42.,"БРОНЕГРУППА    /    17",16,BONE,numeric,0,true)
	word(x-5.,y+149.,"ГРОМ",92,BONE,display,0,true,407.)
	word(x-4.,y+228.,"ЗА РЕКОЙ",81,BONE,display,0,true,428.)
	_tasks(x,y+289.,cfg)
	for i in 2:word(x,y+524.+25.*i,Ops.BRIEF_TEXT[m][i],18,BONE,f,0,true,437.)
	button(x,y+583.,432.,64.,"drive","НА ПОЛИГОН" if m==3 else "В БОЙ","ENTER",true)
	tab(x,y+687.,"M","Карта и задача","plan",198.)
	tab(x+228.,y+687.,"F1","Управление","help",191.)
	rule(x,y+715.,434.)
	tab(x,y+757.,"","Настройки","settings",113.)
	tab(x+158.,y+757.,"","Журнал","service",112.)
	tab(x+357.,y+757.,"","Выйти","exit",80.)
	word(r,y+50.,"РЕКА ЛУЧА    /    СЕНТЯБРЬ",15,BONE,numeric,2,true)
	word(r,y+77.,Ops.MODE_TYPE[m].to_upper(),16,BONE,head,2,true)
	_save_notice(r,y+99.,710.,true)
	_vehicle_strip(r)
	var center:=(end+r-480.)*.5
	if game.garage_moved<.01:
		word(center,height-66.,"Удерживай ЛКМ для поворота",16,BONE,strong,1,true,305.)
		word(center,height-41.,"Колесо меняет масштаб",16,BONE,f,1,true,305.)
	else:
		tab(center-91.,height-51.,"C","Исходный вид","reset_orbit",190.)

func shade()->void:
	block(0.,0.,width,height,Color(.018,.036,.032,.59))
	wash(Rect2(0.,0.,width*.73,height),Color(.015,.028,.024,.92),Color(.018,.034,.029,0.))

func pause_menu()->void:
	shade()
	var x:=width*.083
	var y:=mid.y-269.
	var data:Dictionary=game.stats
	insignia(Vector2(x+16.,y+14.),17.,FIRE)
	word(x+56.,y+19.,Ops.MODES[game.cfg.mission].to_upper(),16,GOLD,head)
	word(x-3.,y+107.,"ПАУЗА",78,BONE,display,0,false,250.)
	word(x+408.,y+96.,Ops.clock_text(data.clock),23,BONE,numeric,2,true,139.)
	button(x,y+151.,410.,61.,"back","ПРОДОЛЖИТЬ","ESC",true)
	var review:bool=game.cfg.mission==3 and not game.book.outgoing.is_empty()
	button(x,y+226.,410.,48.,"examine","Разобрать попадания" if review else "Машина и попадания","X")
	if review:word(x+441.,y+257.,"Затем выбери вкладку «По целям»",18,BONE,strong,0,true,448.)
	button(x,y+282.,410.,48.,"help","Управление","F1")
	button(x,y+338.,410.,48.,"settings","Настройки")
	_save_notice(x+441.,y+337.,700.)
	button(x,y+394.,410.,48.,"retry","Начать выезд заново")
	button(x,y+450.,410.,48.,"home","К выбору задачи")
	tab(x+4.,y+551.,"","Выйти из игры","exit",178.)
	
func record_card()->void:
	var data:Dictionary=game.stats
	var logbook:Book=game.book
	var s:Dictionary=game.units[0]
	var won:bool=data.result==1
	shade()
	var x:=width*.071
	var y:=mid.y-274.
	var accent:=GOLD if won else FIRE
	insignia(Vector2(x+15.,y+10.),15.,accent)
	word(x+53.,y+15.,Ops.MODES[game.cfg.mission].to_upper(),16,BONE,head)
	word(x-3.,y+109.,"ЗАДАЧА ВЫПОЛНЕНА" if won else "ПОРАЖЕНИЕ",66,BONE,display,0,true,680.)
	word(x,y+153.,data.reason,22,accent,strong,0,true,610.)
	var headings:=["Время","Путь",HIT_LABEL,KILL_LABEL]
	var values:=[Ops.clock_text(data.clock),"%d м"%roundi(logbook.distance),"%d / %d"%[data.hits,data.shots],str(data.kills)]
	var span:=_totals(x,y+239.,headings,values,828.,28)
	rule(x,y+189.,span,Color(BONE,.37))
	rule(x,y+295.,span)
	button(x,y+331.,436.,61.,"retry","ЕЩЁ РАЗ","ENTER",true)
	_save_notice(x+465.,y+336.,690.)
	button(x,y+406.,436.,52.,"examine","Разобрать попадания","X")
	button(x,y+471.,436.,52.,"home","К выбору задачи","ESC")
	var r:=width-75.
	var tail:=height-183.
	word(r,tail,Ops.VEHICLES[s.type]+"   /   "+Ops.NAMES[s.type].to_upper(),27,GOLD,head,2,true)
	word(r,tail+38.,"В строю %d из 4"%[4-s.crew.count(-1)],19,BONE,strong,2,true)
	word(r,tail+72.,s.reason if not s.live else ("Повреждено узлов   %d"%s.faults.size() if not s.faults.is_empty() else "Узлы исправны"),17,SOFT,strong,2,true,406.)

func _totals(x:float,y:float,titles:Array,values:Array,span:float,px:int)->float:
	# Measure both rows. Let the result strip expand before reducing the type.
	var widths:=[0.,0.,0.,0.]
	var labels:=[0.,0.,0.,0.]
	for i in 4:labels[i]=measure(titles[i],17,f)
	labels[2]+=6.+measure("/ выстрелы",17,f)
	var needed:=0.
	var face:=head
	while true:
		needed=0.
		for i in 4:
			widths[i]=maxf(labels[i],measure(values[i],px,face))
			needed+=widths[i]
		if needed+84.<=span or px<=14:break
		if span<width-2.*x:
			span=minf(width-2.*x,needed+84.)
		else:
			px-=1
			if px==18:face=numeric
	var gap:=(span-needed)/3.
	for i in 4:
		if i>0:block(x-gap*.5,y-25.,1.,61.,Color(BONE,.31))
		word(x,y,values[i],px,BONE,face,0,true)
		var tw:=word(x,y+31.,titles[i],17,BONE,f,0,true)
		if i==2:word(x+tw+6.,y+31.,"/ выстрелы",17,BONE,f,0,true)
		x+=widths[i]+gap
	return span

func confirmation()->void:
	block(0.,0.,width,height,Color(.014,.023,.022,.68))
	var x:=mid.x-250.
	var y:=mid.y-109.
	block(x,y,500.,218.,INK)
	rule(x,y,500.,FIRE)
	var prompt:String={"exit":"Закрыть игру?","home":"Вернуться к выбору задачи?","retry":"Начать выезд заново?"}.get(game.prompt,"Продолжить?")
	word(x+31.,y+57.,prompt,27,BONE,head)
	var hint:="Текущий выезд завершится." if game.screen==Mode.BREAK else "При выходе игра попробует сохранить данные."
	var warning:bool=game.prompt=="exit" and not game.cfg.ok
	if warning:hint="Изменения могут быть потеряны. Всё равно выйти?"
	word(x+31.,y+99.,hint,17,GOLD if warning else SOFT,f,0,false,438.)
	zones.clear()
	button(x+31.,y+137.,203.,49.,"yes","Да","ENTER",true)
	button(x+259.,y+137.,207.,49.,"no","Отмена","ESC")

const PREFERENCES:=["Качество графики","Громкость","Чувствительность мыши","Дрожание камеры","Поправка на дальность","Сложность противников","Подсказки","Цвет отметок","Счётчик кадров","Полный экран"]
const EXPLANATIONS:=[
	["На слабой видеокарте начни с лёгкого","режима. Он сокращает количество мелких","деталей вдали и упрощает тени."],
	["Меняет громкость всей игры, включая","двигатель, попадания и окружающий мир."],
	["Меньшее значение даёт более плавное","наведение. При увеличении чувствительность","снижается автоматически."],
	["Меняет отдачу и вибрацию объектива.","На сам полёт снаряда не влияет."],
	["Автоматика учитывает падение снаряда.","Упреждение по движущейся цели берёшь сам.","В бою V меняет режим, Page Up и Page Down","меняют дистанцию вручную."],
	["Влияет на реакцию экипажей соперника.","Изменение вступит в силу в новом выезде."],
	["Краткие подсказки в нижней части экрана.","Скрыть их в бою можно клавишей H."],
	["Обычно союзники отмечены бирюзовым,","а враги рыжим. Альтернативная палитра","использует голубой и жёлтый."],
	["Показывает частоту кадров в правом","верхнем углу. В бою нажми F3."],
	["F11 переключает полноэкранный режим.","Пропорции прицела сохраняются."]]
func _values()->Array:
	var a:Ops=game.cfg
	return [Ops.QUALITY[a.quality],"%d %%"%roundi(a.volume*100.),"× %.1f"%a.sensitivity,"%d %%"%roundi(a.motion*100.),"Авто" if a.auto_zero else "Вручную",Ops.LEVEL_NAMES[a.level],"Да" if a.hints else "Нет","Контрастные" if a.colourblind else "Обычные","Да" if a.show_fps else "Нет","Да" if game.fullscreen else "Нет"]

func _heading(x:float,y:float,title:String)->void:
	insignia(Vector2(x+15.,y+17.),16.,FIRE)
	word(x+52.,y+23.,"ГРОМ ЗА РЕКОЙ",16,SOFT,head)
	word(x-2.,y+91.,title,51,BONE,display)
	
func settings()->void:
	shade()
	var x:=mid.x-575.
	var y:=mid.y-354.
	_heading(x,y,"НАСТРОЙКИ")
	var values:=_values()
	var item:int=game.option
	for i in values.size():
		var py:=y+121.+i*48.
		var active:=false
		for direction in [-1,1]:
			var key:="cfg"+("+" if direction==1 else "-")+str(i)
			active=click(key,(x+531. if direction==1 else x),py,161. if direction==1 else 531.,47.) or active
		if active:item=i
		rule(x,py,692.,Color(BONE,.18))
		if game.option==i or active:
			block(x,py+1.,692.,46.,Color(BONE,.12 if active else .08))
		if game.option==i:block(x,py+3.,4.,42.,GOLD if game.cfg.colourblind else FIRE)
		if active:rule(x+6.,py+46.,686.,GOLD)
		word(x+17.,py+31.,PREFERENCES[i],18,BONE,strong)
		word(x+396.,py+31.,"‹",26,GOLD,head,1)
		word(x+530.,py+31.,values[i],17,GOLD if game.option==i else BONE,strong,1)
		word(x+662.,py+31.,"›",26,GOLD,head,1)
	var bx:=x+741.
	block(bx,y+121.,427.,358.,Color(INK,.85))
	word(bx+24.,y+168.,PREFERENCES[item].to_upper(),20,GOLD,head,0,false,388.)
	paragraph(bx+24.,y+214.,EXPLANATIONS[item],17,25.,BONE,382.)
	if item==7:
		disk(Vector2(bx+30.,y+335.),6.,friend)
		word(bx+49.,y+341.,"Свой",17,friend,strong)
		diamond(Vector2(bx+182.,y+335.),7.,enemy)
		word(bx+205.,y+341.,"Противник",17,enemy,strong)
	word(bx+25.,y+427.,"W / S     Выбрать",17,BONE,numeric)
	word(bx+25.,y+453.,"A / D     Изменить",17,BONE,numeric)
	button(x,y+655.,269.,51.,"back","ГОТОВО","ESC",true)
	_save_notice(x+302.,y+655.,840.)
	
const MOVEMENT:=[
	["W / S","Ехать вперёд или назад"],
	["A / D","Поворачивать корпус"],
	["Пробел","Удерживай для торможения"],
	["Мышь","Направить взгляд и орудие"],
	["C","Удерживай для свободного обзора"],
	["Home","Вернуть взгляд вдоль ствола"]]
const FIRING:=[
	["ЛКМ","Нажми для выстрела, удерживай для серии"],
	["ПКМ / Shift","Нажми, чтобы войти в прицел или выйти"],
	["Колесо","Изменить масштаб или дистанцию камеры"],
	["1 / 2","Бронебойный (ББ) / осколочно-фугасный (ОФ)"],
	["V","Автоматическая поправка на дальность"],
	["PgUp / PgDn","Вручную изменить дальность прицела"]]
const DAMAGE:=[
	["Q","Выпустить дым по направлению башни"],
	["F","Нажми, чтобы потушить пожар"],
	["R","На месте нажми для ремонта, повтори для отмены"]]
const NAVIGATION:=[
	["M","До выезда — план, в бою — карта без паузы"],
	["ЛКМ","Щелчок — путь, перетаскивание — сдвиг"],
	["Ctrl + ЛКМ","Добавить точку пути, всего до четырёх"],
	["Shift + ЛКМ","Отправить ведомого к метке"],
	["ПКМ","Отменить маршрут и приказ"],
	["Колесо / Пробел","Масштаб / вернуться к своему танку"]]
const REVIEW:=[
	["X, затем Z","В бою открыть узлы и сменить проекцию"],
	["Esc → X","Открыть журнал попаданий из боя"],
	["W / S","Выбрать узел или члена экипажа"],
	["A / D","Перейти к более новой или старой записи"],
	["Tab","Сменить вкладку журнала"],
	["G / Z / Пробел","Разрез в 3D / проекция / повтор траектории"]]
const GARAGE:=[
	["1–4 или W / S","Выбрать задачу. Нажми Enter для выезда"],
	["Tab / X","Сменить танк / изучить устройство"],
	["4 → Enter","Начать тренировку на полигоне"]]

func _bindings(x:float,y:float,title:String,rows:Array)->void:
	var line:=word(x,y,title,17,GOLD,head,0,true)
	rule(x+line+16.,y-6.,569.-line,Color(GOLD,.5))
	for i in rows.size():
		var baseline:=y+30.+30.*i
		cap(x+1.,baseline-4.,rows[i][0],GOLD,151.,15)
		word(x+170.,baseline,rows[i][1],17,BONE,f,0,true,415.)

func help_page()->void:
	shade()
	wash(page,Color(BLACK,.14),Color(BLACK,.63))
	var x:=mid.x-612.
	var r:=x+639.
	var y:=mid.y-373.
	_heading(x,y-10.,"УПРАВЛЕНИЕ")
	for entry in [[0.,"H","Подсказки"],[175.,"F3","Частота кадров"],[400.,"F11","Полный экран"]]:
		var k:float=r+entry[0]
		var w:=cap(k,y+60.,entry[1],GOLD,33.,15)
		word(k+w+10.,y+64.,entry[2],16,BONE,strong,0,true,144.)
	_bindings(x,y+120.,"ДВИЖЕНИЕ И ОБЗОР",MOVEMENT)
	_bindings(x,y+341.,"СТРЕЛЬБА",FIRING)
	_bindings(x,y+562.,"ДЫМ, ПОЖАР И РЕМОНТ",DAMAGE)
	_bindings(r,y+120.,"КАРТА",NAVIGATION)
	_bindings(r,y+341.,"РАЗБОР ПОПАДАНИЙ",REVIEW)
	_bindings(r,y+562.,"ГАРАЖ",GARAGE)
	rule(x,y+672.,1224.,Color(BONE,.34))
	button(x,y+691.,265.,51.,"back","НАЗАД","ESC",true)
	word(x+309.,y+708.,"Подвижное кольцо показывает точку попадания. По движущейся цели стреляй с упреждением.",17,BONE,strong,0,true,915.)
	word(x+309.,y+736.,"После попадания нажми Esc, затем X и открой вкладку «По целям».",17,GOLD,strong,0,true,915.)

func career()->void:
	shade()
	var x:=mid.x-588.
	var y:=mid.y-314.
	var c:Ops=game.cfg
	_heading(x,y,"ЖУРНАЛ ВЫЕЗДОВ")
	word(x,y+137.,"Обе машины   ·   Полигон не учитывается   ·   Время в минутах и секундах",18,GOLD,strong)
	rule(x,y+166.,1176.)
	var keys:=["Завершено выездов","Время в бою",HIT_LABEL,KILL_LABEL]
	var nums:=[str(c.attempts),Ops.clock_text(c.elapsed),"%d / %d"%[c.hits,c.rounds],str(c.targets)]
	_totals(x,y+220.,keys,nums,1176.,34)
	rule(x,y+275.,1176.)
	var xx:=x+730.
	word(x,y+331.,"ЗАДАЧА",17,GOLD,head)
	word(xx,y+331.,"ПОБЕДЫ",17,GOLD,head,2)
	word(x+1176.,y+331.,"ЛУЧШЕЕ ВРЕМЯ",17,GOLD,head,2)
	for i in 3:
		var at:=y+352.+i*57.
		rule(x,at,1176.)
		word(x,at+35.,Ops.MODES[i],21,BONE,strong)
		word(xx,at+35.,str(c.wins[i]),21,BONE,numeric,2,true,330.)
		word(x+1176.,at+35.,Ops.seconds_text(c.best[i]) if c.best[i]>0 else "—",21,BONE,numeric,2,true,380.)
	rule(x,y+523.,1176.)
	button(x,y+573.,276.,55.,"back","НАЗАД","ESC",true)
	if c.ok:
		word(x+1176.,y+592.,"Один снаряд даёт не больше одного попадания. Машины считаются отдельно.",17,SOFT,f,2,true,850.)
		word(x+1176.,y+619.,"Рекорд — время самой быстрой победы. Прочерк означает, что рекорда ещё нет.",17,SOFT,f,2,true,850.)
	else:_save_notice(x+1176.,y+575.,850.,true)
