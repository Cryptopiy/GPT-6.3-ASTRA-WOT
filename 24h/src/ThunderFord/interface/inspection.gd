extends "res://interface/diagram.gd"
## An inspection plate for the player's vehicle and either side of an engagement.
var _previous_key:=Rect2()

func _part_state(s:Dictionary,idx:int)->String:
	if idx<4:
		var n:int=s.crew[idx]
		return Ops.SURNAMES[n] if n>=0 else "Место пустует"
	var key:String=Ops.CELL_NAMES[idx]
	if key=="rack" and not s.live and s.reason=="Подрыв боеукладки":return "Подрыв"
	if key=="fuel" and s.blaze>0.:return "Пожар"
	if s.faults.has(key):return "Ремонт" if s.fixing and s.blaze<=0. else "Отказ"
	return "Исправно" if s.live else "Без отказа"

func _crew_role(s:Dictionary,idx:int)->String:
	var n:int=s.crew[idx]
	if n<0:return "—"
	return "На замене" if idx!=n else "В строю"

func _strength(s:Dictionary)->String:
	return "%d из %d"%[s.crew.size()-s.crew.count(-1),s.crew.size()]

func _seconds(value:float)->String:
	return "%.1f с"%value if value>0. else "—"

func _vehicle_state(s:Dictionary)->String:
	if not s.live:return "Выбыла"
	if s.blaze>0.:return "Пожар · "+_seconds(s.blaze)
	return "В бою"

func _cell_row(x:float,y:float,label:String,a:String,b:String,ca:=BONE,cb:=BONE)->void:
	word(x,y,label,15,SOFT,f,0,false,99.)
	word(x+166.,y,a,16,ca,strong,1,false,122.)
	word(x+299.,y,b,16,cb if a==b or cb!=BONE else GOLD,strong,1,false,124.)
	rule(x,y+10.,364.)

func _comparison(x:float,y:float,idx:int,rec:Dictionary)->void:
	var a:Dictionary=rec.hit.frame
	var b:Dictionary=rec.unit
	var key:String=Ops.CELL_NAMES[idx]
	var direct:bool=key in rec.hit.parts
	var label:="БЕЗ ИЗМЕНЕНИЙ"
	if not a.live:label="УДАР ПО ОСТОВУ"
	elif direct:label="ЗАДЕТО ЭТИМ УДАРОМ"
	elif key=="fuel" and rec.hit.fire:label="ВОЗГОРАНИЕ"
	elif _gear_color(a,key)==FAULT:label="МЕСТО УЖЕ ПУСТОВАЛО" if idx<4 else "ПОВРЕЖДЕНО РАНЕЕ"
	if direct:diamond(Vector2(x+7.,y+8.),7.,FIRE)
	word(x+(24. if direct else 0.),y+13.,label,14,GOLD if direct else SMOKE,head)
	word(x-1.,y+51.,Ops.PART_NAMES[idx].to_upper(),29,BONE,display,0,false,364.)
	rule(x,y+63.,364.)
	word(x+166.,y+85.,"До удара",16,GOLD,strong,1,false,122.)
	word(x+299.,y+85.,"После удара",16,GOLD,strong,1,false,124.)
	rule(x,y+94.,364.)
	block(x+233.,y+63.,1.,182.,RULE)
	_cell_row(x,y+115.,"На посту" if idx<4 else "Состояние",_part_state(a,idx),_part_state(b,idx),_gear_color(a,key),_gear_color(b,key))
	if idx<4:
		_cell_row(x,y+145.,"Назначение",_crew_role(a,idx),_crew_role(b,idx))
		_cell_row(x,y+175.,"Смена мест",_seconds(a.seats_wait),_seconds(b.seats_wait))
	elif key=="rack":
		_cell_row(x,y+145.,"ББ",str(a.stock[0]),str(b.stock[0]))
		_cell_row(x,y+175.,"ОФ",str(a.stock[1]),str(b.stock[1]))
	elif key in ["breech","gun"]:
		_cell_row(x,y+145.,"Заряжание",_seconds(a.loading),_seconds(b.loading))
		_cell_row(x,y+175.,"Цикл",_seconds(a.cycle),_seconds(b.cycle))
	else:
		_cell_row(x,y+145.,"Ремонт всех",_seconds(a.repair_left),_seconds(b.repair_left))
		_cell_row(x,y+175.,"Оглушение",_seconds(a.stun),_seconds(b.stun))
	_cell_row(x,y+205.,"Экипаж",_strength(a),_strength(b))
	_cell_row(x,y+235.,"Машина",_vehicle_state(a),_vehicle_state(b),BONE,FAULT if not b.live or b.blaze>0. else BONE)

func _machine_tabs(x:float,y:float,book:Book)->void:
	var tabs:=["Моя машина","По нам   "+str(book.incoming.size()),"По целям   "+str(book.outgoing.size())]
	for i in 3:
		var px:=x+159.*i
		var allow:=i==0 or (i==1 and not book.incoming.is_empty()) or (i==2 and not book.outgoing.is_empty())
		var active:=book.type==i
		var hot:=allow and click("book_"+str(i),px,y,150.,47.)
		if active or hot:block(px,y,150.,47.,Color(BONE,.087))
		if active:block(px,y+44.,150.,3.,FIRE)
		word(px+75.,y+30.,tabs[i],16,GOLD if active or hot else (BONE if allow else Color(SMOKE,.58)),strong,1)

func _explain(x:float,y:float,idx:int,s:Dictionary,record:Dictionary)->void:
	if not record.is_empty():
		_comparison(x,y,idx,record)
		return
	var col:=_gear_color(s,Ops.CELL_NAMES[idx])
	word(x,y+15.,"СОСТОЯНИЕ",14,SMOKE,head)
	word(x-1.,y+55.,Ops.PART_NAMES[idx].to_upper(),29,BONE,display,0,false,364.)
	var state:=_part_state(s,idx)
	if idx<4 and s.crew[idx]>=0:state+="   /   "+_crew_role(s,idx).to_lower()
	if idx==11 and s.blaze>0.:state+="   /   "+_seconds(s.blaze)
	word(x,y+87.,state,19,col,strong,0,false,364.)
	paragraph(x,y+123.,NAMES[idx],17,24.,SOFT,350.)
	if idx==12:word(x,y+197.,"ББ   %d       ОФ   %d"%[s.stock[0],s.stock[1]],17,GOLD,numeric)
	if idx<4 and s.seats_wait>0.:word(x,y+197.,"Смена мест через "+_seconds(s.seats_wait),16,GOLD,strong)
	if not s.live:word(x,y+230.,"Машина покинула бой",18,FAULT,strong)
	elif s.blaze>0.:word(x,y+230.,"F    Потушить пожар",17,FAULT,strong)
	elif not s.faults.is_empty():
		word(x,y+220.,"До восстановления   %.1f с"%s.repair_left,16,GOLD,strong)
		word(x,y+243.,"R    Начать ремонт" if not s.fixing else "R    Отменить ремонт",16,SOFT,f)
	elif idx==2 or idx==9:
		word(x,y+222.,"Перезарядка   %.1f с"%s.cycle,17,GOLD,strong)

func _approach(ray:Vector3)->String:
	# Name the source relative to the hull even in an end-on projection.
	if absf(ray.y)>.707:return "сверху" if ray.y<0. else "снизу"
	var sector:=posmod(roundi(atan2(-ray.x,ray.z)*4./PI),8)
	return ["спереди","спереди справа","справа","сзади справа","сзади","сзади слева","слева","спереди слева"][sector]

func _hit_parts(x:float,y:float,d:Dictionary)->void:
	if not d.frame.live:
		word(x,y,"Цель уже выбыла из боя",16,SOFT,strong)
		return
	var labels:=PackedStringArray()
	for key in d.parts:labels.append(Ops.label(key))
	if d.fire and not "пожар" in d.result.to_lower():labels.append("Пожар")
	if labels.is_empty():labels.append("Без отказов и потерь экипажа")
	# Keep the entire list above the two navigation buttons, including
	# fragments which reach more than one crew station.
	var rows:=PackedStringArray()
	for px in range(16,11,-1):
		rows.clear()
		var line:=""
		for label in labels:
			var next:=line+"  /  "+label if not line.is_empty() else label
			if measure(next,px,strong)>360.:
				rows.append(line)
				line=label
			else:line=next
		rows.append(line)
		var spacing:=ceilf(strong.get_height(px))+1.
		if spacing*rows.size()>72. and px>12:continue
		for j in rows.size():word(x,y+j*spacing,rows[j],px,BONE,strong,0,false,360.)
		break

func _shortcut(box:Rect2,id:String,key:String,label:String,enabled:=true)->void:
	var hot:=enabled and click(id,box.position.x,box.position.y,box.size.x,box.size.y)
	var ink:=GOLD if enabled else Color(SMOKE,.68)
	var right:=id=="older"
	draw_rect(box,Color(GOLD,.14) if hot else Color(BLACK,.34))
	border(box,ink if hot else Color(ink,.68 if enabled else .25),1.4)
	var p:=box.get_center()
	var w:=measure(key,15,numeric)+15.
	var offset:=(box.size.x-w-12.)*.5
	if right:offset=-offset
	cap(p.x-offset-w*.5,p.y+2.,key,ink,w,15)
	p.x+=(w+6.)*(-.5 if right else .5)
	word(p.x,p.y+6.,label,17,BONE if enabled and not hot else ink,strong,1,false,box.size.x-w-25.)

func _round_summary(x:float,y:float,rec:Dictionary,book:Book,s:Dictionary)->void:
	rule(x,y,365.)
	if rec.is_empty():
		word(x,y+32.,"ДОКЛАД ЭКИПАЖА",14,SMOKE,head)
		word(x,y+73.,"В строю "+_strength(s),24,BONE,head)
		var line1:="Огнетушители    %d     /     Дым    %d"%[s.bottles,s.smoke]
		word(x,y+104.,line1,17,SOFT,strong)
		if not book.incoming.is_empty() or not book.outgoing.is_empty():
			paragraph(x,y+161.,["Выбери вкладку вверху, чтобы","проследить попадание и увидеть,","какие узлы и посты оно задело."],16,23.,SMOKE)
		else:
			paragraph(x,y+161.,["В бою открой паузу и нажми X.","Здесь можно изучить последствия","выстрелов с обеих сторон."],16,23.,SMOKE)
		return
	var d:Dictionary=rec.hit
	word(x,y+24.,"ПОПАДАНИЕ  %02d / %02d"%[book.pointer+1,book.records().size()],15,GOLD,numeric,0,false,164.)
	if rec.destroyed:word(x+235.,y+24.,"Выведен из боя",14,FAULT,strong,1,false,128.)
	word(x+362.,y+24.,Ops.clock_text(rec.time),16,BONE,numeric,2,false,58.)
	word(x,y+59.,d.result,22,FIRE if d.through or d.fire or rec.destroyed else BONE,strong,0,false,362.)
	var ammo:="Бронебойный" if rec.ammo==0 else "Фугасный"
	word(x,y+87.,ammo+"   ·   "+_approach(rec.ray),16,SOFT,f,0,false,282.)
	word(x+361.,y+87.,"%d м"%roundi(rec.distance),16,SOFT,numeric,2)
	_hit_parts(x,y+114.,d)
	var can_flip:=book.records().size()>1
	_shortcut(Rect2(x,y+178.,174.,40.),"newer","A ←","Новее",can_flip)
	_shortcut(Rect2(x+190.,y+178.,174.,40.),"older","D →","Ранее",can_flip)
	_shortcut(Rect2(x,y+228.,364.,43.),"replay","ПРОБЕЛ","Повторить след")

func _part_keys(x:float,y:float,book:Book)->void:
	# Reuse the controller's existing part actions for both visible keys.
	_previous_key=Rect2(x,y,53.,29.)
	for i in 2:
		var box:=Rect2(x+i*60.,y,53.,29.)
		var id:="part_"+str(posmod(book.part-1,Ops.CELL_NAMES.size())) if i==0 else "partnext"
		click(id,box.position.x,box.position.y,box.size.x,box.size.y)
		var hot:=box.has_point(cursor)
		draw_rect(box,Color(GOLD,.17) if hot else BLACK)
		border(box,GOLD if hot else Color(GOLD,.76),1.3)
		word(box.get_center().x,y+20.,"W ↑" if i==0 else "S ↓",16,GOLD,numeric,1)
	word(x+123.,y+20.,"Узел",16,BONE,strong)

func _station_list(x:float,y:float,s:Dictionary,rec:Dictionary,focus:int)->void:
	for i in 13:
		var py:=y+i*37.+(39. if i>=4 else 0.)
		if i==0 or i==4:word(x,py-12.,"ЭКИПАЖ" if i==0 else "УЗЛЫ",14,SMOKE,head)
		var part:String=Ops.CELL_NAMES[i]
		var color:=_gear_color(s,part)
		var touched:bool=not rec.is_empty() and part in rec.hit.parts
		var selected:=focus==i
		click("part_"+str(i),x,py,261.,36.)
		if selected:
			wash(Rect2(x,py,261.,36.),Color(GOLD,.21),Color(GOLD,.016))
			block(x,py+2.,2.5,32.,GOLD)
		var p:=Vector2(x+23.,py+18.)
		if i<4:
			station=s
			_crew_marker(p,i,11.)
		else:
			block(p.x-9.,p.y-5.,18.,10.,Color(color,.51))
			border(Rect2(p.x-9.,p.y-5.,18.,10.),color)
		word(x+48.,py+24.,Ops.PART_NAMES[i],17,GOLD if selected else (FAULT if color==FAULT else BONE),strong if selected else f,0,false,182.)
		if touched:diamond(Vector2(x+241.,py+17.),6.,FIRE)
		elif color==FAULT and (rec.is_empty() or _gear_color(rec.hit.frame,part)==FAULT):
			word(x+241.,py+24.,"!",18,FAULT,numeric,1)
		
func xray_box()->Rect2:
	return Rect2(mid.x-344.,mid.y-251.,575.,532.)

func hit(pos:Vector2)->String:
	var id:=super.hit(pos)
	if game and game.screen==Mode.MECHANIC:
		# Multiple presses (or a keyboard change) can precede the next draw.
		var previous:=id.begins_with("part_") and _previous_key.has_point(cursor)
		if previous:
			id="part_"+str(posmod(game.book.part-1,Ops.CELL_NAMES.size()))
			hover=id
		var preview:=id.begins_with("part_") and not previous
		game.book.hover=clampi(int(id.substr(5)),0,12) if preview and not game.section.drag_now else -1
	return id

func focus_part()->int:
	# A keyboard choice clears the preview even if the mouse hasn't moved.
	var book:Book=game.book
	return book.hover if book.hover>=0 and hover.begins_with("part_") else book.part

func _plot(pane:Rect2)->Rect2:
	return game.section.plot_box(pane)

func _hit_trace(view,pane:Rect2,record:Dictionary,age:float)->void:
	_overlays(view,pane,_plot(pane),record.get("hit",{}),age,true)

func _overview(view,pane:Rect2)->void:
	var box:Rect2=view.overview_box(pane)
	var hot:=click("overview",box.position.x,box.position.y,box.size.x,box.size.y)
	var ink:=BONE if hot else GOLD
	draw_rect(box,Color(GOLD,.17) if hot else BLACK)
	border(box,ink,1.5)
	var p:=box.get_center()
	for i in 4:
		var v:=Vector2.RIGHT.rotated(i*PI*.5)
		var u:=v.orthogonal()
		var at:=Vector2(box.position.x+19.,p.y)+(v+u)*7.
		stroke(at,at-u*5.,ink,1.6)
		stroke(at,at-v*5.,ink,1.6)
	word(box.position.x+35.,p.y+5.,"Общий вид",16,ink,strong,0,false,94.)
	word(box.end.x-8.,p.y+5.,"[ПКМ]",14,ink,numeric,2,false,46.)

func _xray(view,pane:Rect2,focus:int,rec:Dictionary,book:Book)->void:
	highlight=focus
	for i in range(-5,6):
		var center:=pane.get_center()+Vector2(i*49.,i*45.)
		stroke(Vector2(center.x,pane.position.y+9.),Vector2(center.x,pane.end.y-9.),Color(BONE,.073))
		stroke(Vector2(pane.position.x+9.,center.y),Vector2(pane.end.x-9.,center.y),Color(BONE,.073))
	if not view.acquired:return
	draw_texture_rect(view.shell.get_texture(),pane,false,Color(1.,1.,1.,.88))
	draw_texture_rect(view.organs.get_texture(),pane,false)
	block(pane.position.x+1.,pane.position.y+1.,pane.size.x-2.,42.,Color(INK,.93))
	block(pane.position.x+1.,pane.end.y-37.,pane.size.x-2.,36.,Color(INK,.93))
	rule(pane.position.x+1.,pane.position.y+43.,pane.size.x-2.)
	rule(pane.position.x+1.,pane.end.y-38.,pane.size.x-2.)
	word(pane.position.x+15.,pane.position.y+27.,"РАЗРЕЗ   /   3D",14,SOFT,head)
	_overview(view,pane)
	var x:=pane.position.x+15.
	var y:=pane.end.y-13.
	var w:=cap(x,y-4.,"ЛКМ",GOLD)
	word(x+w+10.,y,"Потяни для поворота",15,BONE,strong,0,false,188.)
	w=cap(x+259.,y-4.,"Колесо",GOLD)
	word(x+269.+w,y,"Зум",15,BONE,strong)
	word(pane.end.x-16.,pane.end.y-13.,"× %.1f"%view.zoom,15,GOLD,numeric,2)
	_hit_trace(view,pane,rec,book.replay_time)

func inspection()->void:
	var book:Book=game.book
	var x:=mid.x-629.
	var y:=mid.y-357.
	var bay:=x+285.
	var detail:=x+895.
	var focus:=focus_part()
	var rec:=book.current()
	var after:Dictionary=rec.unit if not rec.is_empty() else game.examined()
	var s:Dictionary=rec.hit.plate if not rec.is_empty() else after
	var title:String=Ops.VEHICLES[s.type]+"    "+Ops.NAMES[s.type].to_upper()
	var in_yard:bool=game.previous==Mode.YARD
	block(0.,0.,width,height,Color("0c1413f8"))
	wash(Rect2(0,0,width,height),Color("30413a44"),Color("10141122"),true)
	insignia(Vector2(x+15.,y+15.),15.,FIRE)
	word(x+50.,y+21.,"УСТРОЙСТВО" if in_yard else "ЖУРНАЛ ПОПАДАНИЙ",15,SOFT,head)
	word(x-2.,y+69.,title,37,BONE,display,0,false,372.)
	if not in_yard:
		_machine_tabs(mid.x-219.,y+14.,book)
		if not rec.is_empty():
			diamond(Vector2(detail+8.,y+40.),6.,FIRE)
			word(detail+25.,y+45.,"Этот удар",15,BONE,strong)
			word(detail+147.,y+46.,"!",18,FAULT,numeric)
			word(detail+172.,y+45.,"Повреждено ранее",15,SOFT,strong,0,false,192.)
	else:
		word(x+1258.,y+24.,Ops.WEIGHT[s.type].to_upper(),17,GOLD,head,2)
		word(x+1258.,y+56.,"Экипаж %d     /     Перезарядка %.1f с"%[s.crew.size(),s.cycle],17,BONE,strong,2)
	rule(x,y+86.,1259.)
	_station_list(x,y+127.,after,rec,focus)
	var pane:=xray_box()
	draw_rect(pane,Color("1c2a27"))
	border(pane,Color(TREAD,.44))
	if book.spatial:
		_xray(game.section,pane,focus,rec,book)
	else:
		draw_machine(_plot(pane),s,book.profile,true,focus,rec.get("hit",{}),book.replay_time)
		word(bay+15.,y+135.,"СБОКУ" if book.profile else "СВЕРХУ",14,SOFT,head)
		word(bay+559.,y+135.,"БАШНЯ %03d°"%posmod(roundi(-rad_to_deg(s.turn)),360),15,BONE,numeric,2)
		word(bay+15.,y+620.,"ОРУДИЕ %+.1f°"%rad_to_deg(s.lift),15,SOFT,numeric)
		if not rec.is_empty():
			_entry_marker({"edge":false,"entry":Vector2(bay+432.,y+615.)})
			word(bay+559.,y+620.,"Точка удара",15,BONE,strong,2)
	_explain(detail,y+111.,focus,after,rec)
	_round_summary(detail,y+369.,rec,book,after)
	rule(x,y+657.,1259.)
	button(x,y+677.,239.,51.,"back","НАЗАД","X",true)
	cap(x+134.,y+704.5,"ESC",BLACK)
	button(bay,y+677.,243.,51.,"side","Вид сверху" if book.profile else "Вид сбоку","Z")
	button(bay+271.,y+677.,269.,51.,"spaceview","Схема" if book.spatial else "3D-разрез","G")
	_part_keys(x+93.,y+94.,book)
	if in_yard:button(x+1003.,y+677.,256.,51.,"model","Другой танк","TAB")
	else:button(detail,y+677.,364.,51.,"booknext","Сменить вкладку","TAB")
