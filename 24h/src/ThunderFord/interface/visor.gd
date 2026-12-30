extends "res://interface/inspection.gd"
## Optic and third-person sight. All range marks take their direction from the camera.
const Impact=preload("res://forces/impact.gd")
const RANGE_TIPS:=["Сведи кольца · ","1 ББ  2 ОФ"," · После попадания ","Esc → X → «По целям»"," · ","H"," Скрыть"]
const DRIVE_TIPS:=["WASD"," Движение  ·  ","ПКМ"," Прицел  ·  ","ЛКМ"," Выстрел  ·  ","M"," Карта без паузы  ·  ","H"," Скрыть"]
const OPTIC_TIPS:=["Колесо"," Масштаб  ·  ","V"," Поправка  ·  ","C"," Удерживай для обзора  ·  ","ПКМ"," Выйти  ·  ","H"," Скрыть"]
const LOOK_TIPS:=["Отпусти ","C"," для наведения  ·  ","M"," Карта без паузы  ·  ","H"," Скрыть"]
# The only persistent graphics are the two existing optical gradients and
# these immutable outlines. All instruments are in the shared page coordinates.
const AMBER:=Color("ffc354")
const READY:=Color("a7e6c4")
const HALO:=Color("07100ecd")
const FACE:=Color("f8f1dc")
const WATER_NOTICE:=1.5 # Advisory depth only. The simulation owns flood time.
const FLOOD_SECONDS:=10.0
const KEYS:=["1","2","Q","F"]
const SUPPLIES:=["ББ","ОФ","Дым","Тушить"]
const CARDINAL:=["С","СВ","В","ЮВ","Ю","ЮЗ","З","СЗ"]
var _hull_outline:=PackedVector2Array([Vector2(-21,-44),Vector2(-15,-51),Vector2(15,-51),Vector2(21,-44),Vector2(21,49),Vector2(17,55),Vector2(-17,55),Vector2(-21,49),Vector2(-21,-44)])
var _turret_outline:=PackedVector2Array([Vector2(-17,-9),Vector2(-10,-18),Vector2(10,-18),Vector2(17,-9),Vector2(19,10),Vector2(12,19),Vector2(-12,19),Vector2(-19,10),Vector2(-17,-9)])
var _ap_nose:=PackedVector2Array([Vector2(6,-6),Vector2(15,-5),Vector2(24,-3),Vector2(32,0),Vector2(24,3),Vector2(15,5),Vector2(6,6),Vector2(6,-6)])
var _he_nose:=PackedVector2Array([Vector2(-1,-7),Vector2(12,-7),Vector2(18,-6),Vector2(26,-2.5),Vector2(26,2.5),Vector2(18,6),Vector2(12,7),Vector2(-1,7),Vector2(-1,-7)])
const REPAIR_SPEED_LIMIT:=.24 # Vehicle.cooldown starts work below this speed.
var compact_score:=FontVariation.new()
var vignette:GradientTexture2D
var field_glass:GradientTexture2D

func _ready()->void:
	super._ready()
	compact_score.base_font=f
	compact_score.spacing_glyph=-1
	compact_score.variation_transform=Transform2D(Vector2(.91,0.),Vector2.DOWN,Vector2.ZERO)
	vignette=_gradient(PackedFloat32Array([.0,.31,.55,.74,.94,1.]),PackedColorArray([Color(0.,0.,0.,0.),Color(0.,0.,0.,0.),Color(.03,.02,.015,.044),Color(.05,.037,.024,.106),Color(.026,.026,.024,.195),Color(.019,.021,.018,.23)]))
	field_glass=_gradient(PackedFloat32Array([0.,.48,.69,.834,.911,.955,.964,1.]),PackedColorArray([Color(.14,.28,.2,.025),Color(.16,.26,.19,.037),Color(.07,.124,.084,.073),Color(.013,.035,.029,.17),Color(.02,.035,.03,.35),Color(.009,.018,.016,.67),Color(.012,.019,.018,.94),Color(.012,.019,.018,.97)]))

func _gradient(offsets:PackedFloat32Array,inks:PackedColorArray)->GradientTexture2D:
	var ramp:=Gradient.new()
	ramp.offsets=offsets
	ramp.colors=inks
	var pic:=GradientTexture2D.new()
	pic.gradient=ramp
	pic.width=768
	pic.height=768
	pic.fill=GradientTexture2D.FILL_RADIAL
	pic.fill_from=Vector2(.5,.5)
	pic.fill_to=Vector2(1.,.5)
	return pic

func _draw()->void:
	if not game or not game.ready_for_input:return
	begin_page()
	match game.screen:
		Mode.YARD:yard()
		Mode.SORTIE:
			if game.planning:
				battle_map()
				_water(game.units[0],true)
			else:_instruments()
		Mode.BREAK:pause_menu()
		Mode.RESULT:record_card()
		Mode.OPTIONS:settings()
		Mode.KEYS:help_page()
		Mode.MECHANIC:inspection()
		Mode.BRIEF:battle_map()
		Mode.RECORD:career()
	if not game.prompt.is_empty():confirmation()
	if game.cfg.show_fps:
		block(width-107.,6.,101.,24.,Color(BLACK,.78))
		word(width-15.,23.,"%d FPS"%Engine.get_frames_per_second(),16,LIME,numeric,2)
	
func to_screen(p:Vector3)->Vector2:
	var cam:Camera3D=game.camera
	if cam.is_position_behind(p):return Vector2.INF
	return cam.unproject_position(p)*Vector2(width,height)/cam.get_viewport().get_visible_rect().size

func _hair(a:Vector2,b:Vector2,tint:Color,weight:=1.4)->void:
	stroke(a,b,HALO,weight+2.)
	stroke(a,b,tint,weight)

func _heading_ticks(view:float)->void:
	var degrees:=fposmod(-rad_to_deg(view),360.)
	var first:=floori(degrees/5.)
	for i in range(first-9,first+11):
		var x:=mid.x+(i*5.-degrees)*5.04
		var a:=1.-smoothstep(165.,241.,absf(mid.x-x))
		if a<.02:continue
		var d:=posmod(i*5,360)
		if d%15==0 and a>.35:
			var label:String=CARDINAL[d/45] if d%45==0 else str(d)
			word(x,29.,label,16,Color(FACE,a),numeric,1,true)
		var p:=Vector2(x,36.)
		_hair(p,p+Vector2.DOWN*(12. if d%15==0 else 6.),Color(FACE,a),1.4)
	var tip:=Vector2(mid.x,44.)
	poly(PackedVector2Array([tip,tip+Vector2(-5,10),tip+Vector2(5,10)]),AMBER)
	word(mid.x,73.,"%03d°"%posmod(roundi(degrees),360),17,AMBER,numeric,1,true)

func _bearing_arrow(p:Vector3,caption:String,ink:Color,side:=false)->void:
	var pos:=to_screen(p)
	var inner:=Rect2(116.,184.,width-232.,height-431.)
	var angle:float=atan2(-(p.x-game.camera.global_position.x),-(p.z-game.camera.global_position.z))
	var offset:=wrapf(angle-game.rig.pan,-PI,PI)
	var inside:=pos.is_finite() and inner.has_point(pos)
	if inside:
		pos.y=clampf(pos.y-39.,inner.position.y,inner.end.y)
		if absf(pos.x-mid.x)<100. and absf(pos.y-mid.y)<148.:
			pos.y=mid.y-137.
			if side:pos.x=mid.x+124.
	else:
		pos=Vector2(width-115. if offset<0 else 115.,mid.y-52.+(93. if side else 0.))
		var d:=Vector2.RIGHT*(1. if offset<0 else -1.)
		var tip:=pos+d*28.
		for signum in [-1.,1.]:stroke(tip,tip-d*11.+Vector2.UP*signum*8.,ink,2.5)
	diamond(pos,12.,Color(INK,.89))
	diamond(pos,12.,ink,false)
	word(pos.x,pos.y+5.,caption,14,ink,numeric,1)
	var dist:Vector3=game.units[0].pose.origin
	word(pos.x,pos.y-19.,"%d м"%roundi(dist.distance_to(p)),15,ink,numeric,1,true)
	
func _markers(optic:bool)->void:
	var state:Dictionary=game.stats
	var player:Dictionary=game.units[0]
	if not optic:
		if game.cfg.mission!=3 and player.p.distance_to(state.objective)>state.radius:
			var target:Vector2=state.objective
			_bearing_arrow(Vector3(target.x,game.land.height(target)+2.,target.y),str(state.step+1),GOLD)
		if game.chart.marker.is_finite() and game.chart.marker.distance_to(state.objective)>9.:
			var plot:Vector2=game.chart.marker
			_bearing_arrow(Vector3(plot.x,game.land.height(plot)+1.,plot.y),Sheet.cell(plot),TRACE,true)
	for u in game.units:
		if u.id==0 or not u.active or not u.live:continue
		if u.team==1 and (not u.seen or optic):continue
		var pos:=to_screen(u.pose.origin+Vector3.UP*3.79)
		if not pos.is_finite() or not page.grow(-81.).has_point(pos):continue
		if optic and pos.distance_to(mid)>height*.445:continue
		var own:bool=u.team==0
		var c:=friend if own else enemy
		var d:float=game.units[0].p.distance_to(u.p)
		if own:
			disk(pos,6.,INK)
			disk(pos,4.5,c)
			if not optic and pos.distance_to(mid)>109.:word(pos.x,pos.y-12.,"Ведомый",14,c,strong,1,true)
		elif pos.distance_to(mid)>31.:
			var r:=6. if d<200. else 4.5
			for j in [-1.,1.]:
				var end:Vector2=pos+Vector2(j*r,-r*.71)
				stroke(pos,end,INK,4.)
				stroke(pos,end,c,2.)
	if game.book.hit_age<2.57:
		var d:float=wrapf(game.rig.pan-game.book.hit_heading,-PI,PI)
		var a:=d-PI*.5
		var tint:=Color(FAULT,1.-smoothstep(.68,2.55,game.book.hit_age))
		ring(mid,133.,tint,3.,a-.19,a+.19)
		diamond(mid+Vector2.RIGHT.rotated(a)*133.,6.,tint)

func _lens_cover()->void:
	var r:=minf(height*.633,width*.48)
	var pane:=Rect2(mid-Vector2.ONE*r,Vector2.ONE*2.*r)
	if pane.position.x>0.:
		block(.0,0.,pane.position.x+1.,height,Color(.011,.02,.018,.965))
		block(pane.end.x-1.,0.,pane.position.x+1.,height,Color(.011,.02,.018,.965))
	if pane.position.y>0.:
		block(0.,.0,width,pane.position.y+1.,INK)
		block(0.,pane.end.y-1.,width,pane.position.y+1.,INK)
	draw_texture_rect(field_glass,pane,false)
	ring(mid,r*.956,Color(GOLD,.21),1.5)
	
func _cross_line(a:Vector2,b:Vector2,s:=1.)->void:
	stroke(a,b,Color(BONE,.59),s+1.35)
	stroke(a,b,Color(BLACK,.91),s)
	
func _glass_scale()->void:
	for side in [-1.,1.]:
		_cross_line(mid+Vector2(side*19.,0.),mid+Vector2(side*256.,0.))
		for i in range(1,13):
			var pos:=mid+Vector2(side*(23.+i*18.),0.)
			var length:=8. if i%3==0 else 4.
			_cross_line(pos-Vector2.UP*length,pos+Vector2.UP*length)
			if i%3==0:word(pos.x,pos.y-16.,str(i/3),13,BONE,numeric,1,true)
		_cross_line(mid+Vector2(0,-6.),mid+Vector2(6.*side,2.),1.5)
		_cross_line(mid+Vector2(10.*side,-4.),mid+Vector2(10.*side,4.))
	_cross_line(mid+Vector2(0.,22.),mid+Vector2(0.,173.))
	for j in range(1,8):
		var w:=9. if j%2==0 else 4.
		var dy:=25.+j*12.+j*j*1.08
		_cross_line(mid+Vector2(-w,dy),mid+Vector2(w,dy))
	_cross_line(mid+Vector2(0.,-31.),mid+Vector2(0.,-91.))
	disk(mid,1.91,Color("d65627"))

func _ally_in_sight()->bool:
	var rig=game.rig
	var origin:Vector3=rig.ray_origin
	for v in game.sim.vehicles:
		if v.id==0 or v.team!=0 or not v.active or not v.live:continue
		# Clip at cover, but don't clip a moving ally to its previous contact point.
		var reach:float=rig.LENGTH if rig.look_contact.get("victim",-1)==v.id else rig.distance+.01
		if not Impact.contact(v,origin,origin+rig.gaze*reach).is_empty():return true
	return false

# The view cross belongs to the camera. The small sight belongs to the bore,
# including parallax at the measured range. A trace hit is not a gun direction.
func _bore(s:Dictionary)->Vector2:
	var reach:=clampf(float(game.rig.distance),8.,650.)
	return to_screen(s.muzzle+s.direction*reach)

func _loaded(s:Dictionary)->float:
	return 1.-clampf(float(s.loading)/maxf(.001,float(s.cycle)),0.,1.)

func _gun_mark(s:Dictionary,optic:bool)->void:
	var p:=_bore(s)
	var tint:=READY if s.ready else AMBER
	var blocked:bool=s.stun>.01 or s.fixing or s.crew[1]<0 or s.faults.has("gun") or s.faults.has("breech")
	if blocked:tint=enemy
	var radius:=minf(height*.38,width*.34)
	var safe:=Rect2(mid-Vector2(width*.29,radius*.72),Vector2(width*.58,radius*1.44))
	if game.field_panel:
		safe.position.x=440.
		safe.size.x=width*.79-440.
	if not p.is_finite() or not safe.has_point(p) or (optic and p.distance_to(mid)>radius):
		var v:=p-mid
		if not p.is_finite():
			var axis:Vector3=game.camera.global_basis.transposed()*s.direction
			v=Vector2(axis.x,-axis.y)
			if v.length_squared()<.0001:v=Vector2.DOWN
		var unit:=v.normalized()
		var dx:=safe.end.x-mid.x if unit.x>0. else mid.x-safe.position.x
		var extent:=minf(dx/maxf(.001,absf(unit.x)),safe.size.y*.5/maxf(.001,absf(unit.y)))
		var edge:=mid+unit*(minf(radius,extent) if optic else extent)
		for signum in [-1.,1.]:_hair(edge,edge-unit*10.+unit.orthogonal()*signum*6.,tint,2.)
		return
	var r:=9. if optic else 10.
	var spread:=clampf(game.rig.drift*height/(2.*tan(deg_to_rad(game.camera.fov*.5))),0.,28.)
	ring(p,r,HALO,3.6)
	ring(p,r,tint,1.65)
	for signum in [-1.,1.]:
		if spread>4.:
			var side:float=0. if signum>0. else PI
			ring(p,r+spread,Color(tint,.78),1.55,side-.33,side+.33)
		if blocked:
			_hair(p+Vector2(-4,-4.*signum),p+Vector2(4,4.*signum),tint)
		elif not optic or p.distance_squared_to(mid)>16.:
			_hair(p+Vector2(0,-2.5),p+Vector2(4.*signum,2.),tint,1.5)

func _sight(optic:bool)->void:
	var rig=game.rig
	var vehicle:Dictionary=game.units[0]
	var target:Dictionary=rig.look_contact
	var impact:Dictionary=rig.impact_pred
	if optic:_glass_scale()
	else:
		for dir in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
			_hair(mid+dir*7.,mid+dir*17.,FACE,1.9)
		disk(mid,2.15,HALO)
		disk(mid,1.15,FACE)
	_gun_mark(vehicle,optic)
	if vehicle.loading>0.:
		var radius:=30. if not optic else 25.
		var start:=-PI*.5
		var stop:=start+TAU*_loaded(vehicle)
		ring(mid,radius,HALO,4.8)
		ring(mid,radius,Color(BONE,.37),1.25)
		ring(mid,radius,AMBER,3.,start,stop)
		disk(mid+Vector2.RIGHT.rotated(stop)*radius,2.2,AMBER)
		var seconds:=ceilf(vehicle.loading*10.)*.1
		word(mid.x-48.,mid.y+(83. if optic else 39.),("%.1f с"%seconds).replace(".",","),16,AMBER,numeric,2,true)
	if rig.free or rig.easing>.01:
		word(mid.x,mid.y-85.,"СВОБОДНЫЙ ОБЗОР",15,GOLD,head,1,true)
		return
	# Keep the ballistic point only for unobscured terrain or cover.
	var smoke:bool=target.get("kind","")=="smoke"
	if not smoke and not impact.is_empty() and int(impact.get("victim",-1))<0:
		var spot:=to_screen(rig.predicted)
		if spot.is_finite() and spot.distance_to(mid)<height*.23 and spot.distance_squared_to(mid)>25.:
			disk(spot,2.7,HALO)
			disk(spot,1.65,FACE)
	var dist:=int(roundf(rig.distance))
	var range_label:="—" if dist>930 or target.get("kind","")=="" else ("%d м"%dist)
	if smoke:range_label="Дым"
	if optic:
		word(mid.x+47.,mid.y+59.,range_label,19,BONE,numeric,0,true)
		var sel:="АВТО" if rig.range_auto else "%d м"%roundi(rig.zero)
		word(mid.x-47.,mid.y+59.,sel,16,GOLD,numeric,2,true)
		word(mid.x,mid.y-124.,"× %.1f"%rig.magnification(),15,BONE,numeric,1,true)
	else:
		word(mid.x+49.,mid.y+32.,range_label,17,FACE,numeric,0,true)

	if _ally_in_sight():
		var warning:="СОЮЗНИК В ПРИЦЕЛЕ"
		var w:=measure(warning,16,head)+24.
		block(mid.x-w*.5,mid.y-116.,w,25.,Color(INK,.9))
		rule(mid.x-w*.5,mid.y-116.,w,friend)
		word(mid.x,mid.y-98.,warning,16,friend,head,1)
	var obstacle:bool=impact.get("kind","") in ["stone","metal","wood","glass"]
	var close_range:float=impact.get("distance",999.)
	if not smoke and obstacle and close_range<45. and close_range+14.<rig.distance and impact.get("victim",-1)==-1 and absf(angle_difference(vehicle.yaw+vehicle.turn,rig.target_angles.x))<.017:
		word(mid.x,mid.y+104.,"На пути преграда",15,GOLD,strong,1,true)
	if rig.flash_t>0.:
		var a:float=rig.flash_t/.145*.177
		block(0.,0.,width,height,Color(1.,.8,.52,a))
		
func _range_progress(s:Dictionary,x:float,y:float)->void:
	var limit:=minf(454.,mid.x-282.-x)
	var score:="%s %d / %s %d"%[HIT_LABEL,s.hits,KILL_LABEL,s.kills]
	var face:Font=compact_score if measure(score,14,strong)>limit else strong
	word(x,y,score,17,GOLD,face,0,true,limit)
	if not game.cfg.hints:return
	var next:="ПКМ   Выйти    ·    ЛКМ   Выстрел" if game.rig.scope>0 else "ПКМ   Прицел    ·    ЛКМ   Выстрел"
	var book:Book=game.book
	if game.rig.free:next="Отпусти C для наведения"
	elif not book.outgoing.is_empty():
		next="Удерживай ЛКМ для серии выстрелов"
		if book.reveal>=.04:
			next="Разбери попадание через паузу" if book.outgoing[0].hit.frame.live else "Остов не в счёт. Выбери другую цель."
	elif s.shots>0 and s.hits==0 and game.sim.shells.is_empty():
		# An airborne round or a hit on a wreck isn't a miss.
		next="Мимо. Дай орудию навестись."
	word(x,y+25.,next,16,BONE,strong,0,true,limit)

func _task()->void:
	var s:Dictionary=game.stats
	var mission:int=game.cfg.mission
	var x:=80.
	var title:String=Ops.MODES[mission].to_upper()
	var index:=str(s.wave if mission==1 else s.step+1)
	var color:=AMBER
	var progress:=clampf(float(s.progress),0.,1.)
	var text:=""
	if mission==3:
		index="П"
	elif mission==1:
		text="Волна %d из %d   /   %s"%[s.wave,s.waves,Ops.clock_text(s.remaining,true)]
		if progress>0.:
			text="Волна %d   /   Захват врагом  %d %%   /   %s"%[s.wave,roundi(progress*100.),Ops.clock_text(s.remaining,true)]
			color=enemy
	else:
		var d:float=game.units[0].p.distance_to(s.objective)
		if d>s.radius:text="%s     %d м"%[s.goal_name,roundi(d)]
		elif s.contested:
			text="Противник на рубеже"
			color=enemy
		else:
			text="Захват   %d %%"%roundi(progress*100.)
			color=READY
	var pin:=Vector2(44.,44.)
	diamond(pin,19.,Color(INK,.65))
	diamond(pin,18.,color,false)
	word(pin.x,pin.y+6.,index,18,color,numeric,1,true)
	_hair(Vector2(71,24),Vector2(71,68),Color(BONE,.8),1.)
	word(x+4.,42.,title,21,FACE,head,0,true,328.)
	var line_y:=45. if game.cfg.show_fps else 35.
	word(width-35.,line_y+6.,Ops.clock_text(s.clock),18,FACE,numeric,2,true)
	word(width-35.,line_y+32.,"Esc   Пауза",16,BONE,strong,2,true)
	if mission==3:
		_range_progress(s,32.,84.)
		return
	word(x+4.,67.,text,17,FACE if color==AMBER else color,strong,0,true,minf(373.,mid.x-336.))
	# Three separately filled spans describe the raid's three capture points.
	var spans:=3 if mission==2 else 1
	var w:=228./spans
	for i in spans:
		var u:=1. if i<s.step else (progress if i==s.step else 0.)
		var a:=Vector2(x+4.+i*(w+6.),83.)
		_hair(a,a+Vector2.RIGHT*w,Color(FACE,.72),1.5)
		block(a.x,a.y-1.5,w*u,3.,color)
		var divisions:=20 if spans==1 else 5
		for j in range(divisions+1):
			var tick:=a+Vector2.RIGHT*w*j/divisions
			var half:=4. if j%5==0 else 2.4
			stroke(tick+Vector2.UP*half,tick+Vector2.DOWN*half,FACE,1.1)

# Display-only speed bands in km/h. No simulated gearbox or speed changes.
func _drive_gear(speed:float)->String:
	var kph:=roundi(speed*3.6)
	if kph<0:return "R"
	if kph==0:return "N"
	if kph<8:return "1"
	if kph<16:return "2"
	if kph<25:return "3"
	if kph<35:return "4"
	return "5"

func _local(p:Vector2,rotation:=0.)->void:
	draw_set_transform(p*scale_px,rotation,Vector2.ONE*scale_px)

func _module(s:Dictionary,key:String,good:Color)->Color:
	if s.faults.has(key) or (key=="fuel" and s.blaze>0.):return enemy
	return good

func _chassis(s:Dictionary,p:Vector2)->void:
	var az:=wrapf(float(game.rig.pan)-s.yaw,-PI,PI)
	var turn:=wrapf(-float(s.turn),-PI,PI)
	_local(p,az)
	# Hull and turret are independently oriented relative to the camera.
	# The arc shows their signed angular separation even in free look.
	var pivot:=Vector2.ZERO
	var end:=maxf(1.12,turn)
	var start:=minf(-1.12,turn)
	ring(pivot,82.,HALO,3.6,start-PI*.5,end-PI*.5)
	ring(pivot,82.,BONE,1.3,start-PI*.5,end-PI*.5)
	ring(pivot,82.,AMBER,2.5,minf(.0,turn)-PI*.5,maxf(.0,turn)-PI*.5)
	for i in range(-6,7):
		var n:=Vector2.UP.rotated(i*PI/18.)
		stroke(n*78.,n*(88. if i%3==0 else 85.),FACE,1.3)
	poly(_hull_outline,Color(INK,.81))
	draw_polyline(_hull_outline,BONE,1.65,true)
	for j in 2:
		var signum:=j*2.-1.
		var x:=signum*28.
		var tread:=_module(s,"left" if j==0 else "right",READY)
		var track:=Rect2(x-5.6,-50.,11.2,102.)
		draw_rect(track,HALO)
		border(track,tread,1.4)
		for i in 10:
			block(x-4.,-48.+10.*i,8.,8.,Color(tread,.78))
		if tread==enemy:
			block(x-7.,-10.,14.,20.,INK)
			for k in [-1.,1.]:stroke(Vector2(x-6.,k*7.),Vector2(x+6.,-k*7.),enemy,2.5)
		var fan:=Vector2(signum*9.,38.)
		var motor:=_module(s,"motor",BONE)
		ring(fan,7.4,motor,1.5)
		for i in range(-1,2):
			var d:=Vector2(i*3.,0.)
			stroke(fan+d+Vector2.UP*5.,fan+d+Vector2.DOWN*5.,motor,1.)
		stroke(Vector2(signum*17.,23.),Vector2(signum*17.,29.),_module(s,"fuel",READY),3.)
	border(Rect2(-13,-45,26,9),_module(s,"gear",BONE),1.65)
	for i in range(-2,3):
		stroke(Vector2(i*5.,22.),Vector2(i*5.,27.),_module(s,"rack",BONE),2.7)
	_local(p,az+turn)
	poly(_turret_outline,STEEL)
	draw_polyline(_turret_outline,FACE,1.4,true)
	ring(pivot,15.,_module(s,"ring",BONE),2.)
	var gun:=_module(s,"gun",FACE)
	block(-3.,-69.,6.,66.,INK)
	border(Rect2(-2.6,-68,5.2,63),gun,1.6)
	block(-4.,-70.,8.,3.,gun)
	border(Rect2(-5.,-7.,10.,11.),_module(s,"breech",READY),1.9)
	poly(PackedVector2Array([Vector2(-5,-77),Vector2(0,-88),Vector2(5,-77)]),AMBER)
	_local(Vector2.ZERO)

func _dial(s:Dictionary)->void:
	var p:=Vector2(114.,height-102.)
	_chassis(s,p)
	var x:=220.
	_hair(Vector2(x-15.,height-163.),Vector2(x-15.,height-40.),Color(BONE,.78),1.)
	word(x,height-149.,Ops.VEHICLES[s.type],18,FACE,head,0,true)
	_key_tag(Vector2(x+106.,height-156.),"X",BONE)
	var speed:="%d"%roundi(s.speed*3.6)
	var w:=word(x,height-109.,speed,42,FACE,display,0,true,79.)
	word(x+w+8.,height-111.,"км/ч",16,FACE,strong,0,true)
	word(x+2.,height-85.,_drive_gear(s.speed),19,AMBER,head,0,true)
	var degrees:=roundi(rad_to_deg(wrapf(-float(s.turn),-PI,PI)))
	var axis:=Vector2(x+49.,height-91.)
	ring(axis,5.,BONE,1.4)
	_hair(axis,axis+Vector2.UP.rotated(-s.turn)*10.,BONE,1.7)
	word(x+118.,height-85.,("%+d°"%degrees) if degrees else "0°",16,BONE,numeric,2,true)
	_hair(Vector2(x,height-78.),Vector2(x+119.,height-78.),Color(BONE,.66),1.)
	station=s
	for i in 4:
		var mark:=Vector2(x+9.+i*33.,height-64.)
		var tint:=_gear_color(s,"crew"+str(i))
		if tint==FAULT:tint=enemy
		elif tint==CREW_TINT:tint=READY
		disk(mark,8.,HALO)
		ring(mark,6.7,tint,1.25)
		if s.crew[i]<0:stroke(mark+Vector2(-5,5),mark+Vector2(5,-5),tint,2.)
		else:disk(mark,4.,tint)
		word(mark.x,height-42.,Ops.STATIONS[i],14,tint if s.crew[i]!=i else FACE,head,1,true)

func _tips(parts:Array,first_key:int)->void:
	# Measure the actual runs, including spaces at a colour boundary.
	var px:=16
	var span:=0.
	while true:
		span=0.
		for part in parts:span+=measure(part,px,strong)
		if span<=width-720. or px<=14:break
		px-=1
	var x:=mid.x-span*.5
	for i in parts.size():
		x+=word(x,height-17.,parts[i],px,GOLD if i%2==first_key else BONE,strong,0,true)

func _condition(s:Dictionary)->bool:
	# One priority slot. Keep the action fixed as the tenths tick down.
	var title:=""
	var seconds:=0.
	var key:=""
	var action:=""
	var tint:=GOLD
	var danger:=Color("ff976e") if not game.cfg.colourblind else enemy
	if s.blaze>0.:
		title="ПОЖАР"
		seconds=s.blaze
		tint=danger
		if s.bottles>0:
			key="F"
			action="Потушить"
		else:action="Нет огнетушителей"
	elif s.fixing:
		title="РЕМОНТ"
		seconds=s.repair_left
		if absf(s.speed)>=REPAIR_SPEED_LIMIT:
			title="ОСТАНОВКА"
			seconds=0.
		key="R"
		action="Отменить ремонт"
	elif not s.faults.is_empty():
		title=Ops.label(str(s.faults.keys()[0])).to_upper()
		tint=danger
		if absf(s.speed)>=REPAIR_SPEED_LIMIT:action="Остановись и нажми R"
		else:
			key="R"
			action="Начать ремонт"
	elif s.seats_wait>0.:
		title="СМЕНА МЕСТ"
		seconds=s.seats_wait
		key="X"
		action="Закрыть схему" if game.field_panel else "Экипаж и узлы"
	elif s.stun>0.:
		title="ОГЛУШЕНИЕ"
		seconds=s.stun
		action="Огонь недоступен"
	else:return false
	var x:=mid.x-245.
	var y:=height-149.
	block(x,y,490.,41.,Color(BLACK,.71))
	block(x,y,4.,41.,tint)
	word(x+17.,y+27.,title,18,tint,head,0,true,142. if seconds>0. else 210.)
	if seconds>0.:
		var time:=("%.1f с"%(ceilf(seconds*10.)*.1)).replace(".",",")
		word(x+230.,y+27.,time,17,BONE,numeric,2,true,69.)
	block(x+244.,y+7.,1.,27.,Color(BONE,.54))
	var dx:=x+259.
	if not key.is_empty():dx+=cap(dx,y+23.,key,GOLD,34.,16)+11.
	word(dx,y+27.,action,17,BONE,strong,0,true,x+478.-dx)
	return true

func _key_tag(p:Vector2,key:String,c:Color)->void:
	var box:=Rect2(p-Vector2(12,9),Vector2(24,18))
	draw_rect(box,HALO)
	border(box,Color(c,.93),1.25)
	word(p.x,p.y+5.,key,15,c,numeric,1)

# Both cartridges face right. Long, tapered AP and the banded HE with
# a short fuse stay distinct when colour cues or labels are unavailable.
func _cartridge(ap:bool,c:Color)->void:
	var nose:=_ap_nose if ap else _he_nose
	var casing:=Rect2(-29.,-6.5,33. if ap else 26.,13.)
	draw_rect(casing,HALO)
	border(casing,c,1.7)
	block(-32.,-8.5,3.,17.,c)
	block(-26.,-4.5,casing.size.x-5.,9.,Color(c,.78))
	block(-24.,-3.8,casing.size.x-9.,1.7,c)
	poly(nose,Color(INK,.77))
	draw_polyline(nose,c,1.9,true)
	if ap:
		stroke(Vector2(9,-2),Vector2(23,-.3),c,1.8)
	else:
		block(2.,-7.,3.5,14.,c)
		block(7.,-7.,1.5,14.,c)
		block(26.,-2.5,4.,5.,c)

func _canister(c:Color)->void:
	border(Rect2(-23,-7,18,18),c,1.8)
	block(-21.,-5.,14.,14.,Color(c,.72))
	border(Rect2(-20,-11,12,4),c,1.6)
	for puff in [Vector3(1,3,4),Vector3(8,-1,5),Vector3(15,-5,6),Vector3(23,-4,7)]:
		var p:=Vector2(puff.x,puff.y)
		disk(p,puff.z+1.,HALO)
		disk(p,puff.z,Color(c,.86))

func _extinguisher(c:Color)->void:
	ring(Vector2(3,-2),6.,c,1.8,PI,TAU)
	block(-3.,-2.,12.,13.,Color(c,.75))
	border(Rect2(-3,-2,12,13),c,1.6)
	stroke(Vector2(3,-7),Vector2(3,-12),c,2.4)
	stroke(Vector2(3,-12),Vector2(17,-10),c,2.)
	stroke(Vector2(3,-12),Vector2(15,-15),c,1.7)
	draw_polyline(PackedVector2Array([Vector2(2,-11),Vector2(-5,-11),Vector2(-10,-6),Vector2(-13,5)]),c,1.8,true)
	stroke(Vector2(-13,4),Vector2(-15,10),c,4.)
	block(-3.,6.,12.,1.8,INK)

func _supplies(s:Dictionary)->void:
	var practice:bool=game.cfg.mission==3
	for i in 4:
		var x:=mid.x-288.+i*144.
		var y:=height-94.
		var selected:bool=i==s.ammo
		var left:int=s.stock[i] if i<2 else (s.smoke if i==2 else s.bottles)
		var empty:=left<=0 and not (i<2 and practice)
		var c:=AMBER if selected else FACE
		if i>0:_hair(Vector2(x,y+2.),Vector2(x,y+48.),Color(FACE,.61),1.)
		if empty and i>=2:
			word(x+72.,y+15.,"Дымовые шашки" if i==2 else "Огнетушители",15,SOFT,strong,1,true,137.)
		else:
			_key_tag(Vector2(x+29.,y+9.),KEYS[i],c)
			var label:String=SUPPLIES[i]
			if i==2 and game.rig.look_contact.get("kind","")=="smoke":label="Завеса"
			if i==3 and s.blaze>0.:label="Баллон"
			word(x+51.,y+15.,label,17,c,head,0,true,87.)
		var count:="∞" if i<2 and practice else str(left)
		if empty:
			c=SMOKE
			if i>=2:count="Нет"
		elif i==2 and s.smoke_wait>0.:
			count="%d с"%ceili(s.smoke_wait)
		if i==3 and s.blaze>0. and not empty:c=AMBER
		_local(Vector2(x+48.,y+38.))
		match i:
			0,1:_cartridge(i==0,c)
			2:_canister(c)
			3:_extinguisher(c)
		_local(Vector2.ZERO)
		word(x+124.,y+45.,count,22 if i<2 else 19,AMBER if empty else FACE,strong,2,true,48.)
		if selected:
			block(x+14.,y+53.,115.,3.,HALO)
			block(x+14.,y+53.,115.*_loaded(s),3.,AMBER)
	var alert:=_condition(s)
	if not game.cfg.hints:return
	if practice:_tips(RANGE_TIPS,1)
	elif game.rig.free:_tips(LOOK_TIPS,1)
	elif not alert:_tips(OPTIC_TIPS if game.rig.scope>0 else DRIVE_TIPS,0)

func _water(s:Dictionary,on_map:=false)->void:
	# Read seconds accumulated, never advance a second clock in the renderer.
	var depth:=float(s.get("depth",0.0))
	var flood:=float(s.get("flood",0.0))
	if not is_finite(depth):depth=0.
	if not is_finite(flood):flood=0.
	if (depth<WATER_NOTICE and flood<=0.) or not s.get("live",true):return
	var y:=9. if on_map else 95.
	var x:=mid.x-226.
	var urgent:=flood>0. and bool(s.get("flooded",true))
	var recovery:=flood>0. and not urgent
	var c:=enemy if urgent else (TRACE if recovery else AMBER)
	var left:=clampf(FLOOD_SECONDS-flood,0.,FLOOD_SECONDS)
	block(x,y,452.,48.,Color(BLACK,.82))
	block(x,y,4.,48.,c)
	for j in 2:
		var a:=Vector2(x+15.,y+23.+j*7.)
		draw_polyline(PackedVector2Array([a,a+Vector2(6,-4),a+Vector2(12,0),a+Vector2(18,-4),a+Vector2(24,0)]),TRACE,2.,true)
	word(x+52.,y+20.,"ЗАТОПЛЕНИЕ" if urgent else ("ОТКАЧКА ВОДЫ" if recovery else "ГЛУБОКАЯ ВОДА"),17,c,head,0,true)
	word(x+52.,y+40.,"Оставайся на мелководье" if recovery else "Двигайся к берегу",16,FACE,strong,0,true)
	if recovery:block(x+4.,y+46.,448.*flood/FLOOD_SECONDS,2.,c)
	if depth>0.:
		word(x+311.,y+29.,("%.1f м"%depth).replace(".",","),18,TRACE,numeric,2,true,88.)
	if urgent:
		var seconds:=maxf(.1,ceilf(left*10.-.000001)*.1) if left>0. else 0.
		word(x+437.,y+32.,("%.1f с"%seconds).replace(".",","),25,c,numeric,2,true,111.)
		block(x+4.,y+46.,448.*left/FLOOD_SECONDS,2.,c)

func _field_crew(s:Dictionary)->void:
	var y:=mid.y-236.
	var box:=Rect2(29.,y,390.,463.)
	draw_rect(box,Color(INK,.951))
	block(29.,y,390.,2.,FIRE)
	word(46.,y+34.,Ops.VEHICLES[s.type]+"   /   "+Ops.NAMES[s.type].to_upper(),19,GOLD,head)
	word(399.,y+33.,"X   Закрыть",15,SOFT,strong,2)
	rule(47.,y+48.,353.)
	draw_machine(Rect2(42.,y+68.,169.,256.),s,game.book.profile,false)
	for i in 9:
		var key:String=Ops.CELL_NAMES[4+i]
		var tint:=_gear_color(s,key)
		var baseline:=y+89.+26.*i
		var failure:=tint==FAULT
		block(223.,baseline-9.,7.,7.,tint)
		word(239.,baseline,Ops.PART_NAMES[4+i],15,tint if failure else SOFT,strong if failure else f,0,false,148.)
		if failure:word(396.,baseline,"!",16,FAULT,numeric,2)
	rule(47.,y+326.,353.)
	for i in 4:
		var x:=55.+i*89.
		var man:int=s.crew[i]
		word(x+27.,y+356.,Ops.CREW[i],13,SMOKE,strong,1,false,86.)
		_crew_marker(Vector2(x,y+382.),i,9.3)
		word(x+14.,y+387.,Ops.SURNAMES[man] if man>=0 else "Нет",14,_gear_color(s,"crew"+str(i)),strong,0,false,66.)
	word(48.,y+434.,"Z   Вид сверху" if game.book.profile else "Z   Вид сбоку",15,BONE,strong)
	word(399.,y+434.,"Esc → X   Подробнее",15,BONE,strong,2)
	
func _last_strike()->void:
	var journal:Book=game.book
	if journal.reveal<.04 or journal.outgoing.is_empty():return
	var rec:Dictionary=journal.outgoing[0]
	var d:Dictionary=rec.hit
	var y:=96.
	var x:=width-336.
	var guide:bool=game.cfg.mission==3 and game.cfg.hints
	block(x,y,302.,205. if guide else 174.,Color(INK,.95))
	rule(x,y,302.,enemy if d.through else GOLD)
	draw_machine(Rect2(x+7.,y+10.,123.,153.),d.frame,true,false,-1,d,4.45-journal.reveal)
	word(x+140.,y+31.,"ПО ЦЕЛИ   /   "+Ops.VEHICLES[rec.unit.type],15,BONE,head,0,false,153.)
	var loss:bool=rec.destroyed and d.frame.live
	var title:String="Выведен из боя" if loss else ("Пробитие" if d.through else str(d.result).get_slice(" · ",0))
	word(x+140.,y+60.,title,18,enemy if d.through or loss else GOLD,strong,0,false,153.)
	var info:=PackedStringArray()
	if d.fire:info.append("Пожар")
	for key in d.parts:info.append(Ops.label(key))
	if info.is_empty() and d.frame.live:info.append("Без повреждений")
	for j in mini(info.size(),4):word(x+140.,y+86.+j*23,info[j],15,BONE,f,0,false,153.)
	if guide:
		rule(x+12.,y+170.,278.,Color(BONE,.31))
		word(x+15.,y+193.,"W / S",16,GOLD,numeric)
		word(x+79.,y+193.,"Выбор узла в разборе",16,BONE,strong,0,false,211.)

func _driver_message(s:Dictionary)->void:
	if game.message_time<=0.:return
	# The persistent slot already explains these actions from the current
	# snapshot. A transient echo can be obsolete by the very next tick.
	var text:String=game.message
	if s.blaze>0. and (text.begins_with("Пожар!") or text in ["Нет огнетушителей","Экипаж приступил к ремонту","Остановись для ремонта"]):return
	if s.fixing and text in ["Экипаж приступил к ремонту","Остановись для ремонта"]:return
	var w:=minf(490.,measure(text,18,strong)+38.)
	var y:=height-186.
	block(mid.x-w*.5,y-24.,w,35.,Color(BLACK,.91))
	word(mid.x,y,text,18,game.message_tint,strong,1,true,w-26.)
	
func _instruments()->void:
	var s:Dictionary=game.units[0]
	var optic:bool=game.rig.scope>0
	if optic:_lens_cover()
	else:draw_texture_rect(vignette,page,false)
	wash(Rect2(0.,0.,width,111.),Color(.003,.011,.01,.38),Color(.011,.018,.016,0.),true)
	wash(Rect2(0.,height-165.,width,165.),Color(.011,.018,.016,.0),Color(.006,.013,.012,.58),true)
	_heading_ticks(game.rig.pan)
	_markers(optic)
	_sight(optic)
	_task()
	_dial(s)
	_supplies(s)
	miniature()
	if game.field_panel:_field_crew(s)
	_last_strike()
	_driver_message(s)
	_water(s)
