extends "res://interface/paper.gd"
## Side and plan projections always follow the simulated transforms.
const DRIVE:=Color("81b1a4")
const TREAD:=Color("91a397")
const GUN:=Color("b6aaca")
const CREW_TINT:=Color("87c9cc")
const STEEL:=Color("364540")
const FAULT:=Color("ff7953")
const NAMES:=[
	["Ведёт танк и разворачивает корпус.","Без механика движение невозможно."],
	["Управляет башней и орудием.","Без наводчика стрелять нельзя."],
	["Отвечает за подачу снарядов.","Если место пустует, заряжание","занимает больше времени."],
	["Наблюдает за местностью. Может","заменить выбывшего члена экипажа."],
	["Передаёт тягу на левый борт.","Обрыв ленты лишает машину хода."],
	["Передаёт тягу на правый борт.","Для ремонта нужно остановиться."],
	["Передаёт усилие от двигателя.","При поломке танк теряет ход."],
	["Даёт тягу обеим гусеницам.","При повреждении возможен пожар."],
	["Привод поворачивает башню.","При отказе наводи орудие","разворотом корпуса."],
	["Запирает орудие для выстрела.","При поломке останавливаются","стрельба и заряжание."],
	["Ведёт снаряд при выстреле.","Повреждённое орудие молчит","до окончания ремонта."],
	["Питают двигатель топливом.","Огонь нужно погасить до ремонта."],
	["Хранит запас снарядов. Повреждение","замедляет подачу в орудие.","При детонации выезд завершён."]]
var board:=Rect2()
var detail_view:=false
var station:Dictionary={}
var ruler:=1.
var datum:=Vector2.ZERO
var from_side:=false
var highlight:=-1
var tank_part_points:=PackedVector2Array()
var trace_marks:Dictionary={}
var nameplate:=Rect2()

func _gear_color(s:Dictionary,key:String)->Color:
	if s.faults.has(key) or (key=="fuel" and s.blaze>0.):return FAULT
	match key:
		"motor","gear":return DRIVE
		"ring","breech","gun":return GUN
		"fuel","rack":return GOLD
		"left","right":return TREAD
	if key.begins_with("crew"):
		var idx:=int(key.right(1))
		if s.crew[idx]==-1:return FAULT
		if s.crew[idx]!=idx:return GOLD
	return CREW_TINT
	
func _xy(point:Vector3)->Vector2:
	return datum+ruler*(Vector2(point.z,-point.y) if from_side else Vector2(point.x,point.z))

func _outline(points:Array,fill:Color,tint:Color,bold:=1.3)->void:
	var vertices:=PackedVector2Array()
	for p in points:vertices.append(datum+Vector2(p[0],p[1])*ruler)
	poly(vertices,fill)
	vertices.append(vertices[0])
	draw_polyline(vertices,tint,bold,true)

func _part_box(p:Vector2,half:Vector2,tint:Color,bright:=false)->void:
	var rect:=Rect2(p-half*ruler,half*ruler*2.)
	draw_rect(rect,Color(tint,.53 if bright else .28))
	border(rect,tint,1.6 if bright else 1.)

func _crew_marker(pos:Vector2,idx:int,sz:float)->void:
	var col:=_gear_color(station,"crew"+str(idx))
	disk(pos,sz+1.5,INK)
	disk(pos,sz,Color(col,.24))
	ring(pos,sz,col,1.6)
	if sz>8.:word(pos.x,pos.y+sz*.38,Ops.STATIONS[idx],clampi(roundi(sz*1.17),12,18),col,head,1)
	if station.crew[idx]<0:stroke(pos+Vector2(-.82,.82)*sz,pos+Vector2(.82,-.82)*sz,col,2.)
	
func _track_symbols()->void:
	for j in 2:
		var signum:=j*2.-1.
		var key:String=["left","right"][j]
		var tint:=_gear_color(station,key)
		var stem:=datum+Vector2(1.266*signum,0)*ruler
		_part_box(stem,Vector2(.304,.5*5.65),Color(tint,.69))
		if detail_view:
			var phase:float=fposmod(station.belts[j],.205)
			for i in 27:
				if station.faults.has(key) and i in [9,10,11]:continue
				var p:=stem+Vector2(0,(-2.71+i*.2+phase)*ruler)
				var cross:=Vector2(.267*ruler,0.)
				stroke(p-cross,p+cross,Color(tint,.68),ruler*.106)
				stroke(p-cross+Vector2.UP*.061*ruler,p+cross+Vector2.UP*.061*ruler,Color(INK,.8),.041*ruler)
				block(p.x-.057*ruler,p.y-.039*ruler,.114*ruler,.085*ruler,Color(INK,.61))
		elif station.faults.has(key):
			block(stem.x-.33*ruler,stem.y-ruler,.66*ruler,.65*ruler,BLACK)
		else:
			for i in 14:stroke(stem+Vector2(-.276,-2.44+.37*i)*ruler,stem+Vector2(.276,-2.44+.37*i)*ruler,tint,1.2)

func _turret_shape(heavy:bool)->Array:
	return [[-.66,-1.29],[.66,-1.29],[1.07,-.68],[1.06,.84],[.75,1.33],[-.75,1.33],[-1.06,.84],[-1.07,-.68]] if heavy else [[-.39,-1.24],[.39,-1.24],[.94,-.69],[1.04,.34],[.82,.96],[.42,1.33],[-.42,1.33],[-.82,.96],[-1.04,.34],[-.94,-.69]]

func _profile_turret()->void:
	# Project both flanks of the recorded turret, including when it is
	# turned past 90 degrees. The roof tapers towards the cupola.
	var local:Transform3D=station.pose.affine_inverse()*station.turret
	var wide:bool=station.type==1
	var points:=PackedVector2Array()
	for p in _turret_shape(wide):
		var rim:=Vector3(p[0],0.,p[1])
		points.append(_xy(local*rim))
		points.append(_xy(local*(rim*.93+Vector3.UP*.72)))
		points.append(_xy(local*(rim*.59+Vector3.UP*(1.09 if wide else .98))))
	var hull:=Geometry2D.convex_hull(points)
	poly(hull.slice(0,-1),Color("39483f"))
	draw_polyline(hull,SOFT,1.7,true)

func _plan_body()->void:
	var s:=station
	var parts:Dictionary=s.parts
	var heavy:bool=s.type==1
	_track_symbols()
	_outline([[-.99,-2.63],[-.75,-3.05],[.75,-3.05],[.99,-2.63],[1.,2.65],[.86,3.04],[-.86,3.04],[-1.,2.65]],Color("1e2c29"),TREAD,2. if heavy else 1.2)
	_part_box(_xy(parts.motor),Vector2(.64,.82),_gear_color(s,"motor"),highlight==7)
	var engine:=_xy(parts.motor)
	for i in 6:
		var center:=engine+Vector2(0.,(i-2.5)*ruler*.223)
		for j in [-1.,1.]:
			var v:=Vector2(j*ruler,0.)
			stroke(center+v*.064,center+v*.542,_gear_color(s,"motor"),.091*ruler)
	_part_box(_xy(parts.fuel),Vector2(.135,.66),_gear_color(s,"fuel"),highlight==11)
	_part_box(_xy(parts.gear),Vector2(.804,.271),_gear_color(s,"gear"),highlight==6)
	if detail_view:
		for i in [-1,0,1]:ring(_xy(parts.gear)+Vector2(i*.47*ruler,0.),.155*ruler,_gear_color(s,"gear"),1.5)
		stroke(datum-Vector2(.7,3.)*ruler,datum+Vector2(.7,-3.)*ruler,BONE,(.104 if heavy else .058)*ruler)
	var yaw:float=-s.turn
	var head_center:=_xy(parts.ring)
	var turret:=PackedVector2Array()
	var shape:=_turret_shape(heavy)
	for pt in shape:turret.append(head_center+Vector2(pt[0],pt[1]).rotated(yaw)*ruler)
	poly(turret,Color("344139e0"))
	turret.append(turret[0])
	draw_polyline(turret,Color("b3bfb5"),1.5,true)
	ring(head_center,.936*ruler,_gear_color(s,"ring"),2.15)
	if detail_view:
		for i in 24:
			var dir:=Vector2.RIGHT.rotated(i*TAU/24.+yaw)
			stroke(head_center+dir*.865*ruler,head_center+dir*.95*ruler,_gear_color(s,"ring"),1.4)
	if highlight not in [9,10]:_draw_bore(s)
	var storage:=_xy(parts.rack)
	for i in 4:
		var at:=storage+Vector2(.0,(i-1.5)*ruler*.198)
		stroke(at-Vector2(.21,0.)*ruler,at+Vector2(.204,0.)*ruler,_gear_color(s,"rack"),.125*ruler)
	if highlight in [9,10]:_draw_bore(s)
	if not detail_view:
		for i in 4:_crew_marker(_xy(parts["crew"+str(i)]),i,ruler*.255)

func _draw_bore(s:Dictionary)->void:
	var local:Transform3D=s.pose.affine_inverse()
	var start:=_xy(local*s.gun.origin)
	var end_point:=_xy(local*s.muzzle)
	var breech:=_xy(s.parts.breech)
	var axis:Vector2=_xy(local*(s.gun.origin-s.gun.basis.z))-start
	var c:=_gear_color(s,"gun")
	stroke(start,end_point,INK,ruler*.232)
	stroke(start,end_point,c,ruler*.147)
	if axis.length()>.15*ruler:
		stroke(end_point-axis*.24,end_point,c,ruler*.184)
		stroke(start,start+axis*.371,c,ruler*.262)
		stroke(breech+axis*.51,breech-axis*.45,_gear_color(s,"breech"),ruler*.437)
		if detail_view:stroke(breech+axis*.32,breech-axis*.18,Color(INK,.71),ruler*.26)
	else:
		disk(breech,.23*ruler,_gear_color(s,"breech"))
		disk(end_point,.115*ruler,c)
		disk(end_point,.054*ruler,INK)

func _profile_parts(parts:Dictionary)->void:
	_part_box(_xy(parts.motor),Vector2(.773,.411),_gear_color(station,"motor"),highlight==7)
	_part_box(_xy(parts.gear),Vector2(.412,.174),_gear_color(station,"gear"),highlight==6)
	_part_box(_xy(parts.ring),Vector2(.94,.061),_gear_color(station,"ring"),highlight==8)
	_part_box(_xy(parts.fuel)+Vector2(.66,-.23)*ruler,Vector2(.135,.279),_gear_color(station,"fuel"),highlight==11)
	for i in 6:
		var center:=_xy(parts.rack)+Vector2((i-2.5)*.173,-.11)*ruler
		stroke(center-Vector2(0.,.26)*ruler,center+Vector2(.0,.213)*ruler,_gear_color(station,"rack"),.12*ruler)

func _profile_body()->void:
	var s:=station
	var wide:bool=s.type==1
	var parts:Dictionary=s.parts
	# The two tracks coincide in profile. Honour an explicit selection.
	# Otherwise show the failed flank, including on the small battle card.
	var right:bool=highlight==5 or (highlight!=4 and s.faults.has("right") and not s.faults.has("left"))
	var face:=_gear_color(s,"right" if right else "left")
	_outline([[-3.,-1.02],[-2.55,-1.64],[-1.12,-1.72],[1.5,-1.72],[3.12,-1.35],[2.83,-.42],[-2.34,-.42]],Color("34433e"),TREAD,1.65)
	_profile_turret()
	if not detail_view:_profile_parts(parts)
	_draw_bore(s)
	_outline([[-2.88,-1.08],[-2.51,-1.23],[2.51,-1.2],[2.9,-.85],[2.82,-.52],[2.16,.0],[-2.19,.0],[-2.87,-.57]],Color("101b19c3"),face,2.)
	var n:int=5+s.type
	for i in range(-1,n+1):
		var sprocket:=i<0 or i==n
		var xpos:=(-2.6 if i<0 else 2.6) if sprocket else -2.1+4.2*i/(n-1.)
		var ypos:float=-.795 if sprocket else (-.393 if wide else -.456)-s.springs[i+n if right else i]
		var at:=datum+Vector2(xpos,ypos)*ruler
		var radius:=ruler*(.262 if sprocket else (.37 if wide else .441))
		disk(at,radius,STEEL)
		ring(at,radius,face,1.6)
		if detail_view:
			ring(at,.71*radius,face,1.3)
			for j in 6:disk(at+Vector2.RIGHT.rotated(j*TAU/6.)*(radius*.49),1.63,face)
		disk(at,radius*.235,face)
	if not detail_view:
		for id in 4:
			var loc:=_xy(parts["crew"+str(id)])
			var badge:=datum+Vector2([-2.4,-1.16,-.18,.92][id],-3.46)*ruler
			stroke(badge,loc,Color(_gear_color(s,"crew"+str(id)),.87),1.75)
			disk(loc,3.5,_gear_color(s,"crew"+str(id)))
			_crew_marker(badge,id,ruler*.257)
	else:
		_profile_parts(parts)
		for idx in 2:
			var color:=_gear_color(s,"left" if idx==0 else "right")
			var center:=datum+Vector2(-1.21 if idx==0 else 1.21,.672)*ruler
			for col in 12:
				var v:=center+Vector2((col-5.5)*ruler*.116,0.)
				stroke(v-Vector2(0,.077*ruler),v+Vector2(0,.077*ruler),color,.077*ruler)
			word(center.x,center.y+34.,"ЛЕВАЯ" if idx==0 else "ПРАВАЯ",13,color,head,1)

func _plate_center(i:int)->Vector2:
	var point:Vector3=station.parts[Ops.CELL_NAMES[i]]
	if from_side:
		if i==4 or i==5:return datum+Vector2(-1.21 if i==4 else 1.21,.672)*ruler
		if i==11:return _xy(point)+Vector2(.66,-.23)*ruler
	elif i in [9,12] and _xy(station.parts.breech).distance_to(_xy(station.parts.rack))<40.:
		# Use the back of the block and the aft shells when the traversed
		# breech covers the rack. Only the handles move, never the hit.
		if i==9:return _xy(point).lerp(_xy(station.parts.ring),.86)
		return _xy(point)+Vector2.DOWN*.21*ruler
	if i==8:
		if from_side:
			var step:=.67 if station.parts.breech.z<point.z else -.67
			return _xy(point)+Vector2(step,0.)*ruler
		# Choose a clear tooth on the ring away from the breech and rack.
		var axis:=Vector2(.936,0.).rotated(-station.turn)
		var rack:=_plate_center(12)
		var breech:=_plate_center(9)
		var best:=Vector2.ZERO
		var clearance:=-1.
		for j in 24:
			var at:=_xy(point)+axis.rotated(j*TAU/24.)*ruler
			var gap:=minf(at.distance_to(rack),at.distance_to(breech))
			gap=minf(gap,at.distance_to(_xy(station.parts.left)))
			gap=minf(gap,at.distance_to(_xy(station.parts.right)))
			if gap>clearance:
				clearance=gap
				best=at
		return best
	if i==10:
		var end:Vector3=station.pose.affine_inverse()*station.muzzle
		var base:Vector3=station.pose.affine_inverse()*station.gun.origin
		var p:=_xy(end.lerp(base,.11))
		if from_side and p.distance_to(_xy(base))<.72*ruler:
			p=datum+Vector2(-2.74,-2.58)*ruler
			stroke(_xy(end),p,Color(BONE,.56))
			ring(p,8.,_gear_color(station,"gun"),2.6)
		return p
	return _xy(point)

func _crosses_path(box:Rect2,t:Dictionary)->bool:
	if t.is_empty():return false
	return box.intersects(t.marker) or not crop_line(box,t.start,t.entry).is_empty() or not crop_line(box,t.entry,t.finish).is_empty()

func _clear_badge(home:Vector2,axis:int,lo:float,hi:float)->Vector2:
	home[axis]=clampf(home[axis],lo,hi)
	var local:Transform3D=station.pose.affine_inverse()
	var base:=_xy(local*station.gun.origin)
	var tip:=_xy(local*station.muzzle)
	var best:=home
	var score:=INF
	for n in 41:
		var p:=home
		p[axis]+=ceili(n*.5)*12.*(-1. if n%2 else 1.)
		if p[axis]<lo or p[axis]>hi:continue
		var box:=Rect2(p-Vector2.ONE*26.,Vector2.ONE*52.)
		var cost:=p.distance_to(home)
		if _crosses_path(box,trace_marks):cost+=500.
		if not crop_line(box,base,tip).is_empty():cost+=90.
		if cost<score:
			best=p
			score=cost
			if score==0.:break
	return best

func _crew_badges()->void:
	# Preserve the actual seat dots. Sort their callouts along each margin
	# instead of stacking four full-size picking targets over the mechanism.
	var order:=[0,1,2,3]
	var axis:=0 if from_side else 1
	order.sort_custom(func(a,b):return tank_part_points[a][axis]<tank_part_points[b][axis])
	var last:=[board.position[axis]-24.,board.position[axis]-24.]
	var left:=[0,0]
	for i in 4:left[int(not from_side and tank_part_points[i].x>datum.x)]+=1
	for j in 4:
		var i:int=order[j]
		var loc:=tank_part_points[i]
		var right:=int(not from_side and loc.x>datum.x)
		left[right]-=1
		var badge:=Vector2(datum.x+(-2.45+j*1.38)*ruler,board.position.y+34.)
		if not from_side:badge=Vector2(datum.x+(2.*right-1.)*2.38*ruler,loc.y)
		badge=_clear_badge(badge,axis,last[right]+57.,board.end[axis]-33.-left[right]*57.)
		last[right]=badge[axis]
		var col:=_gear_color(station,Ops.CELL_NAMES[i])
		stroke(badge,loc,BLACK,3.4)
		stroke(badge,loc,Color(col,.91),1.6)
		disk(loc,4.6,INK)
		disk(loc,3.,col)
		tank_part_points[i]=badge
	for i in 4:_crew_marker(tank_part_points[i],i,clampf(ruler*.256,13.,16.))

# Layout is based on the complete trace so the caption stays put on replay.
# Both the lens and the drafting plate project the same hull-space sample.
func _trace_point(view,pane:Rect2,p:Vector3)->Vector2:
	return view.project(p,pane) if view!=null else _xy(p)

func _trace_layout(view,pane:Rect2,clip:Rect2,d:Dictionary,age:float)->Dictionary:
	if d.is_empty():return {}
	var t:=Book.playback(d,age)
	for key in ["start","entry","finish","incoming","tip"]:
		t[key]=_trace_point(view,pane,t[key])
	var spots:=PackedVector2Array()
	for p in d.spots:spots.append(_trace_point(view,pane,p))
	t["spots"]=spots
	var entry:Vector2=t.entry
	var edge:=not clip.grow(-12.).has_point(entry)
	var half:=Vector2(41.,15.) if edge else Vector2(11.,11.)
	var inset:=Rect2(clip.position+half,clip.size-2.*half).grow(-3.)
	var center:=at_edge(inset,entry) if edge else entry
	t["edge"]=edge
	t["marker"]=Rect2(center-half,2.*half)
	t["direction"]=center.direction_to(entry)
	return t

func _ray_line(bound:Rect2,start:Vector2,end:Vector2,color:Color,size:float)->void:
	var piece:=crop_line(bound,start,end)
	if piece.size()!=2:return
	stroke(piece[0],piece[1],Color(BLACK,.88),size+3.)
	stroke(piece[0],piece[1],color,size)
	if size>=2. and (color==GOLD or not bound.has_point(start)) and piece[0].distance_to(piece[1])>36.:
		var dir:=piece[0].direction_to(piece[1])
		var at:=piece[0].lerp(piece[1],.64)
		_arrow(at,dir,8.,BLACK)
		_arrow(at,dir,5.6,color)

func _arrow(p:Vector2,dir:Vector2,r:float,col:Color)->void:
	var base:=p-dir*r*.87
	var wing:=dir.orthogonal()*r*.92
	poly(PackedVector2Array([p+dir*r*1.3,base+wing,base-wing]),col)

func _entry_marker(t:Dictionary)->void:
	if t.edge:
		var box:Rect2=t.marker
		var dir:Vector2=t.direction
		var k:=1. if dir.x>=0. else -1.
		draw_rect(box,INK)
		border(box,BLACK,4.)
		border(box,GOLD,1.6)
		_arrow(box.get_center()+Vector2(k*28.,0.),dir,6.8,GOLD)
		word(box.get_center().x-k*10.,box.get_center().y+5.,"ВХОД",15,GOLD,head,1,false,51.)
	else:
		var p:Vector2=t.entry
		disk(p,10.8,BLACK)
		ring(p,8.6,BONE,2.)
		disk(p,3.8,GOLD)

func _paint_trace(clip:Rect2,t:Dictionary,through:bool,big:bool)->void:
	var cut:=clip.grow(-4.)
	var entry:Vector2=t.entry
	_ray_line(cut,t.start,t.incoming,GOLD,2.7 if big else 1.4)
	if not t.arrived and cut.has_point(t.incoming):disk(t.incoming,3.8 if big else 2.,BONE)
	if t.arrived:
		_ray_line(cut,entry,t.tip,FIRE if through else GOLD,3.1 if big else 1.8)
		if not t.done and cut.has_point(t.tip):disk(t.tip,4. if big else 2.,BONE)
		for i in t.contacts:
			var q:Vector2=t.spots[i]
			if not clip.grow(-7.).has_point(q):continue
			var foot:=Geometry2D.get_closest_point_to_segment(q,entry,t.tip) if entry.distance_to(t.tip)>.1 else entry
			_ray_line(cut,foot,q,GOLD,1.5)
			var r:=5. if big else 2.7
			if big and not t.edge and q.distance_to(entry)<9.:
				ring(entry,12.6,FAULT,2.)
				continue
			disk(q,r+1.6,BLACK)
			ring(q,r,FAULT,2.3 if big else 1.4)
			if big:disk(q,1.65,FIRE)
	# Keep the entry visible even before the projectile reaches it.
	if big:_entry_marker(t)
	elif cut.has_point(entry):
		diamond(entry,4.5,BLACK)
		diamond(entry,3.,BONE)

func _elbow(p:Vector2,box:Rect2)->Vector2:
	var x:=clampf(p.x,box.position.x,box.end.x)
	return Vector2(x+signf(p.x-x)*13.,box.get_center().y)

func _bracket_span(idx:int,r:float,spatial:bool)->Vector2:
	if not spatial and from_side and idx in [4,5]:return Vector2(.75*ruler,12.)
	return Vector2.ONE*r

func _leader_start(p:Vector2,elbow:Vector2,span:Vector2,spatial:bool)->Vector2:
	# Join the ring or bracket at its boundary, leaving its centre clear.
	if spatial:return p.move_toward(elbow,span.x-2.)
	return at_edge(Rect2(p-span,2.*span),elbow)

func _caption_box(clip:Rect2,points:PackedVector2Array,idx:int,r:float,t:Dictionary,spatial:bool)->Rect2:
	var size_px:=Vector2(measure(Ops.PART_NAMES[idx],15,strong)+22.,30.)
	var safe:=clip.grow(-5.)
	var best:=Rect2()
	var cost:=INF
	var p:=points[idx]
	var span:=_bracket_span(idx,r,spatial)
	var bracket:=Rect2(p-span,2.*span).grow(9.)
	var seats:=PackedVector2Array()
	if not spatial:
		for i in 4:seats.append(_xy(station.parts[Ops.CELL_NAMES[i]]))
	for extra in [0.,56.,112.,176.]:
		# If the diagonals and main axes are crowded, try the gaps between
		# them before moving the caption further away from the component.
		for side in [Vector2(-1,1),Vector2(1,1),Vector2(-1,-1),Vector2(1,-1),
			Vector2.DOWN,Vector2.UP,Vector2.LEFT,Vector2.RIGHT,
			Vector2(-.5,1),Vector2(.5,1),Vector2(-.5,-1),Vector2(.5,-1),
			Vector2(-1,.5),Vector2(1,.5),Vector2(-1,-.5),Vector2(1,-.5)]:
			var delta:Vector2=side*(size_px*.5+span+Vector2.ONE*(21.+extra))
			var origin:=p+delta-size_px*.5
			var rect:=Rect2(origin.clamp(safe.position,safe.end-size_px),size_px)
			if rect.intersects(bracket):continue
			var score:float=(extra+origin.distance_to(rect.position))*.01
			if score>=cost:continue
			var elbow:=_elbow(p,rect)
			var tail:=_leader_start(p,elbow,span,spatial)
			if not t.is_empty():
				if rect.grow(6.).intersects(t.marker):continue
				for spot in t.spots:
					if rect.grow(11.).has_point(spot):score+=10.
				if _crosses_path(rect.grow(7.),t):score+=100.
				if not crop_line(t.marker,tail,elbow).is_empty():score+=40.
				if Geometry2D.segment_intersects_segment(tail,elbow,t.start,t.entry)!=null or Geometry2D.segment_intersects_segment(tail,elbow,t.entry,t.finish)!=null:score+=10.
			if score>=cost:continue
			for seat in seats:
				if rect.grow(9.).has_point(seat):score+=7.
			# A free caption can still run its leader through a crew badge.
			for i in 4:
				if i!=idx and Geometry2D.get_closest_point_to_segment(points[i],tail,elbow).distance_to(points[i])<19.:score+=40.
			for i in points.size():
				if rect.grow(22.).has_point(points[i]):score+=40. if i<4 else 3.
			if score<cost:
				best=rect
				cost=score
				if cost==0.:return best
	return best

func _selection(clip:Rect2,points:PackedVector2Array,idx:int,r:float,spatial:bool)->void:
	var p:=points[idx]
	var at_entry:=not trace_marks.is_empty() and p.distance_to(trace_marks.entry)<15.
	if at_entry and spatial:r=maxf(r,29.)
	var span:=_bracket_span(idx,r,spatial)
	var safe:=clip
	if not spatial and from_side:safe=safe.grow_individual(0.,0.,0.,-50.)
	nameplate=_caption_box(safe,points,idx,r,trace_marks,spatial)
	var badge:=not spatial and idx<4
	if nameplate.has_area():
		var tip:=nameplate.get_center()
		tip.x=clampf(p.x,nameplate.position.x,nameplate.end.x)
		var elbow:=_elbow(p,nameplate)
		var tail:=_leader_start(p,elbow,span,spatial)
		for w in [4.,1.8]:
			var ink:=BLACK if w>2. else GOLD
			stroke(tail,elbow,ink,w)
			stroke(elbow,tip,ink,w)
		draw_rect(nameplate,INK)
		border(nameplate,BLACK,4.)
		border(nameplate,GOLD,1.5)
		var c:=nameplate.get_center()
		word(c.x,c.y+5.,Ops.PART_NAMES[idx],15,GOLD,strong,1)
	if not badge and not at_entry:
		disk(p,5.2,BLACK)
		disk(p,3.6,GOLD)
	for j in 4:
		var theta:=j*PI*.5
		for w in [5.,2.5]:
			var ink:=BLACK if w>3. else GOLD
			if spatial:
				ring(p,r,ink,w,theta+.20,theta+1.37)
			else:
				var v:=Vector2.RIGHT.rotated(theta)
				var u:=v.orthogonal()
				var corner:=p+(u+v)*span
				stroke(corner-u*span*.58,corner,ink,w)
				stroke(corner,corner-v*span*.58,ink,w)

func _overlays(view,pane:Rect2,clip:Rect2,d:Dictionary,age:float,big:bool)->void:
	trace_marks=_trace_layout(view,pane,clip,d,age)
	if big:
		var radius:=clampf(ruler*.35,16.,22.)
		tank_part_points.clear()
		if view==null:
			for i in 13:tank_part_points.append(_plate_center(i))
			_crew_badges()
			for i in 13:
				var pt:=tank_part_points[i]
				click("part_"+str(i),pt.x-20.,pt.y-20.,40.,40.)
		else:
			for anchor in view.anchors:tank_part_points.append(view.project(anchor,pane))
			radius=clampf(21.*view.zoom,17.,54.)
		_selection(clip,tank_part_points,clampi(highlight,0,12),radius,view!=null)
	if not d.is_empty():_paint_trace(clip,trace_marks,d.through,big)

func _penetration(d:Dictionary,play:float)->void:
	_overlays(null,board,board.grow(-3.),d,play,detail_view)

func draw_machine(box:Rect2,s:Dictionary,side:bool,big:bool,focus_id:int=-1,hit:Dictionary={},age:=1.)->void:
	# The compact visor passes the pre-impact frame. Use the same frozen
	# assembly and post-impact status as the two inspection plates.
	station=hit.get("plate",s)
	trace_marks={}
	nameplate=Rect2()
	tank_part_points.clear()
	detail_view=big
	highlight=focus_id
	board=box
	from_side=side
	var extents:=Rect2(-3.27,-4.02,6.57,5.36) if side else Rect2(-1.78,-3.29,3.56,6.58)
	if big and not side:extents=extents.grow_individual(.98,0.,.98,0.)
	var end:Vector3=station.pose.affine_inverse()*station.muzzle
	var tip:=Vector2(end.z,-end.y) if side else Vector2(end.x,end.z)
	if big and side:extents=extents.expand(tip+Vector2.UP*.65)
	extents=extents.expand(tip).grow(.36 if big else .14)
	ruler=minf(box.size.x/extents.size.x,box.size.y/extents.size.y)
	datum=box.get_center()-extents.get_center()*ruler
	if big:
		for i in range(-7,8):
			var tx:=datum.x+ruler*i
			var ty:=datum.y+ruler*i
			if tx>box.position.x and tx<box.end.x:stroke(Vector2(tx,box.position.y),Vector2(tx,box.end.y),Color(BONE,.12 if i==0 else .062))
			if ty>box.position.y and ty<box.end.y:stroke(Vector2(box.position.x,ty),Vector2(box.end.x,ty),Color(BONE,.12 if i==0 else .062))
	if side:_profile_body()
	else:_plan_body()
	if big or not hit.is_empty():_penetration(hit,age)
