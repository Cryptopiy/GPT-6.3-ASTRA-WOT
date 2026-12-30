extends "res://interface/yard.gd"
## Map shares its world transform with navigation and pointer projection.
var _occupied:Array[Rect2]=[]
var _name_shifts:Dictionary={}

const Mark=Sheet.Mark
const _SLOTS:=[Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,
	Vector2(1,-1),Vector2(1,1),Vector2(-1,1),Vector2(-1,-1)]
const _TAG_SLOTS:=[Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN,
	Vector2(1,-1),Vector2(-1,-1),Vector2(1,1),Vector2(-1,1)]

# Only the printed symbol may move. The anchor, route, sight cone, capture
# radius and map input all use the original unrounded position.
class Pin:
	var kind:int
	var index:int
	var world:Vector2
	var anchor:Vector2
	var center:Vector2
	var bounds:Rect2
	var edge:=Vector2.ZERO
	var yaw:=0.
	var text:=""
	var tag:=Rect2()
	var ink:Color

var _pins:Array[Pin]=[]
var _ink_area:=Rect2()
var _leaders:=PackedVector2Array()
var _route_ink:=PackedVector2Array()

func _obstacle(rect:Rect2)->Rect2:
	for other in _occupied:
		if rect.intersects(other):return other
	return Rect2()

func _edge_slot(home:Vector2,safe:Rect2,half:float)->Vector2:
	# Walk in both directions along the inset perimeter. Several destinations
	# on one bearing can then share the same side, including near a corner.
	var d:=safe.size.x
	var local:=home-safe.position
	var start:=local.x
	if is_equal_approx(local.x,d):start=d+local.y
	elif is_equal_approx(local.y,d):start=3.*d-local.x
	elif is_zero_approx(local.x):start=4.*d-local.y
	# A whole badge width can skip a free slot just past the north label.
	var step:=4.
	var shift:=0.
	while shift<2.*d:
		shift+=step
		for signum in [1.,-1.]:
			var at:=fposmod(start+signum*shift,4.*d)
			var side:=floori(at/d)
			var u:=at-side*d
			var p:=safe.position
			match side:
				0:p+=Vector2(u,0.)
				1:p+=Vector2(d,u)
				2:p+=Vector2(d-u,d)
				_:p+=Vector2(0.,d-u)
			if not _obstacle(Rect2(p-Vector2.ONE*half,Vector2.ONE*half*2.)).has_area():return p
	return Vector2.INF

func _slot(home:Vector2,half:float,edge:bool,kind:int)->Vector2:
	var span:=Vector2.ONE*half
	var safe:=_ink_area.grow(-half)
	var p:=at_edge(safe,home) if edge else home.clamp(safe.position,safe.end)
	if not edge and p!=home:
		# A near-border anchor is still on this map. Leave enough room
		# to see the anchor beyond its badge, without an outward arrow.
		p=home+home.direction_to(p)*maxf(home.distance_to(p),half+6.)
	var hit:=_obstacle(Rect2(p-span,2.*span))
	if not hit.has_area():return p
	if edge:
		var off:=_edge_slot(p,safe,half)
		if off.is_finite():return off
	# Try a short leader first, oriented away from the obstructing mark.
	# Fixed alternatives also handle precisely coincident positions.
	var delta:=p-hit.get_center()
	var radius:=half+maxf(hit.size.x,hit.size.y)*.5+4.
	var first:=0
	# Keep the number on a consistent side as the player crosses the centre.
	if kind==Mark.GOAL and delta.length_squared()<=half*half:first=0
	elif absf(delta.x)>absf(delta.y):first=1 if delta.x>0. else 3
	elif delta.y!=0.:first=2 if delta.y>0. else 0
	elif kind==Mark.ALLY:first=3
	elif kind==Mark.ORDER or kind==Mark.ENEMY:first=1
	elif kind==Mark.STOP:first=2
	for i in 8:
		var direction:Vector2=_SLOTS[(i+first)%4+(4 if i>=4 else 0)]
		var q:Vector2=(p+direction*radius).clamp(safe.position,safe.end)
		if q.distance_squared_to(p)<half*half:continue
		if not _obstacle(Rect2(q-span,2.*span)).has_area():return q
	return _free_center(p,2.*span)

func _free_center(home:Vector2,extent:Vector2)->Vector2:
	# Only for a completely surrounded mark. Move to the next free edge
	# of an actual obstacle. Work is bounded by the number of visible marks.
	var ideal:=home-extent*.5
	var limit:=_ink_area.end-extent
	var start:=ideal.clamp(_ink_area.position,limit)
	var rows:=PackedFloat32Array([start.y])
	for r in _occupied:
		rows.append(r.position.y-extent.y-1.)
		rows.append(r.end.y+1.)
	var best:=Vector2.INF
	var distance:=INF
	for y in rows:
		if y<_ink_area.position.y or y>limit.y or (y-ideal.y)*(y-ideal.y)>=distance:continue
		for right in [true,false]:
			var q:=Vector2(start.x,y)
			while q.x>=_ink_area.position.x and q.x<=limit.x and q.distance_squared_to(ideal)<distance:
				var hit:=_obstacle(Rect2(q,extent))
				if not hit.has_area():
					best=q
					distance=q.distance_squared_to(ideal)
					break
				q.x=hit.end.x+1. if right else hit.position.x-extent.x-1.
	return best+extent*.5

func _pin(box:Rect2,kind:int,index:int,world:Vector2,anchor_pos:Vector2,half:float,col:Color,guide:=false)->Pin:
	if not anchor_pos.is_finite():return null
	var edge:=not box.has_point(anchor_pos)
	if edge and not guide:return null
	var home:=anchor_pos
	if edge:half+=8.
	elif kind==Mark.ORDER:home+=Vector2(6.,-8.)
	var p:=_slot(home,half,edge,kind)
	if not p.is_finite():return null
	var item:=Pin.new()
	item.kind=kind
	item.index=index
	item.ink=col
	item.world=world
	item.anchor=anchor_pos
	item.center=p
	item.bounds=Rect2(p-Vector2.ONE*half,Vector2.ONE*2.*half)
	if edge:item.edge=box.get_center().direction_to(anchor_pos)
	_pins.append(item)
	_occupied.append(item.bounds.grow(1.))
	return item

func _keep_clear(center:Vector2,radius:float)->void:
	_occupied.append(Rect2(center-Vector2.ONE*radius,Vector2.ONE*(2.*radius)))

func _clear_lines(shape:Rect2)->bool:
	var safe:=shape.grow(3.)
	for i in range(0,_leaders.size(),2):
		var a:=_leaders[i]
		var b:=_leaders[i+1]
		if not safe.intersects(Rect2(a,b-a).abs(),true):continue
		if not crop_line(safe,a,b).is_empty():return false
	for i in range(1,_route_ink.size()):
		var a:=_route_ink[i-1]
		var b:=_route_ink[i]
		if not safe.intersects(Rect2(a,b-a).abs(),true):continue
		if not crop_line(safe,a,b).is_empty():return false
	return true

func _name_fits(area:Rect2,shape:Rect2)->bool:
	return area.encloses(shape) and not _obstacle(shape).has_area() and _clear_lines(shape)

func _place_names(box:Rect2,zero:Vector2,k:float)->void:
	# Reserve only marks actually drawn, never the current position of a hidden unit.
	var area:=box.grow(-4.)
	var shifts:={}
	for mark in Ops.MAP_LABELS:
		var anchor_pos:=zero+Vector2(mark[1],mark[2])*k
		if not area.has_point(anchor_pos):continue
		var label:String=mark[0]
		var ww:=measure(label,15,strong)+12.
		var original:=Rect2(anchor_pos.x-ww*.5,anchor_pos.y-16.,ww,22.)
		var half:=ww*.5+17.
		var offsets:Array[Vector2]=[Vector2.ZERO,Vector2(0,-26),Vector2(0,30),Vector2(0,-41),Vector2(0,45),
			Vector2(-half,0),Vector2(half,0),Vector2(-half,-25.),Vector2(half,-25.),Vector2(-half,25.),Vector2(half,25.)]
		# A little clearance keeps labels steady as a marker skims the original position.
		if _name_shifts.has(label) and not _name_fits(area,original.grow(6.)):
			offsets.push_front(_name_shifts[label])
		for offset in offsets:
			var shape:=Rect2(original.position+offset,original.size)
			if not _name_fits(area,shape.grow(1.)):continue
			_occupied.append(shape.grow(3.))
			if offset!=Vector2.ZERO:shifts[label]=offset
			draw_rect(shape,Color(.072,.087,.077,.74))
			word(anchor_pos.x+offset.x,anchor_pos.y+offset.y,label,15,BONE,strong,1)
			break
	_name_shifts=shifts

func chart_box()->Rect2:
	var d:=clampf(minf(height-134.,width-640.),654.,823.)
	return Rect2(mid.x-(d+466.)*.5,mid.y-.5*d,d,d)

func mini_box()->Rect2:
	return Rect2(width-246.,height-242.,206.,206.)

func at_edge(clip:Rect2,p:Vector2)->Vector2:
	var v:=p-clip.get_center()
	var scale_factor:=minf(.5*clip.size.x/maxf(.0001,absf(v.x)),.5*clip.size.y/maxf(.0001,absf(v.y)))
	return clip.get_center()+v*minf(1.,scale_factor)

func crop_line(box:Rect2,start:Vector2,end:Vector2)->PackedVector2Array:
	var v:=end-start
	var lo:=0.
	var hi:=1.
	for axis in 2:
		if absf(v[axis])<.00001:
			if start[axis]<box.position[axis] or start[axis]>box.end[axis]:return PackedVector2Array()
			continue
		var l:float=(box.position[axis]-start[axis])/v[axis]
		var r:float=(box.end[axis]-start[axis])/v[axis]
		lo=maxf(lo,minf(l,r))
		hi=minf(hi,maxf(l,r))
		if hi<=lo:return PackedVector2Array()
	return PackedVector2Array([start+v*lo,start+v*hi])

func _lines(vertices:PackedVector2Array,box:Rect2,top:Vector2,k:float,color:Color,lw:float)->void:
	if vertices.size()<2:return
	var safe:=box.grow(-lw)
	var screen:=PackedVector2Array()
	var p:=top+vertices[0]*k
	for i in range(1,vertices.size()):
		var q:=top+vertices[i]*k
		var line_segment:=crop_line(safe,p,q)
		if line_segment.size()==2:
			var a:=line_segment[0]
			var b:=line_segment[1]
			if screen.size()>1 and screen[-1].distance_squared_to(a)>.001:
				draw_polyline(screen,Color(INK,.84),lw+2.,true)
				draw_polyline(screen,color,lw,true)
				screen.clear()
			if screen.is_empty():screen.append(a)
			screen.append(b)
		p=q
	if screen.size()>1:
		draw_polyline(screen,Color(INK,.84),lw+2.,true)
		draw_polyline(screen,color,lw,true)
	
func _survey(box:Rect2,focus:Vector2,span:float,large:bool)->void:
	var k:=box.size.x/span
	var zero:=box.get_center()-focus*k
	var a:Sheet=game.chart
	var m:=a.map
	if m:
		var res:=float(m.get_width())/1200.
		var region:=Rect2((focus+Vector2.ONE*(600.-span*.5))*res,Vector2.ONE*span*res)
		draw_texture_rect_region(m,box,region,Color(.992,.97,.899))
	else:draw_rect(box,Color("817c61"))
	var tint:=Color(INK,.265 if large else .17)
	for i in 13:
		var x:=zero.x+(i-6.)*100.*k
		var y:=zero.y+(i-6.)*100.*k
		if x>=box.position.x and x<=box.end.x:stroke(Vector2(x,box.position.y),Vector2(x,box.end.y),tint)
		if y>=box.position.y and y<=box.end.y:stroke(Vector2(box.position.x,y),Vector2(box.end.x,y),tint)
		if i>=12 or not large:continue
		var cx:=x+50.*k
		var cy:=y+50.*k
		if cx>box.position.x+4. and cx<box.end.x-4.:
			word(cx,box.position.y-12.,Sheet.ABC[i],15,SOFT,numeric,1)
			word(cx,box.end.y+20.,Sheet.ABC[i],14,SMOKE,numeric,1)
		if cy>box.position.y+8. and cy<box.end.y-8.:
			word(box.position.x-19.,cy+5.,str(i+1),15,SOFT,numeric,1)
			word(box.end.x+19.,cy+5.,str(i+1),14,SMOKE,numeric,1)
	border(box,Color(BONE,.52),1.2)

func _map_key(box:Rect2,k:float,large:bool)->void:
	if large:
		var ref:=box.position+Vector2(13.,box.size.y-14.)
		var meters:=100. if k<1.3 else 50.
		stroke(ref,ref+Vector2(meters*k,0.),BLACK,5.)
		stroke(ref,ref+Vector2(meters*k*.5,0.),BONE,3.)
		word(ref.x,ref.y-9.,"%d м"%roundi(meters),14,BONE,numeric,0,true)
	var top:=box.position+Vector2(box.size.x-15.,22.)
	word(top.x,top.y,"С",14,BONE,head,1,true)
	
func _head_marker(here:Vector2,yaw:float,r:float)->void:
	var verts:=PackedVector2Array()
	for pt in [Vector2(0,-1.53),Vector2(1.02,1.18),Vector2(0,.72),Vector2(-1.02,1.18)]:
		verts.append(here+pt.rotated(-yaw)*r)
	poly(verts,BONE)
	verts.append(verts[0])
	draw_polyline(verts,INK,2.15,true)

# Convex intersections only. Clip the curves themselves so the fill and rim
# share exact end points, including caps between two regular samples.
class MapClip:
	var points:=PackedVector2Array()
	var rim:Array[PackedVector2Array]=[]
	var done:Array[PackedVector2Array]=[]

# Only the vertex count matters. Never cache positions or projected radii.
var _map_fans:Dictionary[int,PackedInt32Array]={}

func _map_mesh(points:PackedVector2Array,indices:PackedInt32Array,tint:Color)->void:
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),indices,points,PackedColorArray([tint]))

func _map_trace(line:PackedVector2Array,tint:Color,weight:float)->void:
	draw_polyline(line,tint,weight,true)

func _map_fill(points:PackedVector2Array,tint:Color)->void:
	# A narrow cap at large map coordinates can lose its winding in the
	# generic polygon triangulator. The convex boundary already gives us
	# the triangle order. Use one indexed draw, sharing every interior edge.
	var n:=points.size()
	if n<3:return
	if not _map_fans.has(n):
		var indices:=PackedInt32Array()
		indices.resize(3*(n-2))
		for i in n-2:
			indices[3*i]=0
			indices[3*i+1]=i+1
			indices[3*i+2]=i+2
		_map_fans[n]=indices
	_map_mesh(points,_map_fans[n],tint)

func _disk_fits(box:Rect2,p:Vector2,r:float)->bool:
	return p.x-r>=box.position.x and p.x+r<=box.end.x and p.y-r>=box.position.y and p.y+r<=box.end.y

func _circle_point(box:Rect2,p:Vector2,r:float,t:float)->Vector2:
	# Keep the projection in scalars until the final Vector2 rounding.
	return Vector2(p.x+sin(t)*r,p.y-cos(t)*r).clamp(box.position,box.end)

func _view_tip(box:Rect2,p:Vector2,r:float,t:float)->Vector2:
	# p is inside. Rounding a distant endpoint before clipping magnifies
	# its error when the ray runs almost parallel to the nearby edge.
	var x:=sin(t)
	var y:=-cos(t)
	if x!=0.:r=minf(r,((box.end.x if x>0. else box.position.x)-p.x)/x)
	if y!=0.:r=minf(r,((box.end.y if y>0. else box.position.y)-p.y)/y)
	return Vector2(p.x+x*r,p.y+y*r).clamp(box.position,box.end)

func _clip_round(box:Rect2,p:Vector2,r:float,start:float,sweep:float,progress:=-1.)->MapClip:
	var shape:=MapClip.new()
	var sector:=sweep<TAU
	var density:=minf(sqrt(r)*2.9,196./TAU)
	# The usual centred minimap needs no cuts, sorting, or hull.
	if sector and _disk_fits(box,p,r):
		var count:=maxi(16,ceili(sweep*density))
		shape.points.resize(count+2)
		shape.points[0]=p
		for j in count+1:
			var ang:=start+sweep*j/count
			shape.points[j+1]=Vector2(p.x+r*sin(ang),p.y-r*cos(ang))
		return shape
	var cuts:=PackedFloat64Array([0.,sweep])
	# Clockwise from north. Between two successive crossings of the four
	# support lines the entire open arc is on one side of every boundary.
	for axis in 2:
		for side:float in [box.position[axis],box.end[axis]]:
			var d:float=(side-p[axis])/r
			if absf(d)>=1.:continue # a tangent does not split an arc
			var a:=acos(d)
			var normal:=PI*.5*(axis+1)-start
			for t:float in [fposmod(normal-a,TAU),fposmod(normal+a,TAU)]:
				if t>0. and t<sweep:cuts.append(t)
	cuts.sort()
	var finish:=progress*TAU
	for i in cuts.size()-1:
		var lo:=cuts[i]
		var hi:=cuts[i+1]
		if hi<=lo:continue
		var mid_angle:=start+(lo+hi)*.5
		var x:=p.x+sin(mid_angle)*r
		var y:=p.y-cos(mid_angle)*r
		if x<box.position.x or x>box.end.x or y<box.position.y or y>box.end.y:continue
		var arc:=PackedVector2Array()
		var done:=PackedVector2Array()
		# A short arc can bound an entire cap. Its relative area error
		# approaches 1 / steps² even as the cap gets narrower.
		var steps:=maxi(16,ceili((hi-lo)*density))
		for j in steps+1:
			var t:=lerpf(lo,hi,float(j)/steps)
			var q:=_circle_point(box,p,r,start+t)
			if not arc.is_empty() and arc[-1]==q:continue
			arc.append(q)
			if lo<finish and finish<hi and t<finish:done.append(q)
		shape.points.append_array(arc)
		if sector or arc.size()<2:continue
		shape.rim.append(arc)
		if finish>=hi:shape.done.append(arc)
		elif finish>lo:
			var endpoint:=_circle_point(box,p,r,finish)
			if done.is_empty() or done[-1]!=endpoint:done.append(endpoint)
			if done.size()>=2:shape.done.append(done)
	# The only other possible vertices are corners inside the disk/sector
	# and the ends of the two radial edges. Never stroke the flat cut of a disk.
	if sector:
		shape.points.append(p)
		shape.points.append(_view_tip(box,p,r,start))
		shape.points.append(_view_tip(box,p,r,start+sweep))
	for corner:Vector2 in [box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)]:
		var dx:=corner.x-p.x
		var dy:=corner.y-p.y
		if dx*dx+dy*dy>r*r:continue
		if not sector or fposmod(atan2(dx,-dy)-start,TAU)<=sweep:shape.points.append(corner)
	# The hull orders the arcs and corners and removes repeated/collinear
	# samples. Geometry2D closes its hull by repeating the first vertex.
	if shape.points.size()>=3:
		shape.points=Geometry2D.convex_hull(shape.points)
		if shape.points.size()>1 and shape.points[0]==shape.points[-1]:
			shape.points.resize(shape.points.size()-1)
	# One physical rim may wrap across the north/zero-angle seam.
	if shape.rim.size()>1 and shape.rim[-1][-1]==shape.rim[0][0]:
		var wrap:PackedVector2Array=shape.rim.pop_back()
		wrap.append_array(shape.rim[0].slice(1))
		shape.rim[0]=wrap
	if progress>=1.:shape.done=shape.rim
	return shape

func _view_angle(box:Rect2,pos:Vector2,orientation:float,angle:float,length:float)->void:
	if length<=0. or angle<=0. or pos!=pos.clamp(box.position,box.end):return
	var start:=-orientation-angle
	var fan:=_clip_round(box,pos,length,start,angle*2.).points
	if fan.size()<3:return
	_map_fill(fan,Color(BONE,.156))
	# The player is the apex. Draw the opposite boundary, including any
	# rectangular corner between rays that hit different sides.
	var apex:=fan.find(pos)
	var rays:=fan.slice(apex+1)
	if apex>0:rays.append_array(fan.slice(0,apex))
	_map_trace(rays,Color(BONE,.53),1.4)
	stroke(pos,_view_tip(box,pos,length,-orientation),Color(BONE,.83),1.6)
	stroke(pos,rays[0],Color(BONE,.52))
	stroke(pos,rays[-1],Color(BONE,.52))

func _area_symbol(box:Rect2,p:Vector2,r:float,fill:Color,rim:Color,progress:=-1.)->void:
	# Clip the actual zone, not a circle recentered on its edge indicator.
	var area:=box.grow(-3.)
	if r<=0. or not area.has_area():return
	var capture:=progress>=0.
	var active:=enemy if game.cfg.mission==1 else LIME
	if _disk_fits(area,p,r):
		disk(p,r,fill)
		if capture:ring(p,r,INK,3.7)
		ring(p,r,rim,2. if capture else 1.)
		if progress>.001:ring(p,r,active,4.,-PI*.5,-PI*.5+TAU*progress)
		return
	var nearest:=p.clamp(area.position,area.end)
	var dx:=p.x-nearest.x
	var dy:=p.y-nearest.y
	if dx*dx+dy*dy>=r*r:return
	var shape:=_clip_round(area,p,r,0.,TAU,progress)
	_map_fill(shape.points,fill)
	for arc in shape.rim:
		if capture:_map_trace(arc,INK,3.7)
		_map_trace(arc,rim,2. if capture else 1.)
	if progress>.001:
		for arc in shape.done:_map_trace(arc,active,4.)

func _objective_mark(box:Rect2,zero:Vector2,k:float,large:bool)->void:
	if game.cfg.mission==3:return
	var goal:Dictionary=game.stats
	var active:int=goal.step
	var color:=enemy if goal.contested else GOLD
	_pin(box,Mark.GOAL,active,goal.objective,zero+goal.objective*k,13. if large else 12.,color,true)
	if large:
		for i in goal.goals.size():
			if i==active:continue
			var world:Vector2=goal.goals[i]
			_pin(box,Mark.GOAL,i,world,zero+world*k,13.,LIME if i<active else BONE)

func _route_symbols(box:Rect2,zero:Vector2,k:float,large:bool)->void:
	var plot:Sheet=game.chart
	for i in plot.stops.size():
		var world:=plot.stops[i]
		_pin(box,Mark.STOP,i,world,zero+world*k,14. if large else 12.,TRACE,i==0)
	if plot.last_order.is_finite() and Sheet.available(game.units):
		var order:=plot.last_order
		var flag:=_pin(box,Mark.ORDER,0,order,zero+order*k,11.,friend,true)
		if flag:flag.text=("Приказ · " if large else "")+Sheet.cell(order)

func _unit_pin(box:Rect2,zero:Vector2,k:float,large:bool,s:Dictionary,kind:int)->void:
	var world:=Sheet.contact_point(s,kind)
	var p:=zero+world*k
	if not box.has_point(p):return
	var item:Pin
	match kind:
		Mark.ALLY:
			item=_pin(box,kind,s.id,world,p,14. if large else 11.,friend)
			if item:item.yaw=s.yaw
		Mark.ENEMY:_pin(box,kind,s.id,world,p,10. if large else 8.,enemy)
		Mark.MEMORY:
			item=_pin(box,kind,s.id,world,p,10. if large else 8.,enemy)
			if item:item.text="<1 с" if s.age<1. else "%d с"%floori(s.age)
		Mark.WRECK:_pin(box,kind,s.id,world,p,7.,SMOKE)

func _tag_space(item:Pin,large:bool)->void:
	var px:=14 if large else 12
	var font:=strong if item.kind==Mark.ORDER else numeric
	var size_px:=Vector2(measure(item.text,px,font)+10.,ceilf(font.get_height(px))+2.)
	var gap:=(size_px+item.bounds.size)*.5+Vector2.ONE*3.
	# Prefer an adjacent caption that leaves the route and leaders visible.
	for d in _TAG_SLOTS:
		var corner:Vector2=item.center+d*gap-size_px*.5
		var rect:=Rect2(corner.clamp(_ink_area.position,_ink_area.end-size_px),size_px)
		if _obstacle(rect).has_area():continue
		if not item.tag.has_area():item.tag=rect
		if _clear_lines(rect):
			item.tag=rect
			break
	if not item.tag.has_area():
		var p:=_free_center(item.center,size_px)
		if not p.is_finite():return
		item.tag=Rect2(p-size_px*.5,size_px)
		var end:=item.center.clamp(item.tag.position,item.tag.end)
		stroke(item.center,end,INK,3.)
		stroke(item.center,end,item.ink)
		_leaders.append(item.center)
		_leaders.append(end)
	_occupied.append(item.tag.grow(2.))

func _flag_at(p:Vector2)->void:
	var a:=p+Vector2(-6.,8.)
	var b:=a+Vector2.UP*17.
	stroke(a,b,INK,4.)
	var flag:=PackedVector2Array([b,b+Vector2(14.,4.5),b+Vector2(0.,10.),b])
	poly(flag.slice(0,3),friend)
	draw_polyline(flag,INK,1.7,true)
	stroke(a,b,friend,2.)

func _waypoint_at(p:Vector2,index:int,large:bool)->void:
	var radius:=13. if large else 11.
	diamond(p,radius+1.,INK)
	diamond(p,radius,TRACE,false)
	_center_text(p,Sheet.ABC[index],14 if large else 12,TRACE,numeric)

func _pin_ink(item:Pin,large:bool)->void:
	var p:=item.center
	var c:=item.ink
	var r:=7. if large else 5.
	if item.edge!=Vector2.ZERO:
		var d:=item.edge
		var tip:=p+d*(item.bounds.size.x*.5-1.)
		var cross:=d.orthogonal()*5.
		var tri:=PackedVector2Array([tip,tip-d*7.+cross,tip-d*7.-cross,tip])
		poly(tri.slice(0,3),c)
		draw_polyline(tri,INK,1.6,true)
	match item.kind:
		Mark.PLAYER:_head_marker(p,item.yaw,11. if large else 8.2)
		Mark.ALLY:
			var end:=p+Vector2.UP.rotated(-item.yaw)*(12. if large else 9.)
			stroke(p,end,INK,4.)
			disk(p,r+2.,INK)
			disk(p,r,c)
			stroke(p,end,c,2.)
		Mark.ENEMY:
			diamond(p,r+2.,INK)
			diamond(p,r,c)
		Mark.MEMORY:
			diamond(p,r+2.,INK)
			diamond(p,r,c,false)
			disk(p,1.8,c)
		Mark.WRECK:
			for v in [Vector2(4.,4.),Vector2(-4.,4.)]:
				stroke(p-v,p+v,INK,4.)
				stroke(p-v,p+v,SMOKE,2.)
		Mark.GOAL:
			var radius:=12. if large else 10.5
			disk(p,radius,INK)
			ring(p,radius-1.,c,2. if item.index==game.stats.step else 1.3)
			_center_text(p,str(item.index+1),16 if large else 14,c,numeric)
		Mark.STOP:_waypoint_at(p,item.index,large)
		Mark.ORDER:_flag_at(p)
	if item.tag.has_area():
		draw_rect(item.tag,Color(INK,.93))
		border(item.tag,Color(c,.7))
		_center_text(item.tag.get_center(),item.text,14 if large else 12,c,strong if item.kind==Mark.ORDER else numeric)

func _center_text(p:Vector2,msg:String,px:int,c:Color,font:Font)->void:
	word(p.x,p.y+font.get_ascent(px)-font.get_height(px)*.5,msg,px,c,font,1)

func _link_pin(item:Pin)->void:
	if item.edge!=Vector2.ZERO:return
	var end:=item.center
	if item.kind==Mark.ORDER:end+=Vector2(-6.,8.)
	if end.distance_squared_to(item.anchor)<.01:return
	var origin:=item.anchor.clamp(_ink_area.position,_ink_area.end)
	stroke(origin,end,INK,3.5)
	stroke(origin,end,item.ink,1.4)
	if _ink_area.grow(-2.).has_point(origin):
		disk(origin,3.6,INK)
		disk(origin,2.,item.ink)
	_leaders.append(origin)
	_leaders.append(end)
	_keep_clear(origin,5.)

func _table(box:Rect2,focus:Vector2,span:float,large:bool)->void:
	var k:=box.size.x/span
	var zero:=box.get_center()-focus*k
	var prepared:bool=game.screen==Mode.BRIEF
	var plot:Sheet=game.chart
	var player:Dictionary=game.units[0]
	var loc:Vector2=zero+player.p*k
	var goal:Dictionary=game.stats
	_pins.clear()
	_occupied.clear()
	_leaders.clear()
	if plot.path.is_empty():_route_ink.clear()
	else:_route_ink=Transform2D(Vector2(k,0.),Vector2(0.,k),zero)*plot.path
	_ink_area=box.grow(-2.)
	_occupied.append(Rect2(box.end.x-29.,box.position.y,29.,32.))
	if large:_occupied.append(Rect2(box.position.x,box.end.y-43.,24.+(100. if k<1.3 else 50.)*k,43.))

	# Surface and area effects stay underneath routes, leaders and symbols.
	_survey(box,focus,span,large)
	if not prepared:
		if box.grow(-4.).has_point(loc):
			_view_angle(box.grow(-1.),loc,game.rig.pan,[.73,.272,.122][game.rig.scope],112. if large else 68.)
		for cloud in game.sim.clouds:
			_area_symbol(box,zero+Ops.xz(cloud.p)*k,maxf(cloud.r*k,4.),Color(.88,.885,.847,.61),INK)
	if game.cfg.mission!=3:
		var color:=enemy if goal.contested else GOLD
		_area_symbol(box,zero+goal.objective*k,goal.radius*k,Color(color,.215),color,clampf(goal.progress,0.,1.))
	if large and plot.zoom>0 and not prepared:
		_lines(game.book.trail,box,zero,k,Color(BONE,.54),1.12)
	_lines(plot.path,box,zero,k,TRACE if not plot.unsafe else FIRE,2.65 if large else 1.67)

	# Reserve precise vehicle positions first. All other symbols share the
	# same layout, so overpainting a number is never the way to show a hit.
	var own:=_pin(box,Mark.PLAYER,0,player.p,loc,18. if large else 14.,BONE,true)
	own.yaw=player.yaw
	var memories:Array[Dictionary]=[]
	var wrecks:Array[Dictionary]=[]
	for s in game.units:
		if s.id==0:continue
		var kind:=Sheet.contact(s,prepared,game.sim)
		match kind:
			Mark.NONE:continue
			Mark.MEMORY:memories.append(s)
			Mark.WRECK:wrecks.append(s)
			_:_unit_pin(box,zero,k,large,s,kind)
	_objective_mark(box,zero,k,large)
	_route_symbols(box,zero,k,large)
	for s in memories:_unit_pin(box,zero,k,large,s,Mark.MEMORY)
	for s in wrecks:_unit_pin(box,zero,k,large,s,Mark.WRECK)
	for pin in _pins:_link_pin(pin)
	for pin in _pins:
		if not pin.text.is_empty():_tag_space(pin,large)
	if large and plot.labels:
		if game.cfg.mission!=3:_keep_clear(zero+goal.objective*k,goal.radius*k+2.)
		if not prepared:
			for cloud in game.sim.clouds:_keep_clear(zero+Ops.xz(cloud.p)*k,maxf(cloud.r*k,4.)+1.)
		_place_names(box,zero,k)
	for pin in _pins:_pin_ink(pin,large)
	_map_key(box,k,large)

func miniature()->void:
	var box:=mini_box()
	var p:Vector2=game.units[0].p
	var center:=p.clamp(-Vector2.ONE*431.,Vector2.ONE*431.)
	draw_rect(box.grow(4.),Color(BLACK,.81))
	_table(box,center,338.,false)
	var nav:Sheet=game.chart
	var y:=box.position.y-15.
	var left:=word(box.position.x,y,"M  "+Sheet.cell(p),15,BONE,numeric,0,true)
	var desc:String="%d м"%roundi(nav.left) if nav.marker.is_finite() else game.stats.goal_name
	var blocked:bool=nav.unsafe and nav.marker.is_finite()
	if blocked:desc="Нет пути"
	var divider:=box.position.x+left+6.
	stroke(Vector2(divider,y-12.),Vector2(divider,y+2.),SOFT,1.2)
	var tint:=FIRE if blocked else (TRACE if nav.marker.is_finite() else BONE)
	word(box.end.x,y,desc,15,tint,strong,2,true,box.size.x-left-12.)

func _pick_label(q:Vector2)->String:
	for s in game.units:
		var kind:=Sheet.contact(s,game.screen==Mode.BRIEF,game.sim)
		if kind==Mark.NONE or q.distance_squared_to(Sheet.contact_point(s,kind))>36.:continue
		match kind:
			Mark.PLAYER:return "Ваша машина"
			Mark.ALLY:return "Ведомый"
			Mark.ENEMY:return "Противник"
			Mark.MEMORY:return "Последний контакт"
			Mark.WRECK:return "Подбитый танк"
	if not game.land.is_free(q,2.):return "Путь перекрыт"
	if game.land.wet(q):return "Мелководье"
	if absf(q.y)<30. and absf(q.x)<8.3:return "Мост"
	return "Дорога" if game.land.road(q) else "Грунт"

func battle_map()->void:
	var prepared:bool=game.screen==Mode.BRIEF
	var plot:Sheet=game.chart
	var panel:=chart_box()
	var area:=panel.position
	var x:=panel.end.x+58.
	var y:=mid.y-322.
	var mission:int=game.cfg.mission
	block(.0,.0,width,height,Color(.028,.046,.042,.931))
	draw_rect(panel.grow(6.),Color(INK,.95))
	_table(panel,plot.focus,plot.span(),true)
	word(x,y+9.,"РЕКА ЛУЧА   /   "+("ПЕРЕД ВЫЕЗДОМ" if prepared else "В БОЮ"),16,GOLD,numeric)
	word(x-2.,y+59.,Ops.MODES[mission].to_upper(),36,BONE,display,0,false,420.)
	paragraph(x,y+91.,Ops.BRIEF_TEXT[mission],17,23.,SOFT,408.)
	rule(x,y+135.,410.)
	if prepared:
		word(x,y+167.,"МАРШРУТ",15,TRACE,head)
		paragraph(x,y+201.,Ops.ADVICE[mission],17,24.,BONE,400.)
	else:
		var names:=["Твой танк","Союзник","Противник","Последний контакт","Подбитый танк","Дым","Точка пути","Приказ ведомому"]
		for i in names.size():
			var at:=Vector2(x+11.+217.*(i%2),y+157.+(i/2)*30.)
			match i:
				0:_head_marker(at,.0,7.)
				1:disk(at,6.,friend)
				2:diamond(at,7.,enemy)
				3:
					diamond(at,7.,enemy,false)
					disk(at,1.8,enemy)
				4:
					stroke(at-Vector2(5.,5.),at+Vector2(5.,5.),SMOKE,2.)
					stroke(at-Vector2(-5.,5.),at+Vector2(-5.,5.),SMOKE,2.)
				5:disk(at,7.5,SOFT)
				6:_waypoint_at(at,0,false)
				7:_flag_at(at)
			word(at.x+19.,at.y+6.,names[i],16,BONE,strong,0,false,167.)
	rule(x,y+269.,410.)
	var controls:=[["ЛКМ","Проложить путь"],["Ctrl + ЛКМ","Добавить точку"],["Shift + ЛКМ","Отправить ведомого"],["ПКМ","Очистить путь и приказ"],["Колесо","Масштаб"],["Пробел","К своему танку"]]
	for i in controls.size():
		var py:=y+298.+27.*i
		var disabled:=i==2 and not Sheet.available(game.units)
		word(x,py,controls[i][0],16,SMOKE if disabled else GOLD,numeric)
		word(x+145.,py,controls[i][1],16,SMOKE if disabled else BONE,f)
	rule(x,y+454.,410.)
	var text:="Можно двигать карту, удерживая ЛКМ."
	if panel.has_point(cursor):
		var q:=plot.map_to_world(panel,cursor)
		text="%s    /    %s    /    %d м"%[Sheet.cell(q),_pick_label(q),roundi(q.distance_to(game.units[0].p))]
		if panel.grow(-12.).has_point(cursor) and not _obstacle(Rect2(cursor-Vector2.ONE*11.,Vector2.ONE*22.)).has_area():
			ring(cursor,6.,BLACK,3.)
			ring(cursor,6.,BONE,1.)
			compass_cross(cursor,11.,BONE)
	word(x,y+486.,text,17,SOFT,strong,0,false,412.)
	var route:="Без путевых точек"
	if plot.marker.is_finite():
		route="Проезд перекрыт" if plot.unsafe else "До %s   ·   %d м   /   Точек  %d"%[Sheet.cell(plot.stops[-1]),roundi(plot.left),plot.stops.size()]
	word(x,y+523.,route,19,FIRE if plot.unsafe else TRACE,strong)
	if game.message_time>0.:word(x,y+554.,game.message,15,game.message_tint,strong,0,false,401.)
	elif not prepared:word(x,y+554.,"Бой продолжается. Танк тормозит.",16,enemy,strong)
	else:word(x,y+554.,"Метки сохранятся в начале выезда.",16,SMOKE)
	if prepared:
		button(x,y+589.,218.,53.,"drive","В БОЙ","ENTER",true)
		button(x+232.,y+589.,174.,53.,"back","Назад","ESC")
	else:button(x,y+589.,275.,53.,"fold","К БОЮ","M",true)
