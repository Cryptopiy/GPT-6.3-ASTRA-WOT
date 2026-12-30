extends Control
## Immediate-mode instruments. Mouse hit areas use the same virtual canvas as the art.
const Field=preload("res://sim/field.gd")
const Tank=preload("res://sim/unit.gd")
const Mission=preload("res://sim/mission.gd")
const Systems=preload("res://sim/systems.gd")
const Gun=preload("res://sim/gunnery.gd")
const MAP=preload("res://art/map.png")
const INK:=Color("101514")
const BRASS:=Color("e6b765")
const WHITE:=Color("f2f1e8")
const PAPER:=Color("d7d8cc")
const MUTED:=Color("a7aea8")
const ALLY:=Color("7bc9de")
const ENEMY:=Color("f18a67")
const OK:=Color("a4cb8b")
const FOG:=Color(.041,.066,.067,.81)
const DARK:=Color(.016,.023,.023,.87)
const SHADOW:=Color(.016,.019,.017,.78)
var manager
var face:Font
var bold:Font
var caps:Font
var digits:Font
var tall:Font
var canvas:=Vector2(1440,810)
var factor:=1.0
var buttons:Array[Dictionary]=[]
var hovered:=""
var cursor:=Vector2(-1,-1)
var w:=1440.
var h:=810.
var mid:=Vector2(720,405)
var vtime:=0.0

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	face=_font(["Segoe UI","Arial"],450)
	bold=_font(["Segoe UI","Arial"],650)
	caps=_font(["Bahnschrift","Segoe UI","Arial"],660)
	digits=_font(["Consolas","Lucida Console"],600)
	var display:=FontVariation.new()
	display.base_font=_font(["Bahnschrift","Arial","Segoe UI"],760)
	display.variation_transform=Transform2D(Vector2(.838,0),Vector2(0,1.),Vector2.ZERO)
	display.spacing_glyph=1
	tall=display

func _font(names:Array,weight:int)->SystemFont:
	var family:=SystemFont.new()
	family.font_names=PackedStringArray(names)
	family.font_weight=weight
	family.allow_system_fallback=true
	family.antialiasing=TextServer.FONT_ANTIALIASING_GRAY
	return family

func reset()->void:
	buttons.clear()
	hovered=""
	cursor=Vector2(-1,-1)
	mouse_default_cursor_shape=Control.CURSOR_ARROW
	queue_redraw()

func point_at(p:Vector2)->String:
	cursor=p/factor
	hovered=""
	var nearest:=INF
	for b in buttons:
		if b.box.has_point(cursor):
			var dist:=cursor.distance_squared_to(b.box.get_center())
			if dist<nearest:
				hovered=b.action
				nearest=dist
	return hovered

func button(box:Rect2,action:String)->bool:
	buttons.append({"box":box,"action":action})
	return hovered==action

func rect(x:float,y:float,ww:float,hh:float,c:Color)->void:
	draw_rect(Rect2(x,y,ww,hh),c)
func line(a:Vector2,b:Vector2,c:Color,weight:=1.)->void:
	draw_line(a,b,c,weight,true)
func rim(box:Rect2,c:Color,weight:=1.)->void:
	draw_rect(box,c,false,weight,true)
func fade(x:float,y:float,ww:float,hh:float,a:Color,b:Color,vertical:=false)->void:
	var pts:=PackedVector2Array([Vector2(x,y),Vector2(x+ww,y),Vector2(x+ww,y+hh),Vector2(x,y+hh)])
	draw_polygon(pts,PackedColorArray([a,a,b,b] if vertical else [a,b,b,a]))
func txt(p:Vector2,s:String,sz:int,c:Color=WHITE,f:Font=null,align:=0,outline:=false)->void:
	var font:Font=f if f!=null else face
	if align!=0:
		var wd:=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
		p.x-=wd*(.5 if align==1 else 1.)
	p=p.round()
	if outline:draw_string_outline(font,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,3,SHADOW)
	draw_string(font,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,c)
func ct(x:float,y:float,s:String,sz:int,c:Color=WHITE,f:Font=null,stroke:=false)->void:
	txt(Vector2(x,y),s,sz,c,f,1,stroke)
func keycap(p:Vector2,text:String,wd:=35.,dark:=false)->void:
	var color:=Color(.18,.14,.094,.867) if dark else Color(.951,.948,.88,.792)
	var r:=Rect2(p.x-wd*.5,p.y-12,wd,23)
	rim(r,Color(color,.57))
	ct(p.x,p.y+4,text,13,color,caps)
func diamond(p:Vector2,r:float,color:Color,fill:=false)->void:
	var q:=PackedVector2Array([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r,p+Vector2.UP*r])
	if fill:draw_colored_polygon(q.slice(0,4),color)
	else:draw_polyline(q,color,1.8,true)
func _logo(p:Vector2,k:float)->void:
	for side in [-1,1]:
		var v:=Vector2(side*k,k)
		var q:=PackedVector2Array()
		for x in [Vector2(0,1),Vector2(.95,-.31),Vector2(.95,-.91),Vector2(.55,-.47),Vector2(.55,-.16),Vector2(0,.514)]:
			q.append(p+x*v)
		draw_colored_polygon(q,BRASS)
	diamond(p+Vector2.UP*.317*k,.313*k,BRASS,true)
func rule(y:float,x:float,length:float)->void:
	rect(x,y,length,1,Color(1,1,.92,.224))
func action_box(x:float,y:float,ww:float,hh:float,action:String,text:String,primary:=false,shortcut:="")->void:
	var bound:=Rect2(x,y,ww,hh)
	var over:=button(bound,action)
	if primary:
		draw_rect(bound,Color("ffda8e") if over else BRASS)
		rect(x,y,ww,2,Color(1,.928,.71,.61))
	else:
		draw_rect(bound,Color(.761,.759,.621,.21) if over else Color(.45,.52,.5,.139))
		rim(bound,Color(BRASS,.67) if over else Color(.739,.767,.706,.214))
	var color:=INK if primary else WHITE
	txt(Vector2(x+21,y+hh*.5+7),text,23 if primary else 19,color,caps)
	if not shortcut.is_empty():
		keycap(Vector2(x+ww-54,y+hh*.5+1),shortcut,65.,primary)
	elif over:
		line(Vector2(x+ww-33,y+hh*.5),Vector2(x+ww-17,y+hh*.5),color,2)
		line(Vector2(x+ww-23,y+hh*.5-6),Vector2(x+ww-17,y+hh*.5),color,2)
func _text_button(x:float,y:float,text:String,id:String,span:float)->void:
	var over:=button(Rect2(x-7,y-23,span,34),id)
	txt(Vector2(x,y),text,17,BRASS if over else PAPER,bold)
	if over:rect(x,y+6,span-19,1,BRASS)

func _draw()->void:
	if not manager or not manager.active:return
	factor=minf(size.x/1280.,size.y/810.)
	if factor<=.01:return
	canvas=size/factor
	w=canvas.x
	h=canvas.y
	mid=canvas*.5
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*factor)
	buttons.clear()
	vtime=manager.wall_time
	match manager.page:
		0:_home()
		1:_instruments(manager.active,manager.sight)
		2:_pause()
		3:_results()
		4:_options()
		5:_help()
		6:_inspect()
	if manager.show_performance:
		rect(w-105,5,98,25,Color(INK,.82))
		ct(w-56,23,str(Engine.get_frames_per_second())+" FPS",15,OK,digits)

func _home()->void:
	var k:int=manager.selection
	var x:=w*.055
	var grow:=h*.5-405
	var width:=405.
	var r:=x+width
	fade(0,0,w,h,Color(.02,.026,.024,.38),Color(.0,.0,.0,.0),true)
	fade(0,0,r+22,h,Color(.024,.039,.039,.998),Color(.025,.042,.039,.835))
	fade(r+22,0,w*.274,h,Color(.025,.042,.039,.835),Color(.027,.04,.04,0))
	fade(0,h-268,w,268,Color(.02,.031,.028,0),Color(.018,.028,.025,.9),true)
	_logo(Vector2(x+20,65+grow),20.)
	txt(Vector2(x+55,69+grow),"ДОЛИНА    /    960 × 960 М",16,Color("d4c295"),caps)
	txt(Vector2(x-4,164+grow),"СТАЛЬНОЙ",78,WHITE,tall)
	txt(Vector2(x-4,247+grow),"РУБЕЖ",94,WHITE,tall)
	var start:=grow+285
	txt(Vector2(x,start),"ВЫБЕРИ БОЙ",15,MUTED,caps)
	rule(start-6,x+127,width-127)
	var modes:=["Захват точки","Удержать рубеж","Полигон","Марш-бросок"]
	for i in 4:
		var y:=start+15+i*51
		var active:bool=i==k
		var over:=button(Rect2(x,y,width,50),"mission"+str(i))
		if active or over:
			fade(x,y,width,50,Color(.806,.728,.512,.237 if active else .107),Color(.606,.588,.445,.072 if active else .032))
			rect(x,y,3.,50.,BRASS if active else Color(.717,.732,.68,.781))
		var col:=BRASS if active else (WHITE if over else PAPER)
		txt(Vector2(x+16,y+32),"0"+str(i+1),17,BRASS if active else MUTED,digits)
		txt(Vector2(x+63,y+33),modes[i],22,col,bold)
		if manager.level_best[i]>0:ct(r-27,y+32,"×"+str(manager.level_best[i]),15,OK,digits)
		elif active:diamond(Vector2(r-24,y+25),5,BRASS,true)
	var lines:=[["Выбей противника с точки. Удерживай","её 13 секунд, пока рядом нет врагов."],["Отрази две волны. Если враги займут","рубеж, вернись в круг и останови захват."],["Найди пять мишеней. Здесь можно","освоить оптику без ответного огня."],["Займи три рубежа по порядку. На каждом","тебя ждут противник и новые припасы."]]
	for j in 2:txt(Vector2(x,start+246+j*24),lines[k][j],17,PAPER,face)
	var y:=start+301
	action_box(x,y,width,62,"deploy","В БОЙ" if k!=2 else "НА ПОЛИГОН",true,"ENTER")
	rule(y+91,x,width)
	_text_button(x,y+134,"Управление","help",130)
	_text_button(x+161,y+134,"Настройки","settings",115)
	_text_button(r-58,y+134,"Выход","quit",74)
	var s:=w-x*.845
	_region(s,48+grow*.42)
	var v:int=manager.vehicle
	var player=manager.active.player
	var over:=button(Rect2(s-177,h-147,207,129),"garage")
	if over:fade(s-370,h-146,407.,128.,Color(INK,.0),Color(INK,.5))
	txt(Vector2(s,h-111),Tank.GARAGE_NAMES[v],27,WHITE,caps,2,true)
	txt(Vector2(s,h-86),Tank.GARAGE_ROLES[v],14,BRASS,caps,2,true)
	var stats:="Экипаж 4   /   %d км/ч   /   %.1f с перезарядка"%[roundi(player.drive.max_forward*3.6),player.drive.reload_time]
	txt(Vector2(s,h-62),stats,15,WHITE,face,2,true)
	rect(s+14,h-136,3,79,BRASS)
	keycap(Vector2(s-145,h-33),"TAB",42.)
	txt(Vector2(s,h-28),"Сменить танк",16,BRASS if over else PAPER,bold,2,true)

	keycap(Vector2(s-353,h-33),"X",33.)
	_text_button(s-325,h-28,"Схема танка","inspect",134)

func _region(end_x:float,y:float)->void:
	var index:int=manager.district
	var x:=end_x-463.
	rect(x,y,463.,149.,Color(INK,.91))
	var area:=Rect2(x+10,y+10.,129.,129.)
	_paper(area,Vector2.ZERO,1000.)
	rim(area,Color(PAPER,.43))
	for j in Field.Valley.PLACES.size():
		var p:Vector2=area.get_center()+Field.Valley.PLACES[j]*.129
		var current:bool=index==j
		diamond(p,6.7 if current else 4.3,INK,true)
		diamond(p,5. if current else 2.54,BRASS if current else PAPER,true)
		if current:draw_arc(p,10.,0.,TAU,36,BRASS,1.5,true)
	var text_x:=x+158.
	txt(Vector2(text_x,y+29.),"РАЙОН  /  0%d   ИЗ   05"%(index+1),14,BRASS,caps)
	txt(Vector2(text_x-1.,y+65.),Field.Valley.NAMES[index].to_upper(),29,WHITE,tall)
	txt(Vector2(text_x,y+90.),Field.Valley.DESC[index],14,PAPER,face)
	for j in 2:
		var box:=Rect2(text_x+j*142.,y+104.,132.,32.)
		var on:=button(box,"prevarea" if j==0 else "nextarea")
		draw_rect(box,Color(BRASS,.19) if on else Color(WHITE,.075))
		if on:rim(box,Color(BRASS,.6))
		ct(box.get_center().x,y+125.,["Q    Назад","E    Дальше"][j],15,BRASS if on else PAPER,bold)
	if manager.selection==Mission.Mode.COLUMN:
		var order:=[]
		for j in Mission.ROUTES[index]:order.append(Field.Valley.NAMES[j])
		rect(x,y+150.,463.,35.,Color(INK,.85))
		ct(x+231.,y+173.,"   →   ".join(order),14,BRASS,bold)

func _shade()->void:
	rect(0,0,w,h,Color(.014,.024,.025,.53))
	fade(0,0,w*.7,h,Color(.018,.028,.028,.96),Color(.024,.038,.034,.0))
func _pause()->void:
	_shade()
	var x:=w*.088
	var y:=mid.y-250
	_logo(Vector2(x+18,y-17),18.)
	txt(Vector2(x+56,y-12),"БОЙ ПРИОСТАНОВЛЕН",15,BRASS,caps)
	txt(Vector2(x-2,y+76),"ПАУЗА",72,WHITE,tall)
	action_box(x,y+122,386,58,"resume","ПРОДОЛЖИТЬ",true,"ESC")
	action_box(x,y+194,386,49,"inspect","Схема танка",false,"X")
	action_box(x,y+251,386,49,"restart","Начать заново")
	action_box(x,y+308,386,49,"help","Управление")
	action_box(x,y+365,386,49,"settings","Настройки")
	action_box(x,y+422,386,49,"home","В главное меню")
	_text_button(x,y+520,"Выйти из игры","quit",161)

func _results()->void:
	_shade()
	var game=manager.active
	var x:=w*.084
	var y:=mid.y-223
	var won:bool=game.state==1
	var c:=BRASS if won else ENEMY
	txt(Vector2(x,y),Mission.LABELS[game.mode].to_upper()+"   /   "+game.area_name().to_upper(),17,c,caps)
	txt(Vector2(x-3,y+91),"ПОБЕДА" if won else "ПОРАЖЕНИЕ",71,WHITE,tall)
	txt(Vector2(x,y+137),game.reason,22,PAPER,face)
	var crew:Systems=game.player.gear
	var rs:=w-76.
	var row:=h-161.
	txt(Vector2(rs,row),Tank.GARAGE_NAMES[game.player.body_type],21,BRASS,caps,2,true)
	txt(Vector2(rs,row+30),"В строю  %d из 4    •    Ремонтов  %d"%[crew.count(),crew.fixes],16,WHITE,bold,2,true)
	txt(Vector2(rs,row+56),"Пожаров потушено  %d    •    Путь  %d м"%[crew.extinguished,roundi(game.player.distance_driven)],16,PAPER,bold,2,true)
	keycap(Vector2(rs-190,row+96),"X",32.)
	_text_button(rs-158,row+101,"Разбор попаданий","inspect",170)
	if not won and game.last_hurt.has("report"):_damage_report(game.last_hurt.report,1.,true)
	rule(y+170,x,516)
	var numbers:=[str(game.kills),str(game.hits)+" / "+str(game.shots),str(game.breaches),clock_str(game.clock)]
	var descriptions:=["Выведено","Попадания","Пробития","Время"]
	for i in 4:
		txt(Vector2(x+i*135.,y+221),numbers[i],29,WHITE,caps)
		txt(Vector2(x+i*135.,y+249),descriptions[i],16,MUTED)
	rule(y+279,x,516)
	if manager.has_reserve():
		action_box(x,y+304,421,58,"reserve","РЕЗЕРВ   /   ЭТАП %d"%(game.stage+1),true,"ENTER")
		action_box(x,y+376,421,49,"restart","Весь маршрут заново")
		action_box(x,y+434,421,49,"home","Выбор боя",false,"ESC")
	else:
		action_box(x,y+322,396,58,"restart","ЕЩЁ РАЗ",true,"ENTER")
		action_box(x,y+397,396,50,"home","Выбор боя",false, "ESC")

func _options()->void:
	_shade()
	var x:=w*.089
	var y:=mid.y-277
	txt(Vector2(x,y),"НАСТРОЙКИ",54,WHITE,tall)
	var list:=[["Сложность",["Спокойная","Обычная","Высокая"][manager.level],"prevlevel","nextlevel"],["Скорость мыши","%.1f"%manager.sensitivity,"lowersense","raisesense"],["Детализация","Высокая" if manager.pretty else "Средняя","quality","quality"],["Окно игры","Весь экран" if DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN else "В окне","fullscreen","fullscreen"],["Подсказки","Вкл." if manager.show_hints else "Выкл.","hints","hints"],["Частота кадров","Показать" if manager.show_performance else "Скрыть","performance","performance"]]
	for i in list.size():
		var row:Array=list[i]
		var sy:=y+44+i*60
		rule(sy,x,558)
		txt(Vector2(x,sy+38),row[0],20,PAPER,bold)
		ct(x+427,sy+38,row[1],19,BRASS,bold)
		for j in 2:
			var px:=x+320+j*213
			var hover:=button(Rect2(px-23,sy+5,46,49),row[2+j])
			if hover:rect(px-21,sy+9,42,42,Color(1,1,1,.098))
			var d:=1 if j==1 else -1
			draw_polyline(PackedVector2Array([Vector2(px-4*d,sy+22),Vector2(px+4*d,sy+30),Vector2(px-4*d,sy+38)]),WHITE,2,true)
	txt(Vector2(x,y+440),"Изменение сложности применяется со следующего боя.",16,MUTED)
	action_box(x,y+508,327,54,"back","НАЗАД",true,"ESC")

func _help()->void:
	_shade()
	var x:=w*.092
	var y:=mid.y-295
	txt(Vector2(x,y),"УПРАВЛЕНИЕ",49,WHITE,tall)
	var controls:=[["W  S","Вперёд и назад"],["A  D","Поворот корпуса"],["ПРОБЕЛ","Тормоз"],["МЫШЬ","Обзор и поворот башни"],["ЛКМ","Выстрел"],["ПКМ / SHIFT","Оптика"],["КОЛЕСО","Зум или дистанция камеры"],["1   /   2","Бронебойный / фугасный"],["Q","Дымовая завеса"],["F","Потушить пожар"],["E","Начать ремонт или прервать"],["X   /   Z","Схема танка / вид сбоку"],["C","Удерживать для свободного обзора"],["M / ESC","Карта / пауза"]]
	for i in controls.size():
		var sy:=y+27+i*35
		rule(sy,x,542)
		keycap(Vector2(x+63,sy+18),controls[i][0],126)
		txt(Vector2(x+150,sy+24),controls[i][1],17,WHITE,face)
	var px:=x+603
	var panel_y:=y+49
	rect(px-25,panel_y-22,423,485,Color(FOG,.82))
	txt(Vector2(px,panel_y+15),"БОЕПРИПАСЫ",17,BRASS,caps)
	var tips:=["ББ пробивает броню и поражает то,","что находится на пути снаряда.","ОФ разрушает укрытия и может сбить","гусеницу взрывом рядом с машиной.","","Дождись зелёного кольца прицела.","","ЭКИПАЖ И РЕМОНТ","Без механика танк встаёт, без наводчика","орудие молчит. Командир или заряжающий","займёт освободившееся место.","В одиночку продолжить бой нельзя.","","Ремонт идёт на стоянке. Клавиша E","включает тормоз и ускоряет работу.","","H   подсказки       F11   полный экран"]
	for i in tips.size():txt(Vector2(px,panel_y+46+i*24),tips[i],16,BRASS if i==7 else PAPER,caps if i==7 else face)
	txt(Vector2(px-22,y+551),"На карте ЛКМ строит путь, ПКМ стирает.",16,PAPER,face)
	txt(Vector2(px-22,y+579),"Shift + ЛКМ отправляет туда союзника.",16,PAPER,face)
	action_box(x,y+555,327,54,"back","НАЗАД",true,"ESC")

func clock_str(t:float)->String:
	return "%02d:%02d"%[int(t)/60,int(t)%60]


func _instruments(game,sight)->void:
	if manager.show_map:
		_chart(game,sight,true)
		return
	if sight.zoom>0:_lens()
	fade(0,0,w,154,Color(.012,.02,.02,.67),Color(.012,.02,.02,0),true)
	fade(0,h-205,w,205,Color(.012,.017,.018,0),Color(.012,.017,.018,.755),true)
	_bearing(sight.yaw)
	_goal(game)
	_world_marks(game,sight)
	_route_mark(game,sight)
	_reticle(game,sight)
	_condition(game,sight)
	_chart(game,sight,false)
	if not game.last_hurt.is_empty():
		var ago:float=game.clock-game.last_hurt.time
		if ago<2.1:
			var dir:Vector3=game.last_hurt.from-game.player.position
			var spin:float=sight.yaw-Gun.heading(dir)-PI/2
			var alpha:=1.-smoothstep(.15,2.1,ago)
			var col:=Color(ENEMY if game.last_hurt.critical else WHITE,alpha*.94)
			draw_arc(mid,151.,spin-.19,spin+.19,22,col,4.,true)
			if ago<.37 and game.last_hurt.critical:
				rect(0,0,w,h,Color(.73,.07,.015,.15*(1.-ago/.37)))
	if manager.note_t>0:
		var alpha:=minf(1.,manager.note_t*3.65)
		var sy:=mid.y+110.
		var color:=Color(manager.rec_color,alpha)
		var width:=maxf(80,bold.get_string_size(manager.status,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x*.5+10)
		fade(mid.x-width-60,sy-24,60,35,Color(INK,0),Color(INK,.67*alpha))
		rect(mid.x-width,sy-24,width*2,35,Color(INK,.67*alpha))
		fade(mid.x+width,sy-24,60,35,Color(INK,.67*alpha),Color(INK,0))
		ct(mid.x,sy+1,manager.status,20,color,bold)
	if manager.show_hints and sight.zoom==0:
		if game.mode==Mission.Mode.COLUMN and game.clock<12.:
			ct(mid.x,h-29,"M   маршрут     •     Shift + ЛКМ на карте   приказ союзнику     •     X   схема",15,WHITE,bold,true)
		elif game.mode==Mission.Mode.RANGE and game.clock<13.:
			ct(mid.x,h-29,"2   фугас    •    Попробуй снести столб у дороги.     1   бронебойный     R   заново",15,WHITE,bold,true)
		elif game.clock<11.:
			ct(mid.x,h-29,"WASD   ход      •      ПКМ   оптика      •      ЛКМ   огонь      •      F1   управление",16,WHITE,bold,true)
		elif game.mode==Mission.Mode.RANGE:
			ct(mid.x,h-29,"Дождись зелёного кольца.     1 / 2   снаряды     R   заново",15,WHITE,bold,true)
		elif game.inside:
			ct(mid.x,h-29,"Враг на точке" if game.enemy_inside else "Ты на точке",18,ENEMY if game.enemy_inside else OK,bold,true)
		else:
			ct(mid.x,h-29,"X   экипаж      •      E   ремонт      •      F   потушить пожар      •      H   подсказки",15,WHITE,bold,true)

func _route_mark(game,sight)->void:
	var at:=Field.flat(game.player.position)
	var limit:=Field.EDGE-maxf(absf(at.x),absf(at.y))
	if limit<24.:
		ct(mid.x,154.,"Граница района   ·   %d м"%maxi(0,roundi(limit)),16,BRASS,bold,true)
	if not game.own_marker.is_finite() or sight.zoom>0:return
	var delta:Vector2=game.own_marker-at
	var angle:=angle_difference(atan2(-delta.x,-delta.y),sight.yaw)
	var dir:=clampf(angle/.81,-1.,1.)
	var pin:=Vector2(mid.x+dir*(mid.x-130.),h*.315)
	if absf(dir)<.24:pin.y=mid.y-134.
	diamond(pin,9.,Color(INK,.89),true)
	diamond(pin,8.,PATH_INK)
	ct(pin.x,pin.y+26.,"%d м"%roundi(delta.length()),15,PATH_INK,bold,true)

func _bearing(angle:float)->void:
	var bearing:=fposmod(rad_to_deg(-angle),360.)
	var x:=mid.x
	var names:=["С","СВ","В","ЮВ","Ю","ЮЗ","З","СЗ"]
	for i in range(-8,9):
		var heading:=int(floor(bearing/5)+i)*5
		var delta:=float(heading)-bearing
		var px:=x+delta*6.82
		var fadeout:=1.-smoothstep(26.,40.,absf(delta))
		var c:=Color(WHITE,fadeout*.84)
		var n:=posmod(heading,360)
		rect(px,29,1,10 if n%15==0 else 5,c)
		if n%15==0:
			var title:String=names[n/45] if n%45==0 else str(n)
			ct(px,23,title,15 if n%45==0 else 12,Color(BRASS,fadeout) if n%45==0 else c,caps,false)
	draw_colored_polygon(PackedVector2Array([Vector2(x,35),Vector2(x-5,44),Vector2(x+5,44)]),BRASS)
	ct(x,63,"%03d°"%posmod(roundi(bearing),360),15,WHITE,digits,true)

func _goal(game)->void:
	var range_mode:bool=game.mode==Mission.Mode.RANGE
	var guard:bool=game.mode==Mission.Mode.GUARD
	var elapsed:float=game.clock
	var ink:=ENEMY if game.enemy_inside else BRASS
	var p:=Vector2(47,49)
	diamond(p,20,SHADOW,true)
	diamond(p,20,ink)
	ct(p.x,p.y+6,game.flag() if not range_mode else "П",17,ink,caps)
	var heading:String=Mission.LABELS[game.mode].to_upper()
	if game.mode==Mission.Mode.COLUMN:heading="%d/3   %s"%[game.stage+1,game.area_name().to_upper()]
	txt(Vector2(82,46),heading,19,WHITE,caps,0,true)
	var answer:=""
	if range_mode:answer="Мишени   %d / %d"%[game.kills,game.target_count()]
	elif guard:answer="Волна  %d / 2      Врагов   %d"%[game.stage+1,game.enemy_count()]
	elif game.inside:answer="Оспаривается" if game.enemy_inside else "Захват   "+str(roundi(100*game.progress))+"%"
	else:answer="%d м до точки      Врагов   %d"%[roundi(Field.flat(game.player.position).distance_to(game.main_goal)),game.enemy_count()]
	txt(Vector2(83,70),answer,16,Color("f5d796") if not game.enemy_inside else ENEMY,bold,0,true)
	if range_mode or game.progress>0 or (game.inside and not guard):
		rect(83,81,208,4,SHADOW)
		rect(83,81,208*clampf(game.progress,0,1),4,ENEMY if guard else BRASS)
	elif guard and game.enemy_inside:
		txt(Vector2(83,93),"Враг на точке",15,ENEMY,bold,0,true)
	txt(Vector2(w-30,48),clock_str(maxf(0,145-elapsed) if guard else elapsed),22,WHITE,digits,2,true)
	if manager.show_hints:txt(Vector2(w-30,72),"ESC   пауза",14,PAPER,bold,2,true)

func _world_marks(game,sight)->void:
	var cam:Camera3D=manager.camera
	var p:Vector3=game.player.position
	for t in game.units:
		if t.id==0 or not t.live():continue
		var friend:bool=t.team==0
		if not friend and t.reveal<=0:continue
		if cam.is_position_behind(t.pivot):continue
		var distance:float=p.distance_to(t.position)
		if not friend and not game._visible(game.player.bore.origin,t.bore.origin):continue
		var on_screen:=cam.unproject_position(t.position+Vector3.UP*3.1)/factor
		var x:=on_screen.x
		var y:=on_screen.y-13
		if x<14 or x>w-14 or y<82 or y>h-75:continue
		var focus:bool=sight.target==t.id or on_screen.distance_to(mid)<95
		var col:=ALLY if friend else (MUTED if t.withdrawing else ENEMY)
		if sight.zoom>0 and not focus:continue
		if sight.zoom==0:
			y=minf(y,cam.unproject_position(t.pivot).y/factor-27)
			var dog:=PackedVector2Array([Vector2(x-7,y-6),Vector2(x,y),Vector2(x+7,y-6)])
			draw_polyline(dog,SHADOW,5.,true)
			draw_polyline(dog,col,2.4,true)
		else:y-=9
		if sight.zoom==0 and (friend or (focus and sight.target!=t.id)):
			ct(x,y-14,t.commander if friend else str(roundi(distance))+" м",14,col,bold,true)
	if game.mode==Mission.Mode.RANGE or sight.zoom>0 or game.inside:return
	var goal:Vector3=game.field.sit(game.main_goal)
	var screen:=cam.unproject_position(goal+Vector3.UP*10)/factor
	var diff:=angle_difference(Gun.heading(goal-p),sight.yaw)
	if cam.is_position_behind(goal) or screen.x<45 or screen.x>w-45:
		var side:=1 if diff>0 else -1
		screen=Vector2(w-56 if side==1 else 56,mid.y-40)
		var edge:=screen+Vector2(side*24,0)
		draw_polyline(PackedVector2Array([edge+Vector2(-side*5,-6),edge,edge+Vector2(-side*5,6)]),BRASS,2.2,true)
	else:
		screen.y=clampf(screen.y-10,112.,h*.50)
		if absf(screen.x-mid.x)<110:screen.y=minf(screen.y,h*.375-118.)
	diamond(screen,17,Color(INK,.7),true)
	diamond(screen,17,BRASS)
	ct(screen.x,screen.y+6,game.flag(),15,BRASS,caps)

var glass:GradientTexture2D
var lens_width:=0.
func _lens()->void:
	var r:=h*.53
	var side:=maxf(w,h)
	if glass==null:
		var shade:=Gradient.new()
		shade.offsets=PackedFloat32Array([0.,.68,.82,.90,.95,.982,1.])
		var shades:=PackedColorArray()
		for strength in [.0,.0,.096,.24,.46,.72,.956]:
			shades.append(Color(.011,.016,.016,strength))
		shade.colors=shades
		glass=GradientTexture2D.new()
		glass.width=768
		glass.height=768
		glass.gradient=shade
		glass.fill=GradientTexture2D.FILL_RADIAL
		glass.fill_from=Vector2(.5,.5)
	if absf(lens_width-r/side)>.0001:
		lens_width=r/side
		glass.fill_to=Vector2(.5+lens_width,.5)
	draw_texture_rect(glass,Rect2(mid-Vector2.ONE*side*.5,Vector2.ONE*side),false,Color.WHITE)
	draw_arc(mid,r*.923,0,TAU,144,Color(INK,.58),1.,true)
	draw_arc(mid,r*.973,0,TAU,144,Color(PAPER,.117),1.,true)

func _reticle(game,sight)->void:
	var cam:Camera3D=manager.camera
	if sight.free_look:
		ct(mid.x,91,"СВОБОДНЫЙ ОБЗОР",14,PAPER,caps,true)
		return
	var center:Vector2=cam.unproject_position(sight.aim_point)/factor
	var correction:=cam.unproject_position(sight.true_point)/factor
	var d=game.player.drive
	var clear:bool=d.ready() and not sight.hit_wall
	var zi:int=sight.zoom
	var ink:=Color(.061,.047,.038,.93) if zi else WHITE
	var contrast:=Color(.97,.973,.87,.52) if zi else SHADOW
	var width:=1.3 if zi else 1.6
	for a in 4:
		var v:=Vector2.UP.rotated(a*PI/2)
		var start:=center+v*10.2
		var end:=center+v*(24 if zi==0 else (138 if a%2 else 33))
		line(start,end,contrast,width+1.8)
		line(start,end,ink,width)
	if zi:
		for side in [-1,1]:
			for j in range(1,9):
				var p:=center+Vector2(15*j*side,0.)
				var l:=Vector2(0.,4 if j%2 else 7)
				line(p-l,p+l,contrast,2.4)
				line(p-l,p+l,ink,1.2)
		for k in range(4,10):
			var p:=center+Vector2(0.,k*10.)
			line(p-Vector2(4.,0),p+Vector2(4.,0),contrast,2.6)
			line(p-Vector2(4.,0),p+Vector2(4.,0),ink,1.15)
		ct(mid.x,h-120,"×3.6" if zi==1 else "×7.5",17,PAPER,digits,true)
	draw_circle(center,2.55,contrast)
	draw_circle(center,1.39,ink)
	var visible_gun:=not cam.is_position_behind(sight.true_point) and correction.distance_to(center)<263
	var aligned:=visible_gun and correction.distance_to(center)<10.5
	var color:=ENEMY if sight.hit_wall else (OK if aligned and clear else WHITE)
	if visible_gun:
		var rad:=10.8 if zi else 12.
		draw_arc(correction,rad,0,TAU,50,SHADOW,3.5,true)
		draw_arc(correction,rad,0,TAU,50,color if d.ready() else Color(WHITE,.42),1.65,true)
		if d.loading>0:
			draw_arc(correction,rad,-PI/2,-PI/2+TAU*(1.-d.loading/d.reload_time),42,BRASS,2.1,true)
	elif not clear or not aligned:
		var dir:=Vector2.RIGHT*signf(angle_difference(d.turret,sight.aim_yaw))
		var tip:=center+dir*50
		draw_polyline(PackedVector2Array([tip-dir*6+Vector2.UP*5,tip,tip-dir*6+Vector2.DOWN*5]),WHITE,2,true)
	var span:float=sight.metre
	var legend:=str(roundi(span))+" м" if sight.measured else "—"
	if zi or sight.target>=0:
		txt(center+Vector2(30,53 if zi else 28),legend,15,WHITE,digits,0,true)
	var info:=""
	if d.jammed:info="Нет наводчика" if game.player.gear.seats[1]<0 else "Орудие неисправно"
	elif d.traverse_locked:info="Башня заклинена"
	elif not d.endless and d.rounds[d.ammo]<=0:info="Нет снарядов"
	elif sight.hit_wall:info="Ствол закрыт"
	elif d.loading>0:info="%.1f с"%d.reload_left()
	elif not aligned:info="Наведение"
	if not info.is_empty():txt(center+Vector2(-31,53 if zi else 28),info,15,BRASS,bold,2,true)

func _condition(game,sight)->void:
	var p:Tank=game.player
	var d=p.drive
	var sys:Systems=p.gear
	var base:=Vector2(91,h-98)
	draw_circle(base,56,Color(INK,.68))
	draw_arc(base,56,0,TAU,80,Color(WHITE,.29),1.1,true)
	for i in 24:
		var v:=Vector2.UP.rotated(i*TAU/24)
		line(base+v*51,base+v*55,Color(PAPER,.48),1.35)
	draw_set_transform(base*factor,sight.yaw-d.yaw,Vector2.ONE*factor)
	for side in [-1,1]:
		var failed:=sys.broken(Systems.LEFT if side<0 else Systems.RIGHT)
		rect(17.*side-4,-31,8,62,ENEMY if failed else Color("90958a"))
		for j in 8:rect(17.*side-4,-29+j*8,8,2,Color(INK,.70))
	rect(-12,-31,24,62,Color("cdcdb8"))
	rect(-9,14,18,13,ENEMY if sys.broken(Systems.ENGINE) or sys.burning() else Color("81887a"))
	rect(-9,-27,18,9,ENEMY if sys.broken(Systems.GEAR) or sys.seats[0]<0 else Color("949c8a"))
	draw_set_transform(base*factor,sight.yaw-d.turret,Vector2.ONE*factor)
	rect(-3,-45,6,47,INK)
	rect(-1.6,-44,3.2,44,ENEMY if d.jammed else WHITE)
	draw_circle(Vector2.ZERO,13,INK)
	draw_circle(Vector2.ZERO,11,ENEMY if d.traverse_locked else BRASS)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*factor)
	if p.in_water:ct(base.x,base.y+76.,"БРОД",14,ALLY,caps,true)
	var left:=166.
	var y:=h-113.
	txt(Vector2(left,y-25),Tank.GARAGE_NAMES[p.body_type],14,BRASS,caps,0,true)
	txt(Vector2(left,y+12),"%d"%roundi(d.speed*3.6),35,WHITE,tall,0,true)
	txt(Vector2(left+64,y+11),"км/ч",15,WHITE,bold,0,true)
	for i in 4:
		var color:=PAPER if sys.seats[i]>=0 else ENEMY
		if sys.transfer_to==i:color=BRASS
		var x:=left+i*28.
		rect(x,y+28,24,26,Color(INK,.77))
		ct(x+12,y+47,Systems.BADGES[i],15,color,caps)
		if sys.seats[i]<0:line(Vector2(x+3,y+51),Vector2(x+21,y+31),color,1.7)
	keycap(Vector2(left+135,y+41),"X",24)
	var sy:=h-176.
	var part:=sys.job()
	if part>=0 and not manager.status_panel:
		var sec:float=sys.repairs[part]
		var scale:=.72 if sys.count()==2 else 1.
		var msg:="E   ремонт"
		if sys.service:msg="E   отмена"
		elif absf(d.speed)<.36 and absf(d.turn)<.1:
			msg="E   ускорить"
			scale*=.53
		var desc:="%s   %d с    ·    %s"%[Systems.LABELS[part],ceili(sec/scale),msg]
		if sys.burning():desc=Systems.LABELS[part]+"   •   ремонт после тушения"
		txt(Vector2(36,sy),desc,16,BRASS if sys.service else ENEMY,bold,0,true)
		sy-=27
	if sys.transfer_to!=-1 and not manager.status_panel:
		txt(Vector2(36,sy),"Смена места   •   "+Systems.LABELS[sys.transfer_to]+"    %.1f с"%sys.transfer_left,16,BRASS,bold,0,true)
		sy-=27
	if sys.fire_left>0:
		var msg:="F   Потушить" if sys.bottles>0 else "Огнетушители пусты"
		var alert_x:=maxf(mid.x,719.) if manager.status_panel else mid.x
		rect(alert_x-174,91,348,43,Color(.26,.072,.035,.94))
		ct(alert_x,119,"ПОЖАР   %.1f с     /     %s"%[sys.fire_left,msg],18,WHITE,caps)
	var from:=mid.x-213.
	var line_y:=h-82.
	for i in 2:
		var x:=from+i*102
		var selected:bool=i==d.ammo
		var col:=BRASS if selected else PAPER
		rect(x,line_y-20,97,41,Color(INK,.841))
		if selected:rect(x,line_y-20,97,2,BRASS)
		txt(Vector2(x+9,line_y+6),str(i+1),13,col,digits)
		ct(x+41,line_y+6,Gun.SHORT[i],16,col,caps)
		ct(x+78,line_y+6,"∞" if d.endless else str(d.rounds[i]),16,PAPER,digits)
	var stock:="×"+str(game.grenades)
	if game.grenades>0 and game.smoke_timer>0:stock="%dс"%ceili(game.smoke_timer)
	rect(from+204,line_y-20,222,41,Color(INK,.81))
	ct(from+254,line_y+6,"Q   Дым "+stock,14,PAPER if game.smoke_timer<=0 and game.grenades>0 else MUTED,bold)
	ct(from+365,line_y+6,"F   Тушить ×"+str(sys.bottles),14,PAPER if sys.bottles else ENEMY,bold)
	if manager.status_panel:_crew_panel(p,sy)
	if not game.last_hit.is_empty() and game.clock-game.last_hit.time<4.6 and game.last_hit.has("report"):
		_damage_report(game.last_hit.report,game.clock-game.last_hit.time)

const TECH:=Color("b4c9be")
const PLATE:=Color("465552")
const STROKE:=Color("778d83")
const ENGINE_TINT:=Color("77b8a4")
const PALETTE:=[ALLY,ALLY,ALLY,ALLY,TECH,TECH,ENGINE_TINT,ENGINE_TINT,Color("a9a7ce"),Color("c1b5d3"),PAPER,Color("b7ab6e"),BRASS]

func _tint(g:Systems,id:int)->Color:
	if id<4:
		if g.transfer_to==id or g.transfer_from==id:return BRASS
		if g.seats[id]<0:return ENEMY
		if g.seats[id]!=id:return BRASS
	if g.broken(id) or (id==Systems.FUEL and g.burning()) or (id==Systems.STOWAGE and g.loss==Systems.Loss.AMMO):return ENEMY
	return PALETTE[id]

func _seat(g:Systems,idx:int,where:Vector2,sz:=10.)->void:
	var c:=_tint(g,idx)
	draw_circle(where,sz+1.8,INK)
	draw_circle(where,sz,Color(c,.26))
	draw_arc(where,sz,0.,TAU,30,c,1.55,true)
	ct(where.x,where.y+4.3,Systems.BADGES[idx],13,c,caps)
	if g.seats[idx]<0:line(where-Vector2(-sz*.86,sz*.86),where+Vector2(-sz*.86,sz*.86),ENEMY,1.7)

func _module(center:Vector2,half:Vector2,c:Color,amount:=.36)->void:
	var plate:=Rect2(center-half,half*2.)
	draw_rect(plate,Color(c,amount))
	rim(plate,Color(c,.93),1.07)

func _slab(p:Vector2,coords:Array,fill:Color,stroke:Color,thickness:=1.)->void:
	var v:=PackedVector2Array()
	for q in coords:v.append(p+Vector2(q[0],q[1]))
	draw_colored_polygon(v,fill)
	v.append(v[0])
	draw_polyline(v,stroke,thickness,true)

func _turret_plan(origin:Vector2,g:Systems,angle:float,heavy:bool,barrel_len:float)->void:
	draw_set_transform(origin*factor,-angle,Vector2.ONE*factor)
	var barrel_ink:=_tint(g,Systems.TUBE)
	var hoop:=_tint(g,Systems.RING)
	var breech:=_tint(g,Systems.BREECH)
	line(Vector2(0,-29),Vector2(0,-barrel_len),INK,9.)
	line(Vector2(0,-29),Vector2(0,-barrel_len),barrel_ink,5.)
	for pos in [53.,60.,barrel_len-8.]:
		rect(-4.5,-pos,9.,4.,barrel_ink)
	rect(-4.6,-barrel_len-1.5,9.2,6.3,barrel_ink)
	rect(-3.7,-barrel_len+.44,7.4,1.5,INK)
	if heavy:
		_slab(Vector2.ZERO,[[-36,-35],[-16,-49],[16,-49],[36,-35],[43,-17],[43,32],[30,46],[-30,46],[-43,32],[-43,-17]],Color("273632dd"),STROKE,1.4)
	else:
		_slab(Vector2.ZERO,[[-31,-36],[-14,-46],[14,-46],[31,-36],[42,-14],[40,23],[26,49],[-26,49],[-40,23],[-42,-14]],Color("253330dc"),STROKE,1.4)
	draw_arc(Vector2.ZERO,35.3,0.,TAU,58,hoop,2.,true)
	for n in 24:
		var rad:=Vector2.RIGHT.rotated(n*TAU/24)
		line(rad*36.,rad*38.5,Color(hoop,.63))
	_module(Vector2(0,-41),Vector2(14.1,5.),barrel_ink,.53)
	_module(Vector2(0,-16.5),Vector2(8.7,20.5),breech,.57)
	rect(-4.7,-32.,9.4,20.,Color(INK,.66))
	for y in [-8.,-4.,.0]:line(Vector2(-6.5,y),Vector2(6.5,y),breech,1.4)
	for j in 4:
		_module(Vector2(9.+j*6.3,30.5),Vector2(1.8,6.),_tint(g,Systems.STOWAGE),.63)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*factor)

func _top_section(p:Tank,center:Vector2,frame:Rect2,record:Dictionary={})->void:
	var g:=p.gear
	var a:float=record.report.turn if not record.is_empty() else angle_difference(p.drive.yaw,p.drive.turret)
	var heavy:=p.body_type==1
	for side in [-1.,1.]:
		var track:=_tint(g,Systems.LEFT if side<0 else Systems.RIGHT)
		var x:float=center.x+side*50.
		var y:=center.y
		rect(x-10.,y-104.,20.,208.,INK)
		rim(Rect2(x-10.,y-104.,20.,208.),Color(track,.67))
		for j in 24:
			if track==ENEMY and j in [9,10,11]:continue
			var cy:=y-101.+j*8.5
			rect(x-8.7,cy,17.4,6.1,Color(track,.49))
			rect(x-7.,cy,14.,1.26,Color(track,.72))
			rect(x-2.,cy+2.,4.,3.3,Color(INK,.69))
	_slab(center,[[-39,-91],[-29,-107],[29,-107],[39,-91],[39,88],[32,105],[-32,105],[-39,88]],Color("24332f"),Color("aab9a9"),1.7)
	for signum in [-1.,1.]:
		line(center+Vector2(signum*39.,-77),center+Vector2(signum*39.,75),Color(STROKE,.86),5.1 if heavy else 2.7)
		_module(center+Vector2(signum*35.3,75.),Vector2(4.9,20.6),_tint(g,Systems.FUEL),.61)
	line(center+Vector2(-28,-103),center+Vector2(28,-103),PAPER,4.1 if heavy else 2.3)
	_module(center+Vector2(0,-86.8),Vector2(31.,8.4),_tint(g,Systems.GEAR),.39)
	for q in [-18,0,18]:
		draw_arc(center+Vector2(q,-86.7),5.,0.,TAU,14,_tint(g,Systems.GEAR),1.7,true)
	var power:=_tint(g,Systems.ENGINE)
	_module(center+Vector2(0.,73.4),Vector2(27.5,23.),power,.29)
	for j in 6:
		for s in [-1.,1.]:
			var offs:=Vector2(s*13.5,56.+j*6.9)
			line(center+offs-Vector2(8.,0.),center+offs+Vector2(8.,0.),power,2.6)
	rect(center.x-1.1,center.y+51.,2.2,43.,power)
	for n in 3:
		_module(center+Vector2(23.+n*5.,-42.),Vector2(1.53,15.),BRASS,.68)
	_module(center+Vector2(0,26.),Vector2(10.9,9.34),BRASS,.51)
	var pivot:=center+Vector2(0,-8.64)
	var direction:=Vector2.UP.rotated(-a)
	var length:=minf(142.,minf((frame.size.x*.5-12.)/maxf(.01,absf(direction.x)),(frame.size.y*.5-19.)/maxf(.01,absf(direction.y))))
	_turret_plan(pivot,g,a,heavy,length)
	for id in 4:
		var seat:Vector3=Systems.LAYOUT[id][2]
		var where:=center+Field.flat(seat)*36. if id==0 else pivot+(Field.flat(seat)*36.).rotated(-a)
		_seat(g,id,where)
	_trace_section(center,frame,36.,false,record)

func _profile_section(p:Tank,center:Vector2,frame:Rect2,record:Dictionary={})->void:
	var g:=p.gear
	var heavy:bool=p.body_type==1
	var foot:=center+Vector2(16.,43.)
	var angle:float=record.report.turn if not record.is_empty() else angle_difference(p.drive.yaw,p.drive.turret)
	var gun_raised:float=record.elevation if not record.is_empty() else p.drive.elevation
	_slab(foot,[[-88,-28],[-69,-49],[-28,-54],[45,-51],[88,-44],[85,-14],[67,-10],[-59,-9]],Color("2f3e38"),TECH,1.5)
	var skin:=Vector2(-6.,-50.)
	var top:=[[ -37,0],[-32,-25],[-13,-33],[29,-32],[41,-18],[42,1]] if heavy else [[-38,0],[-31,-22],[-14,-31],[21,-31],[40,-14],[33,1]]
	_slab(foot+skin,top,Color("37453f"),TECH,1.7)
	line(foot+Vector2(-88,-28),foot+Vector2(-69,-49),PAPER,4.5 if heavy else 3.)
	var hub:=foot+Vector2(-6.,-66.)
	var forward:=Vector2(-cos(angle)*cos(gun_raised),-sin(gun_raised))
	var tip:=(hub+forward*127.).clamp(frame.position+Vector2.ONE*6.,frame.end-Vector2.ONE*6.)
	line(hub,tip,INK,9.)
	line(hub,tip,_tint(g,Systems.TUBE),4.8)
	line(tip,tip-forward*11.,_tint(g,Systems.TUBE),7.1)
	_module(foot+Vector2(56.,-32.),Vector2(21.,12.),_tint(g,Systems.ENGINE))
	_module(foot+Vector2(-70.,-26.),Vector2(10.,6.),_tint(g,Systems.GEAR))
	_module(hub+forward*10.,Vector2(13.,5.),_tint(g,Systems.BREECH))
	_module(foot+Vector2(-6.,-49.),Vector2(29.,2.),_tint(g,Systems.RING))
	for j in range(6):rect(foot.x+4.+j*4.5,foot.y-39.,2.9,14.,_tint(g,Systems.STOWAGE))
	var track:=_tint(g,Systems.LEFT)
	_module(foot+Vector2(73.,-37.),Vector2(4.,7.),_tint(g,Systems.FUEL),.71)
	_slab(foot,[[-84,-27],[-79,-32],[79,-32],[86,-19],[62,-1],[-63,-1]],Color("182622dd"),Color(track,.67),2.1)
	for n in range(7):
		var idx:=clampi(n-1,0,4)
		var at:=foot+Vector2((n-3)*27.,-12.4-p.suspension[idx]*28.)
		if n in [0,6]:at=foot+Vector2(72.6 if n==6 else -72.6,-21.)
		var radius:=8.3 if n in [0,6] else 11.5
		draw_circle(at,radius,PLATE)
		draw_arc(at,radius,0.,TAU,23,track,1.2,true)
		draw_arc(at,radius*.63,0.,TAU,22,Color(track,.72),1.25,true)
		draw_circle(at,2.96,track)
	if not g.broken(Systems.LEFT):line(foot+Vector2(-64.,-1.),foot+Vector2(65.,-1.),TECH,2.8)
	for j in 4:
		var q:Vector3=Systems.LAYOUT[j][2]
		if j!=0:q=Vector3(0.,1.74,-.24)+Basis(Vector3.UP,angle)*q
		var loc:=foot+Vector2(q.z,-q.y)*28.
		var badge:=loc
		if j>0:
			badge=foot+Vector2([-54.,-25.,-3.,19.][j],-91.)
			line(loc,badge,Color(_tint(g,j),.88),1.3)
			draw_circle(loc,3.5,_tint(g,j))
		_seat(g,j,badge,8.8)
	_trace_section(foot,frame,28.,true,record)
	if manager.page==6:
		ct(center.x,frame.position.y+31,"ВИД СБОКУ",13,PAPER,caps)
		for n in 2:
			var q:=foot+Vector2(-39. if n==0 else 39.,18.)
			var colour:=_tint(g,Systems.LEFT+n)
			for step in 11:rect(q.x-19+step*3.55,q.y-2.,2.59,5.,Color(colour,.63))
			ct(q.x,q.y+14.,"ЛЕВАЯ" if n==0 else "ПРАВАЯ",8,colour,caps)
	else:ct(center.x,frame.position.y+31,"ЛЕВЫЙ БОРТ",13,PAPER,caps)
	ct(center.x,frame.end.y-37,"Наклон орудия   %+.1f°"%rad_to_deg(gun_raised),15,WHITE,digits)
	ct(center.x,frame.end.y-16,"Подвеска   ·   5 катков",13,MUTED,bold)

func _trace_section(origin:Vector2,box:Rect2,k:float,profile:bool,record:Dictionary={})->void:
	var past:=not record.is_empty()
	var last:Dictionary=record if past else manager.active.last_hurt
	if not past and (manager.page==6 or not last.has("report") or manager.active.clock-last.time>9.):return
	var report:Dictionary=last.report
	var a:Vector3=report.start
	var b:Vector3=report.end
	var lo:=box.position+Vector2.ONE*6.
	var hi:=box.end-Vector2.ONE*6.
	var v:=(origin+k*(Vector2(a.z,-a.y) if profile else Field.flat(a))).clamp(lo,hi)
	var q:=(origin+k*(Vector2(b.z,-b.y) if profile else Field.flat(b))).clamp(lo,hi)
	if past:
		for frag in report.spall:
			var end:Vector2=origin+k*(Vector2(frag.z,-frag.y) if profile else Field.flat(frag))
			line(v,end.clamp(lo,hi),BRASS,1.17)
	if q.distance_squared_to(v)>.01:
		line(v,q,INK,4.3)
		line(v,q,ENEMY,2.4)
	diamond(v,5.,WHITE,true)
	for trace in report.spots:
		var pt:Vector2=origin+k*(Vector2(trace.z,-trace.y) if profile else Field.flat(trace))
		draw_arc(pt.clamp(lo,hi),6.,0.,TAU,18,ENEMY,2.3,true)

func _crew_panel(p:Tank,_bottom:float)->void:
	var x:=27.
	var y:=h-696.
	var wide:=514.
	var g:=p.gear
	var side:bool=manager.profile_view
	rect(x,y,wide,501.,Color("111b19f7"))
	rect(x,y,wide,2.,BRASS)
	txt(Vector2(x+16,y+31.),Tank.GARAGE_NAMES[p.body_type],19,BRASS,caps)
	txt(Vector2(x+wide-16,y+30.),"X   ЗАКРЫТЬ",13,MUTED,caps,2)
	rule(y+44.,x+16.,wide-32.)
	var chart:=Rect2(x+14.,y+56.,244.,276.)
	var center:=chart.get_center()
	draw_rect(chart,Color("192522"))
	for n in range(-5,6):
		var px:=center.x+n*22.
		var py:=center.y+n*22.
		line(Vector2(px,chart.position.y),Vector2(px,chart.end.y),Color(TECH,.079))
		line(Vector2(chart.position.x,py),Vector2(chart.end.x,py),Color(TECH,.079))
	rim(chart,Color(TECH,.21))
	if side:_profile_section(p,center,chart)
	else:_top_section(p,center+Vector2(0,7.),chart)
	ct(center.x,y+354.,"Z    "+("Вид сверху" if side else "Вид сбоку")+"      /      %03d°"%posmod(roundi(rad_to_deg(p.drive.yaw-p.drive.turret)),360),14,PAPER,bold)
	txt(Vector2(x+280.,y+71.),"УЗЛЫ",14,MUTED,caps)
	var state:="Пожар" if g.burning() else ("Исправны" if g.repairs.is_empty() else "Отказы  ·  %d"%g.repairs.size())
	txt(Vector2(x+496.,y+71.),state,14,OK if g.repairs.is_empty() and not g.burning() else ENEMY,bold,2)
	for i in 9:
		var id:int=[4,5,7,6,11,8,9,10,12][i]
		var by:=y+97.+i*28.
		var c:=_tint(g,id)
		var damaged:=g.broken(id) or (id==Systems.FUEL and g.burning())
		if damaged:rect(x+269,by-17.,230.,24.,Color(ENEMY,.121))
		rect(x+277.,by-9.,7.,7.,c)
		txt(Vector2(x+294.,by),Systems.LABELS[id],15,ENEMY if damaged else PAPER,bold if damaged else face)
		if damaged:
			var label:="ремонт" if g.job()==id and g.service else "отказ"
			if g.burning() and id==Systems.FUEL:label="огонь"
			txt(Vector2(x+495.,by),label,14,BRASS if g.service else ENEMY,bold,2)
			var progress:=1.-float(g.repairs.get(id,Systems.JOBS[id]))/float(Systems.JOBS[id])
			rect(x+294.,by+5.,198.*progress,1.7,BRASS)
		else:line(Vector2(x+480.,by-5.),Vector2(x+493.,by-5.),Color(c,.71),2.)
	if g.burning():txt(Vector2(x+277.,y+354.),"Пожар   ·   F   потушить",14,ENEMY,bold)
	elif g.transfer_to>=0:txt(Vector2(x+277.,y+354.),"Смена места    %.1f с"%g.transfer_left,14,BRASS,bold)
	elif g.seats[3]<0:txt(Vector2(x+277.,y+354.),"Дальность обзора снижена",14,BRASS,bold)
	elif g.seats[2]<0:txt(Vector2(x+277.,y+354.),"Заряжание замедлено",14,BRASS,bold)
	else:txt(Vector2(x+277.,y+354.),"Экипаж   %d из 4"%g.count(),14,MUTED,bold)
	rule(y+367.,x+15.,wide-30.)
	for i in 4:
		var id:int=g.seats[i]
		var xx:=x+18.+i*122.
		var label:String=Systems.PERSON[id] if id>=0 else "Нет"
		if g.transfer_to==i:label="Замена"
		var shade:=_tint(g,i)
		txt(Vector2(xx,y+391.),Systems.LABELS[i],14,MUTED,face)
		_seat(g,i,Vector2(xx+10.,y+414.))
		txt(Vector2(xx+29.,y+420.),label,15,shade,bold)
	rule(y+441.,x+15.,wide-30.)
	var context:="E   ремонт на месте       •       F   потушить пожар"
	if g.burning():context="F   сначала потуши пожар" if g.bottles>0 else "Огнетушители закончились"
	elif g.service:context="E   снять с тормоза и прервать ускоренный ремонт"
	elif not g.repairs.is_empty():context="E   остановиться и ускорить ремонт"
	txt(Vector2(x+17.,y+476.),context,15,BRASS if g.service else PAPER,bold)

func _damage_report(report:Dictionary,age:float,own:=false)->void:
	var corner:=Vector2(w-336,100)
	var pos:=corner+Vector2(62,98)
	var accent:=ENEMY if report.loss!=0 or report.ignition else BRASS
	rect(corner.x,corner.y,305,198,Color(INK,.913))
	rect(corner.x,corner.y,305,2,accent)
	var scale_m:=20.5
	# The diagram is the target's local coordinate system at the time of impact.
	draw_set_transform(pos*factor,0,Vector2.ONE*factor)
	for s in [-1,1]:
		rect(s*31.-5,-60,10,120,Color("505d59"))
		for j in 14:rect(s*31.-5,-58+j*8.,10,1.4,INK)
	rect(-25,-60,50,120,Color("717b70"))
	rim(Rect2(-25,-60,50,120),Color(PAPER,.47))
	rect(-19,30,38,25,Color("3f4944"))
	for i in 5:rect(-13,34+i*4,26,1,Color(MUTED,.67))
	rect(-15,-52,30,8,Color("4d5751"))
	draw_circle(Vector2(-10,-37),5,ALLY)
	var pivot:=pos+Vector2(0,-5)
	draw_set_transform(pivot*factor,-report.turn,Vector2.ONE*factor)
	draw_circle(Vector2.ZERO,25,Color("293331"))
	draw_arc(Vector2.ZERO,25,.0,TAU,36,MUTED,1.,true)
	rect(-2.5,-48,5,39,PAPER)
	rect(-4,-19,8,17,Color("788279"))
	for shift in [Vector2(-11,-8),Vector2(13,0),Vector2(-9,12)]:draw_circle(shift,4.7,ALLY)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*factor)
	var start:Vector2=pos+Field.flat(report.start)*scale_m
	var finish:Vector2=pos+Field.flat(report.end)*scale_m
	var floor_p:=corner+Vector2(8.,5.)
	var ceil_p:=corner+Vector2(119.,191.)
	start=start.clamp(floor_p,ceil_p)
	finish=finish.clamp(floor_p,ceil_p)
	var k:=smoothstep(0.,.38,age)
	for limb in report.spall:line(start,start.lerp((pos+Field.flat(limb)*scale_m).clamp(floor_p,ceil_p),k),Color(BRASS,.75),1.3)
	line(start,start.lerp(finish,k),WHITE,2.2)
	diamond(start,5.1,BRASS,true)
	for trace in report.spots:
		var pt:=pos+Field.flat(trace)*scale_m
		draw_circle(pt.clamp(floor_p,ceil_p),4.6,ENEMY)
		draw_arc(pt.clamp(floor_p,ceil_p),6.7,0.,TAU,16,Color(ENEMY,.85),1.5,true)
	var x:=corner.x+124
	txt(Vector2(x,corner.y+32),"ПО НАМ" if own else "ПО ЦЕЛИ",14,MUTED,caps)
	var title:String=["Рикошет","Без пробития","Пробитие","Внешний узел"][report.outcome]
	if report.loss!=0:title="Машина выбыла" if own else "Цель выведена"
	elif report.ignition:title="Пожар"
	txt(Vector2(x,corner.y+59),title,19,accent,bold)
	rule(corner.y+75,x,159)
	var lines:=[]
	if report.loss!=0:lines.append(["","Экипаж выбыл","Детонация","Пожар"][report.loss])
	for id in report.affected:lines.append(Systems.LABELS[id])
	if lines.is_empty():lines.append("Узлы целы")
	for i in mini(4,lines.size()):txt(Vector2(x,corner.y+101+i*23),lines[i],15,PAPER,bold)

const PATH_INK:=Color("85dfcc")
const COORDS:="АБВГДЕЖЗИК"

func chart_rect()->Rect2:
	var side:=minf(minf(h-136.,w-440.),956.)
	return Rect2((mid-Vector2(side*.5+147.,side*.5)).round(),Vector2.ONE*side)

func _grid_ref(p:Vector2)->String:
	var id:=Vector2i(((p+Vector2.ONE*500.)*.01).floor())
	return COORDS[clampi(id.x,0,9)]+str(clampi(id.y+1,1,10))

func _paper(area:Rect2,focus:Vector2,span:float)->void:
	var u:=MAP.get_width()/(Field.MAP_HALF*2.)
	var spot:=(focus+Vector2.ONE*(Field.MAP_HALF-span*.5))*u
	draw_texture_rect_region(MAP,area,Rect2(spot,Vector2.ONE*span*u),Color(.983,.976,.916,1.))

func _map_grid(box:Rect2,at:Vector2,unit:float,large:bool)->void:
	var center:=box.get_center()
	for i in range(11):
		var x:=center.x+(i*100.-500.-at.x)*unit
		var y:=center.y+(i*100.-500.-at.y)*unit
		var tint:=Color(INK,.235 if large else .14)
		if x>=box.position.x and x<box.end.x:line(Vector2(x,box.position.y),Vector2(x,box.end.y),tint)
		if y>=box.position.y and y<box.end.y:line(Vector2(box.position.x,y),Vector2(box.end.x,y),tint)
		if not large or i==10:continue
		if x+50.*unit>box.position.x+6. and x+50.*unit<box.end.x-6.:
			ct(x+50.*unit,box.position.y-10.,COORDS[i],14,PAPER,caps)
		if y+50.*unit>box.position.y+8. and y+50.*unit<box.end.y-8.:
			ct(box.position.x-19,y+50.*unit+4,str(i+1),14,PAPER,digits)
	if not large:return
	for item in Field.Valley.MARKS:
		var p:Vector2=center+(Vector2(item[1],item[2])-at)*unit
		var name_width:=caps.get_string_size(item[0],HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+14
		var tag:=Rect2(p.x-name_width*.5,p.y-14,name_width,21)
		if not box.grow(-6.).encloses(tag):continue
		draw_rect(tag,Color(INK,.68))
		ct(p.x,p.y+2,item[0],15,WHITE,caps)
	var m:float=100. if unit<1.4 else 50.
	var point:=box.position+Vector2(7.,box.size.y-12.)
	line(point,point+Vector2(m*unit,0),INK,5.)
	line(point,point+Vector2(m*unit*.5,0),PAPER,3.)
	ct(point.x+m*unit*.5,point.y-8,"%d м"%int(m),13,WHITE,digits,true)

func _on_edge(box:Rect2,p:Vector2)->Vector2:
	var d:=p-box.get_center()
	return box.get_center()+d*minf(1.,box.size.x*.5/maxf(.001,maxf(absf(d.x),absf(d.y))))

func _look_fan(box:Rect2,here:Vector2,sight,large:bool)->void:
	var aim:=Vector2.UP.rotated(-sight.yaw)
	var span:float=[.765,.238,.117][sight.zoom]
	var cone:=PackedVector2Array([here])
	var length:=95. if large else 54.
	for i in 13:
		var v:=aim.rotated((i/6.-1.)*span)
		var bound:=box.end-here
		if v.x<0:bound.x=box.position.x-here.x
		if v.y<0:bound.y=box.position.y-here.y
		var r:=minf(length,minf(absf(bound.x)/maxf(absf(v.x),.00001),absf(bound.y)/maxf(absf(v.y),.00001)))
		cone.append(here+v*r)
	draw_colored_polygon(cone,Color(WHITE,.13))
	draw_polyline(cone.slice(1),Color(WHITE,.56),1.25,true)
	line(here,cone[7],Color(WHITE,.8),1.3)
	line(here,cone[1],Color(WHITE,.47),1.)
	line(here,cone[-1],Color(WHITE,.47),1.)

func _map_path(game,box:Rect2,at:Vector2,k:float,enlarged:bool)->void:
	var center:=box.get_center()
	var pts:=PackedVector2Array()
	var region:=box.grow(-2.)
	var route:PackedVector2Array=game.itinerary
	for i in route.size()+1:
		var p:Vector2=Vector2.INF
		if i<route.size():p=center+((Field.flat(game.player.position) if i==0 else route[i])-at)*k
		if region.has_point(p):
			pts.append(p)
			continue
		if pts.size()>1:
			draw_polyline(pts,Color(INK,.65),4.2,true)
			draw_polyline(pts,PATH_INK,2.1,true)
		pts.clear()
	if game.own_marker.is_finite():
		var marker:Vector2=center+(game.own_marker-at)*k
		var pin:=_on_edge(box.grow(-14.),marker)
		diamond(pin,10.,INK,true)
		diamond(pin,7.,PATH_INK)
		draw_circle(pin,1.8,PATH_INK)
	if game.order_point.is_finite():
		var order:Vector2=_on_edge(box.grow(-14.),center+(game.order_point-at)*k)
		var pos:=order+Vector2(6,-4)
		line(pos,pos+Vector2(0,-10),INK,3.)
		draw_colored_polygon(PackedVector2Array([pos+Vector2(0,-11),pos+Vector2(10,-8),pos+Vector2(0,-5)]),ALLY)
	if enlarged and game.mode==Mission.Mode.COLUMN:
		for j in game.route_ids.size():
			if j==game.stage:continue
			var p:Vector2=center+(Field.Valley.PLACES[game.route_ids[j]]-at)*k
			if not box.grow(-17.).has_point(p):continue
			diamond(p,14,Color(INK,.71),true)
			diamond(p,14,OK if j<game.stage else Color(PAPER,.72))
			ct(p.x,p.y+5,["А","Б","В"][j],14,OK if j<game.stage else WHITE,caps)


func _terrain_hint(game:Mission,p:Vector2)->String:
	for point in game.field.wrecks:
		if point.distance_squared_to(p)<23.1:return "Остов танка  ·  нужен объезд"
	if not game.field.free_at(p,2.):return "Укрытие  ·  метка встанет рядом"
	for c in game.clouds:
		if Field.flat(c.center).distance_squared_to(p)<=c.size*c.size:return "Дымовая завеса  ·  %.1f с"%c.timer
	for gap in game.field.debris:
		if gap.crate or Field.flat(gap.p).distance_squared_to(p)>16.:continue
		return "Пролом  ·  ширина %.1f м"%gap.length
	if absf(p.y-303.)<26.:
		for x in Field.Valley.BRIDGES:
			if absf(p.x-x)<4.65 and absf(p.y-Field.Valley.river(x))<15. and not Field.wet(p):return "Каменный мост"
	if Field.wet(p):return "Брод  ·  ход медленнее"
	if absf(p.y-Field.Valley.LINE)<2.05:return "Железная дорога"
	return "Дорога" if Field.lane(p.x,p.y)<3.5 else "Грунт"

func _field_marks(game:Mission,box:Rect2,at:Vector2,k:float,enlarged:bool)->void:
	var center:=box.get_center()
	var safe:=box.grow(-10.)
	# A break in a wall is useful near the player. Do not cover the overview
	# with dozens of marks for small damage and smashed boxes.
	if not enlarged or k>1.:
		for gap in game.field.debris:
			if gap.crate or gap.length<4.3:continue
			var p:=center+(Field.flat(gap.p)-at)*k
			if not safe.has_point(p):continue
			var axis:Vector2=gap.axis
			var normal:=axis.orthogonal()
			for signum in [-1.,1.]:
				var e:Vector2=p+axis*signum*clampf(.5*gap.length*k,3.5,7.)
				line(e-normal*3.6,e+normal*3.6,INK,4.)
				line(e-normal*3.1,e+normal*3.1,OK,2.)
	for cloud in game.clouds:
		var p:=center+(Field.flat(cloud.center)-at)*k
		var r:=maxf(3.,k*cloud.size)
		if not box.grow(-r-2.).has_point(p):continue
		draw_circle(p,r,Color(PAPER,.41))
		draw_arc(p,r,0.,TAU,22,Color(INK,.63),1.6,true)
	for pt in game.field.wrecks:
		var p:Vector2=center+(pt-at)*k
		if not safe.has_point(p):continue
		var r:=4.6 if enlarged else 3.4
		for axis in [Vector2(r,r),Vector2(-r,r)]:
			line(p-axis,p+axis,INK,4.4)
			line(p-axis,p+axis,Color("c3c1af"),1.8)

func _map_table(game,box:Rect2,at:Vector2,k:float)->void:
	var x:=box.end.x+35.
	var y:=box.get_center().y-320.
	var player:Vector2=Field.flat(game.player.position)
	var py:=y+144.
	txt(Vector2(x,y+8.),"ДОЛИНА   /   "+_grid_ref(player),14,BRASS,caps)
	txt(Vector2(x-1.,y+48.),game.area_name().to_upper(),31,WHITE,tall)
	txt(Vector2(x,y+77.),Mission.LABELS[game.mode],17,PAPER,bold)
	rule(y+96.,x,274.)
	var info:=Vector2(x,y+121.)
	txt(info,"ОБОЗНАЧЕНИЯ",14,MUTED,caps)
	for i in 6:
		var p:=Vector2(x+8.,py+i*24.)
		var c:Color=[WHITE,ALLY,ENEMY,BRASS,PATH_INK,MUTED][i]
		if i==0:draw_colored_polygon(PackedVector2Array([p+Vector2(0,-8),p+Vector2(-6,6),p+Vector2(0,3),p+Vector2(6,6)]),WHITE)
		elif i==1:draw_circle(p,5.4,ALLY)
		elif i==3:draw_arc(p,7.2,.0,TAU,40,BRASS,2.,true)
		elif i==5:
			line(p-Vector2(5,5),p+Vector2(5,5),MUTED,2.)
			line(p-Vector2(5,-5),p+Vector2(5,-5),MUTED,2.)
		else:diamond(p,6.7,c,i==2)
		var label:String=["Твой танк","Союзник","Замеченный противник","Рубеж "+game.flag(),"Метка и путь","Остов танка"][i]
		if i==2 and game.mode==Mission.Mode.RANGE:label="Мишень"
		if i==3 and game.mode==Mission.Mode.RANGE:label="Полигон"
		txt(p+Vector2(20,5),label,16,c,bold)
	rule(y+284.,x,274.)
	var orders:=[["ЛКМ","Проложить маршрут"],["Shift + ЛКМ","Приказ союзнику"],["ПКМ","Убрать метки"],["Колесо","Изменить масштаб"],["Зажать ЛКМ","Двигать карту"],["Пробел","К своему танку"]]
	for i in orders.size():
		var active:bool=i!=1 or manager.has_escort()
		var baseline:=y+310.+i*25.
		txt(Vector2(x,baseline),orders[i][0],14,BRASS if active else MUTED,bold)
		txt(Vector2(x+99.,baseline),orders[i][1],15,PAPER if active else MUTED,face)
	rule(y+462.,x,274.)
	var pick:=at+(cursor-box.get_center())/k
	var hovered_chart:=box.has_point(cursor) and absf(pick.x)<Field.EDGE and absf(pick.y)<Field.EDGE
	if hovered_chart:
		var d:=player.distance_to(pick)
		var s:float=game.field.surface(pick.x,pick.y)
		txt(Vector2(x,y+489.),"%s   /   %d м   /   высота %+.1f м"%[_grid_ref(pick),roundi(d),s],15,WHITE,bold)
		var loc:=_terrain_hint(game,pick)
		txt(Vector2(x,y+512.),loc,15,MUTED,face)
	else:
		txt(Vector2(x,y+489.),"Масштаб   %d м"%roundi(manager.map_width()),16,WHITE,bold)
		txt(Vector2(x,y+512.),"Квадрат сетки   100 × 100 м",15,MUTED,face)
	if game.own_marker.is_finite():
		txt(Vector2(x,y+550.),"Путь до %s    %d м"%[_grid_ref(game.own_marker),roundi(game.route_length())],18,PATH_INK,bold)
	elif game.mode==Mission.Mode.COLUMN:
		txt(Vector2(x,y+550.),"Рубеж %d из 3    ·    %s"%[game.stage+1,_grid_ref(game.main_goal)],17,BRASS,caps)
	elif game.mode!=Mission.Mode.RANGE:
		txt(Vector2(x,y+550.),"До рубежа    %d м"%roundi(player.distance_to(game.main_goal)),17,BRASS,bold)
	keycap(Vector2(x+18,y+597.),"M")
	txt(Vector2(x+48,y+601.),"Закрыть карту",16,WHITE,bold)
	txt(Vector2(x,y+632.),"Бой продолжается",15,ENEMY,bold)

func _chart(game,sight,enlarged:bool)->void:
	var box:=chart_rect() if enlarged else Rect2(w-235.,h-235.,203.,203.)
	var center:=box.get_center()
	var span:float=manager.map_width() if enlarged else 330.
	var k:=box.size.x/span
	var player:=Field.flat(game.player.position)
	var bound:=Vector2.ONE*(Field.MAP_HALF-span*.5)
	var at:Vector2=manager.map_focus if enlarged else player.clamp(-bound,bound)
	if enlarged:
		rect(0,0,w,h,Color(.015,.025,.025,.84))
		rect(box.end.x+13,box.position.y,312.,box.size.y,Color(INK,.87))
		_map_table(game,box,at,k)
	draw_rect(box.grow(5),Color(INK,.86))
	_paper(box,at,span)
	_map_grid(box,at,k,enlarged)
	_field_marks(game,box,at,k,enlarged)
	rim(box,Color(PAPER,.58))
	if not enlarged:
		txt(box.position-Vector2(0,13),"M   /   "+_grid_ref(player),14,WHITE,caps,0,true)
		var subtitle:String="%d м"%roundi(game.route_length()) if game.own_marker.is_finite() else game.area_name()
		txt(Vector2(box.end.x,box.position.y-13.),subtitle,14,PATH_INK if game.own_marker.is_finite() else PAPER,bold,2,true)
	ct(box.end.x-13,box.position.y+17,"С",14,WHITE,bold,true)
	if game.mode!=Mission.Mode.RANGE:
		var base:Vector2=center+(game.main_goal-at)*k
		var radius:=k*Field.CAP_RADIUS
		var color:=ENEMY if game.enemy_inside else BRASS
		if box.grow(-radius).has_point(base):
			draw_circle(base,radius,Color(BRASS,.21))
			draw_arc(base,radius,0,TAU,54,INK,4.,true)
			draw_arc(base,radius,0,TAU,54,color,1.9,true)
			if game.progress>.001:draw_arc(base,radius,-PI*.5,TAU*game.progress-PI*.5,70,ENEMY if game.mode==Mission.Mode.GUARD else OK,4.,true)
			draw_circle(base,9.,Color(INK,.79))
			ct(base.x,base.y+5,game.flag(),14,BRASS,bold,true)
		else:
			var pin:=_on_edge(box.grow(-12.),base)
			diamond(pin,11.,INK,true)
			diamond(pin,11.,color)
			ct(pin.x,pin.y+5,game.flag(),13,color,caps)
	_map_path(game,box,at,k,enlarged)
	var r:=6.5 if enlarged else 4.6
	for unit in game.units:
		if unit.id==0 or not unit.live() or (unit.team==1 and unit.reveal<=0):continue
		var loc:=center+(Field.flat(unit.last_position if unit.team==1 else unit.position)-at)*k
		if not box.grow(-r-2.).has_point(loc):continue
		if unit.team==1:
			diamond(loc,r+1.7,INK,true)
			diamond(loc,r,MUTED if unit.withdrawing else ENEMY,true)
		else:
			draw_circle(loc,r+1.55,INK)
			draw_circle(loc,r,ALLY)
			if enlarged:line(loc,_on_edge(box,loc+Vector2.UP.rotated(-unit.drive.yaw)*13.),ALLY,2.)
	var here:=center+(player-at)*k
	if box.grow(-4).has_point(here):_look_fan(box.grow(-1.),here,sight,enlarged)
	here=_on_edge(box.grow(-r*2.27),here)
	var arrow:=PackedVector2Array()
	for pt in [Vector2(0,-2.18),Vector2(1.34,1.43),Vector2(0,.82),Vector2(-1.34,1.43),Vector2(0,-2.18)]:
		arrow.append(here+pt.rotated(-game.player.drive.yaw)*r)
	draw_polyline(arrow,INK,3.4,true)
	draw_colored_polygon(arrow.slice(0,4),WHITE)
	if enlarged and box.grow(-9).has_point(cursor):
		draw_arc(cursor,6.,0.,TAU,24,Color(INK,.76),2.,true)
		draw_arc(cursor,5.,0.,TAU,24,WHITE,1.,true)


# Workshop shares the battle schematic. Only the historical angles and hit trace
# change when browsing a record. The player and the running simulation are untouched.
const DUTIES:=[
	["Управляет ходом и поворотом","корпуса. Без механика танк","не может двигаться."],
	["Ведёт цель, поворачивает башню","и наводит орудие. Пока место","пустует, выстрел невозможен."],
	["Подаёт следующий снаряд.","Без заряжающего перезарядка","занимает больше времени."],
	["Ищет цели. Без командира","дальность обнаружения падает","с 265 до 124 метров."],
	["Передаёт тягу на левый борт.","Даже с одной сбитой гусеницей","машина остаётся на месте."],
	["Передаёт тягу на правый борт.","После обрыва ленты машина","теряет ход."],
	["Даёт тягу обеим гусеницам.","При отказе машина теряет ход.","Повреждение грозит пожаром."],
	["Связывает двигатель с ходовой.","Отказ останавливает машину,","но башня может работать."],
	["Поворачивает башню. Если","привод заклинит, разворачивай","корпус для наведения."],
	["Запирает канал ствола.","При поломке заряжание","и стрельба прерываются."],
	["Задаёт направление полёта.","С повреждённым стволом","стрелять нельзя."],
	["Баки находятся по сторонам","от двигателя. При повреждении","может начаться пожар."],
	["Снаряды размещены в корпусе","и башне. Взрыв боекомплекта","выводит машину из боя."]
]

func _part_note(g:Systems,id:int)->String:
	if id<=Systems.COMMANDER:
		if g.transfer_to==id:return "Замена через %.1f с"%g.transfer_left
		if g.seats[id]<0:return "Место пустует"
		if g.transfer_from==id:return "Меняет место"
		return Systems.PERSON[g.seats[id]]+("   /   замена" if g.seats[id]!=id else "   /   в строю")
	if id==Systems.STOWAGE:return "Детонация" if g.loss==Systems.Loss.AMMO else "В норме"
	if id==Systems.FUEL and g.fire_left>0:return "Пожар   /   %.1f с"%g.fire_left
	if not g.broken(id):return "В норме"
	if not g.active():return "Повреждение"
	if g.job()!=id:return "В очереди на ремонт"
	return "Идёт ремонт" if g.service and g.fire_left<=0. else "Отказ"

func _location(p:Tank,part:int,view:bool,turn:float,elev:float,box:Rect2,scale:float)->Vector2:
	var c:=box.get_center()
	if view:
		var base:=c+Vector2(16.,43.)*scale
		if part<4:
			if part==0:return base+Vector2(-1.88,-1.225)*28.*scale
			return base+Vector2([-54.,-25.,-3.,19.][part],-91.)*scale
		var dir:=Vector2(-cos(turn)*cos(elev),-sin(elev))
		if part==Systems.TUBE and absf(dir.x)<.64:return base+Vector2(74. if dir.x>0. else -74.,-96.)
		var coords:=[Vector2(-39,18),Vector2(39,18),Vector2(56,-33),Vector2(-70,-26),Vector2(-6,-49),Vector2(-6,-66)+dir*10.,Vector2(-6,-66)+dir*86.,Vector2(73,-37),Vector2(16,-33)]
		return base+(coords[part-4] as Vector2)*scale
	var pivot:=c+Vector2(0.,7.)*scale
	var head:=pivot-Vector2(0.,8.64)*scale
	if part<4:
		var q:=Field.flat(Systems.LAYOUT[part][2])*scale*36.
		return pivot+q if part==0 else head+q.rotated(-turn)
	match part:
		Systems.LEFT:return pivot+Vector2(-50,0)*scale
		Systems.RIGHT:return pivot+Vector2(50,0)*scale
		Systems.GEAR:return pivot+Vector2(0,-86.8)*scale
		Systems.ENGINE:return pivot+Vector2(0,73.4)*scale
		Systems.RING:return head+Vector2(35.,-4.).rotated(-turn)*scale
		Systems.BREECH:return head+Vector2(0,-16.5).rotated(-turn)*scale
		Systems.TUBE:return head+Vector2(0,-110.).rotated(-turn)*scale
		Systems.FUEL:return pivot+Vector2(-35.3,75.)*scale
		_:return head+Vector2(18.6,30.5).rotated(-turn)*scale

func _part_pointer(pos:Vector2,r:float)->void:
	draw_arc(pos,r+1,0,TAU,38,Color(INK,.93),5.,true)
	for j in 4:
		var a:=j*PI*.5
		draw_arc(pos,r,a+.19,a+PI*.5-.19,16,BRASS,2.7,true)
		var dir:=Vector2.RIGHT.rotated(a)
		line(pos+dir*(r+1.),pos+dir*(r+8.),BRASS,2.)

func _inspect()->void:
	var game:Mission=manager.active
	var p:Tank=game.player
	var g:Systems=p.gear
	var side:bool=manager.side_view
	var chosen:int=manager.part_id
	var home:bool=manager.previous==0
	var count:=game.hits_taken.size()
	var index:int=manager.hit_index
	var past:=index>=0 and index<count
	var record:Dictionary=game.hits_taken[index] if past else {}
	var turn:float=record.report.turn if past else angle_difference(p.drive.yaw,p.drive.turret)
	var raised:float=record.elevation if past else p.drive.elevation
	var x:=mid.x-594.
	var y:=mid.y-357.
	var right:=x+1188.
	var panel:=x+822.
	var box:=Rect2(x+270.,y+90.,522.,548.)
	var center:=box.get_center()
	var scale:=1.89 if side else 1.88
	rect(0,0,w,h,Color("091110f5"))
	fade(0,0,w,h,Color("17262266"),Color("0a110f33"),true)
	_logo(Vector2(x+17,y+32),18.)
	txt(Vector2(x+57,y+19),"СХЕМА ТАНКА" if home else ("НА ПАУЗЕ" if manager.previous==2 else "РАЗБОР БОЯ"),15,BRASS,caps)
	txt(Vector2(x+55,y+56.),Tank.GARAGE_NAMES[p.body_type],31,WHITE,tall)
	txt(Vector2(right,y+23.),Tank.GARAGE_ROLES[p.body_type],16,BRASS,caps,2)
	txt(Vector2(right,y+54.),"Экипаж  %d из 4     /     "%g.count()+Systems.LOST[g.loss],18,WHITE,bold,2)
	rule(y+74.,x,1188.)
	var pinpoint:=chosen
	if hovered.begins_with("part_"):pinpoint=clampi(hovered.trim_prefix("part_").to_int(),0,12)
	for i in 13:
		var py:=y+116.+38.*i+(38. if i>=4 else 0.)
		if i in [0,4]:txt(Vector2(x+3,py-15.),"ЭКИПАЖ" if i==0 else "УЗЛЫ",15,MUTED,caps)
		var over:=button(Rect2(x,py,246.,38.),"part_"+str(i))
		var broken:=_tint(g,i)==ENEMY
		var touched:bool=past and i in record.report.affected
		if i==pinpoint:
			fade(x,py,246.,38.,Color(BRASS,.237),Color(BRASS,.062))
			rect(x,py,3.,38.,BRASS)
		elif i==chosen:rect(x,py,3.,38.,Color(BRASS,.57))
		if i<4:_seat(g,i,Vector2(x+23.,py+19.),10.5)
		else:
			var tint:=_tint(g,i)
			rect(x+14,py+14,18.,10.,Color(tint,.47))
			rim(Rect2(x+14,py+14,18.,10.),tint,1.2)
		txt(Vector2(x+48,py+25),Systems.LABELS[i],18,BRASS if over or pinpoint==i else (ENEMY if broken else PAPER),bold if i==pinpoint else face)
		if touched:diamond(Vector2(x+229,py+19),6.,ENEMY,true)
		elif broken:ct(x+229,py+25.,"!",19,ENEMY,caps)
		elif i==pinpoint:diamond(Vector2(x+229,py+19),4.5,BRASS)
	draw_rect(box,Color("172420"))
	for axis in 2:
		for i in range(-10,11):
			var pos:=float(i)*25.5
			var tint:=Color(TECH,.149 if i%5==0 else .058)
			if axis==0:line(Vector2(center.x+pos,box.position.y),Vector2(center.x+pos,box.end.y),tint)
			else:line(Vector2(box.position.x,center.y+pos),Vector2(box.end.x,center.y+pos),tint)
	rim(box,Color(TECH,.31))
	for sx in [-1.,1.]:
		for sy in [-1.,1.]:
			var mark:=center+Vector2(sx,sy)*box.size*.5
			line(mark,mark-Vector2(sx*18.,0.),PAPER,2.)
			line(mark,mark-Vector2(0.,sy*18.),PAPER,2.)
	var base_factor:=factor
	factor*=scale
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*factor)
	var frame:=Rect2(box.position/scale,box.size/scale)
	if side:_profile_section(p,center/scale,frame,record)
	else:_top_section(p,center/scale+Vector2(0.,7.),frame,record)
	factor=base_factor
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*factor)
	for i in 13:
		var pt:=_location(p,i,side,turn,raised,box,scale)
		button(Rect2(pt-Vector2.ONE*20.,Vector2.ONE*40.),"part_"+str(i))
		if i==Systems.TUBE and side and absf(cos(turn)*cos(raised))<.64:
			var muzzle:=center+(Vector2(10.,-23.)-Vector2(cos(turn)*cos(raised),sin(raised))*127.)*scale
			line(muzzle,pt,Color(PAPER,.57),1.3)
			draw_circle(pt,10.,INK)
			draw_arc(pt,9.,0.,TAU,25,_tint(g,Systems.TUBE),4.,true)
			ct(pt.x,pt.y-24.,"СТВОЛ",14,MUTED,caps)
		if not side and i==12:
			var tank_point:=_location(p,Systems.FUEL,false,turn,raised,box,scale)
			var other:=Vector2(center.x*2.-tank_point.x,tank_point.y)
			button(Rect2(other-Vector2.ONE*19.,Vector2.ONE*38.),"part_11")
	var pt:=_location(p,pinpoint,side,turn,raised,box,scale)
	_part_pointer(pt,24. if pinpoint<4 else 18.)
	if not side and pinpoint==Systems.FUEL:_part_pointer(Vector2(center.x*2.-pt.x,pt.y),18.)
	txt(Vector2(box.position.x+17,box.position.y+28),"БАШНЯ  %03d°"%posmod(roundi(rad_to_deg(-turn)),360),15,PAPER,digits)
	txt(Vector2(box.end.x-17,box.position.y+28),clock_str(record.time) if past else "СЕЙЧАС",16,ENEMY if past else MUTED,digits,2)
	_part_info(panel,y+95.,pinpoint,p,record)
	_record_info(panel,y+373.,game,index)
	rule(y+660.,x,1188.)
	action_box(x,y+679.,211,46,"back","Назад",false,"ESC")
	action_box(box.position.x,y+679.,242,46,"side","Вид сверху" if side else "Вид сбоку",false,"Z")
	txt(Vector2(box.position.x+268.,y+708.),"W / S    Выбрать узел",16,MUTED,bold)
	if home:action_box(right-245.,y+679.,245,46,"garage","Сменить танк",false,"TAB")
	else:txt(Vector2(right,y+708.),"X    Закрыть схему",16,MUTED,bold,2)

func _part_info(x:float,y:float,id:int,p:Tank,record:Dictionary)->void:
	var g:=p.gear
	txt(Vector2(x,y+12),"СОСТОЯНИЕ СЕЙЧАС",15,MUTED,caps)
	txt(Vector2(x,y+54),Systems.LABELS[id].to_upper(),28,WHITE,tall)
	txt(Vector2(x,y+83),_part_note(g,id),18,_tint(g,id),bold)
	for row in 3:
		txt(Vector2(x,y+121.+row*24.),DUTIES[id][row],17,PAPER,face)
	var line1:=""
	var line2:=""
	if not g.active():
		line1="Бой для экипажа завершён."
		line2="Машину восстановят к новому выезду."
	elif id<=3:
		if id<=1:
			line1="Смена места   /   %.1f с"%Systems.SHUFFLE
			line2="Заменяет командир или заряжающий."
		elif id==2:
			line1="Заряжание   /   %.1f с"%p.drive.reload_time
			line2="Без заряжающего   /   %.1f с"%(p.drive.reload_time/.56)
		else:
			line1="На карте видны замеченные цели."
			line2="Союзник тоже сообщает о врагах."
	elif id==Systems.STOWAGE:
		line1="ББ    %s        ОФ    %s"%[str(p.drive.rounds[0]),str(p.drive.rounds[1])]
		line2="После детонации ремонт невозможен."
	elif id==Systems.FUEL:
		line1="Огнетушители    %d из 2"%g.bottles
		line2="F    Потушить пожар в бою"
	elif g.broken(id) and g.active():
		var remains:=float(g.repairs[id])/(.72 if g.count()==2 else 1.)
		line1="Работы осталось   /   %.1f с"%remains
		line2="E    Ускорить ремонт на стоянке"
		if g.fire_left>0:line2="Сначала потуши пожар."
		elif g.job()!=id:line2="Сначала в работе другой узел."
		elif g.service:line2="Ускоренный ремонт включён."
	else:
		line1="Ремонт   /   %.1f с"%float(Systems.JOBS[id])
		line2="На стоянке с полным экипажем."
	txt(Vector2(x,y+208.),line1,17,BRASS,bold)
	txt(Vector2(x,y+234.),line2,16,MUTED,face)
	if record.has("report") and id in record.report.affected:
		diamond(Vector2(x+342.,y+48.),6.5,ENEMY,true)

func _record_info(x:float,y:float,game:Mission,index:int)->void:
	rule(y,x,366.)
	var count:=game.hits_taken.size()
	txt(Vector2(x,y+34.),"ПРЯМЫЕ ПОПАДАНИЯ",15,MUTED,caps)
	if not count:
		txt(Vector2(x,y+76.),"Попаданий пока нет",22,PAPER,bold)
		var guide:=["В бою нажми Esc, затем X.","Здесь останутся шесть последних","попаданий. Выбери одно из них,","чтобы увидеть след и осколки."]
		for i in guide.size():txt(Vector2(x,y+120.+i*25),guide[i],17,MUTED,face)
		return
	var showing:=index>=0 and index<count
	txt(Vector2(x+366.,y+34.),("%d / %d"%[index+1,count]) if showing else str(count),16,BRASS,digits,2)
	if showing:
		var rec:=game.hits_taken[index]
		var r:Dictionary=rec.report
		var names:=["Рикошет","Броня выдержала","Пробитие","Попадание снаружи"]
		txt(Vector2(x,y+74.),names[r.outcome],22,WHITE,bold)
		var places:=["Корпус","Башня","Гусеница","Двигатель","Грунт","Стена","Ствол"]
		txt(Vector2(x,y+104.),"%s    /    %s    /    %s"%[clock_str(rec.time),Gun.SHORT[rec.ammo],places[r.zone]],17,BRASS,bold)
		var touched:=PackedStringArray()
		for slot in r.affected:touched.append(Systems.LABELS[slot])
		if r.ignition:touched.append("Пожар")
		if touched.is_empty():touched.append("Новых повреждений нет")
		var lines:=[""]
		for name in touched:
			var at:=lines.size()-1
			var joined:String=name if lines[at]=="" else (lines[at]+" · "+name)
			if face.get_string_size(joined,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x>358.:
				lines.append(name)
			else:lines[at]=joined
		for row in mini(lines.size(),3):txt(Vector2(x,y+137.+row*21.),lines[row],16,PAPER,face)
		txt(Vector2(x,y+207.),"Ромб — вход. Оранжевым отмечен след.",15,MUTED,face)
	else:
		txt(Vector2(x,y+77.),"Текущее положение",22,PAPER,bold)
		txt(Vector2(x,y+117.),"D    Показать последнее попадание",17,BRASS,bold)
		txt(Vector2(x,y+151.),"Чертёж покажет положение башни",16,MUTED,face)
		txt(Vector2(x,y+175.),"на момент удара. Состояние узлов",16,MUTED,face)
		txt(Vector2(x,y+199.),"справа остаётся текущим.",16,MUTED,face)
	action_box(x,y+224.,173.,42.,"priorhit","Новее" if index>0 else ("Сейчас" if index==0 else "Первое"),false,"A")
	action_box(x+184.,y+224.,182.,42.,"nexthit","Сейчас" if index==count-1 else "Ранее",false,"D")
