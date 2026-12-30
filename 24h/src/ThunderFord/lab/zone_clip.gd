extends "res://lab/markers.gd"
## Run from project.godot's directory. See report-1E.md for modes and tolerances.
const Headless=preload("res://lab/first_run.gd")
const Paper=preload("res://interface/paper.gd")
const Mission=preload("res://forces/mission.gd")
const BOX:=Rect2(1194,568,206,206)
const MINI_K:=206./338.
const R:=30.*MINI_K

const WINDOWS:=[Vector2(960,540),Vector2(1280,720),Vector2(1280,960),Vector2(1440,810),
	Vector2(1440,900),Vector2(1366,768),Vector2(1536,864),Vector2(1920,1080),Vector2(1920,810),Vector2(2560,1080)]
const SMOKE:=Color(.88,.885,.847,.61)
const EPS:=.00035 # absolute tolerance, logical map pixels

# Reproduced with the unmodified paper.gd on Godot 4.7.2: the second raid
# objective at (0,-215), moving east, 1280x720 => 1440x810 logical.
const OLD_FOCUS:=Vector2(-194.052764892578125,-215.)
const OLD_CENTER:=Vector2(1415.268798828125,671.)
const OLD_QUAD:=[
	Vector2(1397.,671.74072265625),Vector2(1396.9996337890625,671.7362060546875),
	Vector2(1396.9996337890625,670.2637939453125),Vector2(1397.,670.25927734375)]
const OLD_TOP:=Vector2(1297.,552.716552734375)

func _setup()->void:
	# Same marker checks and land. This archive omits the vehicle banks.
	app=Headless.Bench.new()
	app.qa=true
	app.cfg.initialize(true)
	app.cfg.quality=0
	app.land=Command.Land.new()
	app.chart.setup(app.land)
	app.audio=Command.Sound.new()
	app.add_child(app.audio)
	app.army=Node3D.new()
	root.add_child(app.army)
	app.effects=Command.Plumes.new()
	root.add_child(app.effects)
	app.effects.quality=0 # lab/first_run.gd setup without clouds.dat
	app.camera=Camera3D.new()
	root.add_child(app.camera)
	app.rig=Command.Sight.new(app.camera)
	ui=TimedView.new()
	app.ui=ui
	ui.game=app
	ui.debug=true
	root.add_child(ui)
	test(app.chart.map!=null and not app.land.props.is_empty(),"map resource and valley")


# Freeze the path that used to feed poly(), including its original sampling.
func old_parts(box:Rect2,p:Vector2,r:float)->Array:
	var area:=box.grow(-3.)
	if area.grow(-r).has_point(p) or not area.grow(r).has_point(p):return []
	var mask:=PackedVector2Array([area.position,Vector2(area.end.x,area.position.y),area.end,Vector2(area.position.x,area.end.y)])
	var path:=PackedVector2Array()
	var n:=clampi(ceili(TAU*sqrt(r)*2.9),12,196)
	for j in n:path.append(p+Vector2.UP.rotated(TAU*j/n)*r)
	return Geometry2D.intersect_polygons(path,mask)


class Probe extends Paper:
	var verts:PackedVector2Array
	var tris:PackedInt32Array
	var inks:Array=[]
	var traces:Array=[]
	var strokes:Array=[]
	var disks:Array=[]
	var rings:Array=[]
	var generic:=0
	var issue:=false
	var sent:=0

	func reset()->void:
		verts=PackedVector2Array()
		tris=PackedInt32Array()
		inks.clear()
		traces.clear()
		strokes.clear()
		disks.clear()
		rings.clear()
		generic=0

	func _map_mesh(points:PackedVector2Array,indices:PackedInt32Array,tint:Color)->void:
		if issue:
			super._map_mesh(points,indices,tint)
			sent+=1
			return
		verts=points
		tris=indices
		inks.append(tint)

	func _map_trace(line:PackedVector2Array,tint:Color,weight:float)->void:
		if issue:super._map_trace(line,tint,weight)
		else:traces.append([line,tint,weight])

	func stroke(a:Vector2,b:Vector2,c:Color,thick:=1.)->void:
		if issue:super.stroke(a,b,c,thick)
		else:strokes.append([a,b,c,thick])

	func disk(p:Vector2,r:float,tint:Color)->void:disks.append([p,r,tint])
	func ring(p:Vector2,r:float,tint:Color,w:=1.,a:=0.,b:=TAU)->void:rings.append([p,r,tint,w,a,b])
	func poly(_points:PackedVector2Array,_tint:Color)->void:generic+=1

	func _draw()->void:
		begin_page()
		if mini_box()!=BOX:return
		issue=true
		_area_symbol(BOX,OLD_CENTER,R,Color(GOLD,.215),GOLD,.85)
		_area_symbol(BOX,OLD_TOP,R,Color(GOLD,.215),GOLD,.6)
		_area_symbol(BOX,BOX.position,4.5,SMOKE,INK)
		_view_angle(BOX.grow(-1.),BOX.position+Vector2(4,4),PI/4.,.73,68.)
		issue=false

var probe:Probe

func _product_area(pts:PackedVector2Array)->float:
	# Round each product to single precision explicitly for this diagnostic.
	var twice:=0.
	for i in pts.size():
		var products:=Vector2(pts[i-1].x*pts[i].y,pts[i-1].y*pts[i].x)
		twice+=products.x-products.y
	return twice*.5

func _legacy()->void:
	var p:=BOX.get_center()-OLD_FOCUS*MINI_K+Mission.VILLAGE*MINI_K
	test(probe.mini_box()==BOX and p==OLD_CENTER,"raid projection and HUD size")
	for center:Vector2 in [p,OLD_TOP]:
		var parts:=old_parts(BOX,center,R)
		test(parts.size()==1,"legacy intersection count")
		if parts.size()!=1:continue
		var points:PackedVector2Array=parts[0]
		if center==p:test(points==PackedVector2Array(OLD_QUAD),"exact legacy vertices")
		else:test(points.size()==3,"legacy top triangle")
		var bad:=Geometry2D.triangulate_polygon(points)
		var local:=Transform2D(0.,-points[0])*points
		var good:=Geometry2D.triangulate_polygon(local)
		test(points.size()>=3 and bad.is_empty(),"legacy triangulation must fail")
		test(good.size()==3*(points.size()-2),"same cap at local origin")
		if center==p:
			test(_product_area(points)==0. and _product_area(local)>0.,"single-precision cancellation")
			print("AREA from rounded products global=",_product_area(points)," local=",_product_area(local))
		print("LEGACY center=(%.12f, %.12f) radius=%.12f" % [center.x,center.y,R],
			" vertices=",points.size()," indices=",bad," translated=",good)
		probe.reset()
		probe._area_symbol(BOX,center,R,Color(Paper.GOLD,.215),Paper.GOLD,.85)
		print("NEW points=",probe.verts.size()," indices=",probe.tris)
		test(probe.inks.size()==1 and probe.tris.size()>=3,"new nonempty mesh")

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if "--markers" in args:
		await super.run()
		return
	if "--bench" in args:
		await _bench()
		return
	probe=Probe.new()
	ui=probe
	probe.game={"cfg":{"mission":2,"colourblind":false},"age":0.}
	root.add_child(probe)
	await size_at(Vector2(1280,720))
	await process_frame
	test(probe.sent>=4,"draw commands for both reproductions, smoke and sector")
	_legacy()
	_zone(BOX,OLD_CENTER,R,.85,true)
	_zone(BOX,OLD_TOP,R,.6,true)
	if not "--legacy" in args:
		var rng:=RandomNumberGenerator.new()
		rng.seed=170241
		var count:=8000 if "--stress" in args else 0
		for arg in args:
			if arg.begins_with("--seed="):rng.seed=arg.get_slice("=",1).to_int()
			if arg.begins_with("--count="):count=arg.get_slice("=",1).to_int()
		if count:print("STRESS seed=",rng.seed," extra cases per window=",count)
		for view:Vector2 in WINDOWS:
			await size_at(view)
			await process_frame
			test(probe.size==view and probe.width>=1399.99,"logical map scale")
			_matrix(probe.mini_box(),338.,false)
			for span:float in Atlas.RANGE:_matrix(probe.chart_box(),span,true)
			if count:_stress(rng,count)
			print("WINDOW ",view," logical=",probe.page.size," failures=",failures)
	_summary()
	print("ZONE_CLIP checks=",checks," failures=",failures)
	probe.free()
	quit(1 if failures else 0)

# Independent reference: split each *straight edge* at its quadratic
# intersections with the disk. An inside piece contributes a triangle,
# an outside piece a signed circular sector (Green's theorem).
class Reference:
	var area:=0.
	var rim:=0.
	var done:=0.
	var cuts:=PackedFloat64Array([0.,TAU])

	func edge(a:Vector2,b:Vector2,r:float)->void:
		var dx:=b.x-a.x
		var dy:=b.y-a.y
		var dd:=dx*dx+dy*dy
		if dd==0.:return
		var det:=a.x*b.y-a.y*b.x
		var h2:=(r*r-det*det/dd)/dd
		var ts:=PackedFloat64Array([0.])
		if h2>=0.:
			var u:=-(a.x*dx+a.y*dy)/dd
			for t:float in [u-sqrt(h2),u+sqrt(h2)]:
				if t<0. or t>1.:continue
				cuts.append(fposmod(atan2(a.x+t*dx,-a.y-t*dy),TAU))
				if t>0. and t<1.:ts.append(t)
		ts.append(1.)
		for j in ts.size()-1:
			var x0:=a.x+ts[j]*dx
			var y0:=a.y+ts[j]*dy
			var x1:=a.x+ts[j+1]*dx
			var y1:=a.y+ts[j+1]*dy
			var cross:=x0*y1-y0*x1
			if (x0+x1)**2+(y0+y1)**2<4.*r*r and h2>0.:area+=.5*cross
			else:area+=.5*r*r*atan2(cross,x0*x1+y0*y1)

	func half_plane(poly:PackedVector2Array,ang:float,sign_side:float)->PackedVector2Array:
		var out:=PackedVector2Array()
		for j in poly.size():
			var a:=poly[j-1]
			var b:=poly[j]
			var v:=(a.x*cos(ang)+a.y*sin(ang))*sign_side
			var w:=(b.x*cos(ang)+b.y*sin(ang))*sign_side
			if (v<0.)!=(w<0.):
				var t:=v/(v-w)
				out.append(Vector2(a.x+(b.x-a.x)*t,a.y+(b.y-a.y)*t))
			if w>=0.:out.append(b)
		return out

	func _init(box:Rect2,p:Vector2,r:float,progress:float,heading:=0.,angle:=0.)->void:
		var lo:=box.position-p
		var hi:=box.end-p
		var poly:=PackedVector2Array([lo,Vector2(hi.x,lo.y),hi,Vector2(lo.x,hi.y)])
		if angle>0.:
			poly=half_plane(poly,heading-angle,1.)
			poly=half_plane(poly,heading+angle,-1.)
		for j in poly.size():edge(poly[j-1],poly[j],r)
		area=absf(area)
		if angle>0.:return
		var stop:=TAU*progress if progress>.001 else 0.
		cuts.sort()
		for j in cuts.size()-1:
			var a:=cuts[j]
			var b:=cuts[j+1]
			var t:=(a+b)*.5
			var x:=r*sin(t)
			var y:=-r*cos(t)
			if x<lo.x or x>hi.x or y<lo.y or y>hi.y:continue
			rim+=r*(b-a)
			done+=r*maxf(0.,minf(b,stop)-a)

var reasons:={}
func test(value:bool,label:String)->void:
	if not value:reasons[label]=reasons.get(label,0)+1
	super.test(value,label)

var zones_tested:=0
var smoke_tested:=0
var sectors_tested:=0
var meshes:=0
var triangles:=0
var missed:=0
var peak_miss:=0.
var peak_area:=0.
var peak_relative:=0.
var peak_corrected:=0.
var peak_arc:=0.
var peak_view:=0.
var peak_sector_relative:=0.
var max_radius_err:=0.
var peak_sag:=0.
var loss:=0.

func _inside(q:Vector2,box:Rect2)->bool:
	return q.is_finite() and q==q.clamp(box.position,box.end)

func _on_border(q:Vector2,box:Rect2)->bool:
	return q.x==box.position.x or q.y==box.position.y or q.x==box.end.x or q.y==box.end.y

func _mesh(box:Rect2,p:Vector2,r:float,fill:Color)->float:
	var pts:=probe.verts
	var idx:=probe.tris
	test(probe.generic==0,"generic polygon in map fill")
	if pts.is_empty():
		test(idx.is_empty() and probe.inks.is_empty(),"orphan draw data")
		return 0.
	meshes+=1
	test(probe.inks==[fill],"one translucent batch with original color")
	var n:=pts.size()
	test(n>=3 and idx.size()==3*(n-2),"fan size")
	if n<3 or idx.size()!=3*(n-2):return 0.
	var valid:=true
	var winding:=true
	var area:=0.
	for q in pts:
		valid=valid and _inside(q,box) and q.distance_to(p)<=r+EPS
	for j in n-2:
		valid=valid and idx[3*j]==0 and idx[3*j+1]==j+1 and idx[3*j+2]==j+2
		var a:=pts[j+1]-pts[0]
		var b:=pts[j+2]-pts[0]
		var d:=a.x*b.y-a.y*b.x
		winding=winding and d>0.
		area+=.5*d
	triangles+=n-2
	test(valid,"mesh containment and shared indices")
	test(winding,"positive triangle areas")
	return area

func _arc(points:PackedVector2Array,box:Rect2,p:Vector2,r:float,stop:float)->float:
	var length:=0.
	var good:=points.size()>=2
	if good:
		var first:=_on_border(points[0],box)
		var last:=_on_border(points[-1],box)
		if stop<0.:test((first and last) or points[0]==points[-1],"rim meets frame exactly")
		else:
			var tip:=Vector2(p.x+r*sin(stop*TAU),p.y-r*cos(stop*TAU))
			test((first or points[0]==Vector2(p.x,p.y-r)) and
				(last or points[-1]==tip),"progress meets frame or exact endpoint")
	var prev_x:=0.
	var prev_y:=0.
	for i in points.size():
		var q:=points[i]
		# A second Vector2 rounding of q-p can merge distinct samples
		# at a corner when the projected centre is outside the page.
		var x:=q.x-p.x
		var y:=q.y-p.y
		var err:=absf(sqrt(x*x+y*y)-r)
		max_radius_err=maxf(max_radius_err,err)
		good=good and _inside(q,box) and err<EPS
		if i:
			var delta:=atan2(prev_x*y-x*prev_y,prev_x*x+prev_y*y)
			var sag:=r*(1.-cos(delta*.5))
			peak_sag=maxf(peak_sag,sag)
			good=good and delta>0. and sag<.021
			if stop>=0.:
				var middle:=fposmod(atan2(prev_x+x,-prev_y-y),TAU)
				good=good and (middle<=stop*TAU+EPS/r or middle>=TAU-EPS/r)
			else:loss+=.5*r*r*(delta-sin(delta))
			length+=delta*r
		prev_x=x
		prev_y=y
	test(good,"arc direction, coverage, progress, radius or containment")
	return length

func _compare_area(actual:float,ref:float,tolerance:float,is_view:=false)->void:
	if actual==0.:
		peak_miss=maxf(peak_miss,ref)
		if ref>.0001:missed+=1
	test(actual>0. or ref<=.0001,"visible region omitted")
	var diff:=ref-actual
	if ref>=1.:
		var relative:=absf(diff)/ref
		if is_view:peak_sector_relative=maxf(peak_sector_relative,relative)
		else:peak_relative=maxf(peak_relative,relative)
		test(relative<.01,"relative area error above 1 percent")
	if is_view:peak_view=maxf(peak_view,absf(diff))
	else:peak_area=maxf(peak_area,absf(diff))
	test(diff>=-tolerance and diff<=tolerance,"area differs from analytic integral")

func _zone(box:Rect2,p:Vector2,r:float,progress:float,verbose:=false)->void:
	var start_fail:=failures
	var area:=box.grow(-3.)
	var capture:=progress>=0.
	if capture:zones_tested+=1
	else:smoke_tested+=1
	var rim:=Paper.GOLD if capture else Paper.INK
	var fill:=Color(rim,.215) if capture else SMOKE
	var active:=probe.enemy if probe.game.cfg.mission==1 else Paper.LIME
	var weight:=2. if capture else 1.
	var ref:=Reference.new(area,p,r,progress)
	probe.reset()
	probe._area_symbol(box,p,r,fill,rim,progress)
	var actual:=_mesh(area,p,r,fill)
	var visible:=0.
	var done:=0.
	var under:=0.
	loss=0.
	if not probe.disks.is_empty():
		test(probe.disks==[[p,r,fill]] and probe.traces.is_empty() and probe.verts.is_empty(),"whole disk")
		var rings:=[]
		if capture:rings.append([p,r,Paper.INK,3.7,0.,TAU])
		rings.append([p,r,rim,weight,0.,TAU])
		if progress>.001:rings.append([p,r,active,4.,-PI*.5,-PI*.5+TAU*progress])
		test(probe.rings==rings and p.x-r>=area.position.x and p.x+r<=area.end.x and
			p.y-r>=area.position.y and p.y+r<=area.end.y,"whole ring inputs")
		actual=PI*r*r
		visible=TAU*r
		under=visible if capture else 0.
		if progress>.001:done=visible*progress
	else:
		test(probe.rings.is_empty(),"unclipped ring")
		for j in probe.traces.size():
			var trace:Array=probe.traces[j]
			if trace[2]==3.7:
				test(capture and trace[1]==Paper.INK and j+1<probe.traces.size() and
					probe.traces[j+1][0]==trace[0],"understroke follows rim")
				under+=1.
			elif trace[2]==weight:
				test(trace[1]==rim,"rim color")
				visible+=_arc(trace[0],area,p,r,-1.)
				if capture:under-=1.
			else:
				test(progress>.001 and trace[1]==active and trace[2]==4.,"progress color/width")
				done+=_arc(trace[0],area,p,r,progress)
		test(under==0.,"understroke count")
		if actual>0.:
			for corner:Vector2 in [area.position,Vector2(area.end.x,area.position.y),area.end,Vector2(area.position.x,area.end.y)]:
				if (corner.x-p.x)**2+(corner.y-p.y)**2<r*r:
					test(probe.verts.has(corner),"fill includes covered corner")
	var err:=maxf(absf(ref.rim-visible),absf(ref.done-done))
	peak_arc=maxf(peak_arc,err)
	test(err<.002,"visible rim/progress length")
	_compare_area(actual,ref.area,.0004*maxf(1.,ref.rim)+.021*ref.rim)
	peak_corrected=maxf(peak_corrected,absf(ref.area-actual-loss))
	test(absf(ref.area-actual-loss)<.0004*maxf(1.,ref.rim),"area after chord correction")
	if verbose or (failures>start_fail and start_fail<25):
		print("DISK ",area," p=",p," r=",r," progress=",progress," area=",actual," ref=",ref.area,
			" loss=",loss," arc=",visible," vs ",ref.rim," done=",done," vs ",ref.done)

func _ray(rect:Rect2,p:Vector2,t:float,r:float)->Vector2:
	var distance:=r
	for axis in 2:
		var v:=sin(t) if axis==0 else -cos(t)
		if v>0.:distance=minf(distance,(rect.end[axis]-p[axis])/v)
		if v<0.:distance=minf(distance,(rect.position[axis]-p[axis])/v)
	return Vector2(p.x+distance*sin(t),p.y-distance*cos(t))

func _same_border(box:Rect2,a:Vector2,b:Vector2)->bool:
	return (a.x==b.x and (a.x==box.position.x or a.x==box.end.x)) or (
		a.y==b.y and (a.y==box.position.y or a.y==box.end.y))

func _sector(box:Rect2,p:Vector2,heading:float,angle:float,r:float)->void:
	sectors_tested+=1
	var start_fail:=failures
	var rect:=box.grow(-1.)
	var ref:=Reference.new(rect,p,r,-1.,heading,angle)
	probe.reset()
	probe._view_angle(rect,p,-heading,angle,r)
	var actual:=_mesh(rect,p,r,Color(Paper.BONE,.156))
	_compare_area(actual,ref.area,.021*r*2.*angle+.001*r,true)
	test(probe.traces.size()==1 and probe.strokes.size()==3,"view boundary and rays")
	if probe.traces.size()!=1 or probe.strokes.size()!=3:return
	var border:Array=probe.traces[0]
	var line:PackedVector2Array=border[0]
	var good:bool=border[1]==Color(Paper.BONE,.53) and border[2]==1.4 and line.size()>=2
	for i in 3:
		var expected:=_ray(rect,p,heading+[0.,-angle,angle][i],r)
		var s:Array=probe.strokes[i]
		good=good and s[0]==p and _inside(s[1],rect) and expected.distance_to(s[1])<EPS*2.
		good=good and s[2]==Color(Paper.BONE,.83 if i==0 else .52) and s[3]==(1.6 if i==0 else 1.)
	test(good,"view stroke lengths, directions, colors")
	var prev:=-INF
	var sag_loss:=0.
	for i in line.size():
		var q:=line[i]
		var v:=q-p
		var t:=wrapf(atan2(v.x,-v.y)-heading,-PI,PI)
		var d:=v.length()
		good=good and _inside(q,rect) and absf(t)<=angle+2.*EPS/d and t>prev
		good=good and d<=r+EPS and (absf(d-r)<EPS or _on_border(q,rect))
		if i and not _same_border(rect,q,line[i-1]) and absf(d-r)<EPS and absf(line[i-1].distance_to(p)-r)<EPS:
			var dt:=t-prev
			sag_loss+=r*r*.5*(dt-sin(dt))
			good=good and r*(1.-cos(dt*.5))<.021
		prev=t
	test(good,"ordered circular/rectangular view boundary")
	test(absf(ref.area-actual-sag_loss)<.001*r,"sector area after chord correction")
	if failures>start_fail and start_fail<25:
		print("VIEW ",rect," p=",p," r=",r," heading=",heading," a=",angle," area=",actual,
			" ref=",ref.area," loss=",sag_loss," boundary=",line)

func _matrix(box:Rect2,span:float,large:bool)->void:
	var k:=box.size.x/span
	var rect:=box.grow(-3.)
	var half:=rect.size.x*.5
	var c:=rect.get_center()
	var length:=112. if large else 68.
	var progress:=[0.,.0009,.0011,.25,.51,.82,.9999,1.]
	for i in EDGES.size():
		var dir:Vector2=EDGES[i].normalized()
		var at:Vector2=c+EDGES[i]*half
		for m in 5:
			var r:float=[26.*k,40.*k,30.*k,maxf(4.,1.55*k),maxf(4.,11.9*k)][m]
			probe.game.cfg.mission=m if m<3 else 2
			# Move inward across each tangent, the frame, and the inside edge.
			var offsets:=[r+.2,r+.0001,r,r-.0001,r-.001,r-.035,r*.9,r*.25,0.,-r*.5,-r+.001,-r,-r*1.5]
			for j in offsets.size():
				_zone(box,at+dir*offsets[j],r,progress[(i+j)%8] if m<3 else -1.)
			_zone(box,c,r,1. if m<3 else -1.)
		for angle:float in [.73,.272,.122]:
			var heading:=atan2(dir.x,-dir.y)
			for inset:float in [1.01,length*.4,length-2.,length+3.]:
				var pos:Vector2=at-EDGES[i]*inset
				for rot:float in [0.,angle,-angle*.98,1.57,PI]:
					_sector(box,pos,heading+rot,angle,length)
			_sector(box,c,heading,angle,length)

func _summary()->void:
	if failures:print("FAILURES ",reasons)
	print("CASES zones=",zones_tested," smoke=",smoke_tested," views=",sectors_tested,
		" meshes=",meshes," triangles=",triangles," missed=",missed," max_unfilled=",peak_miss)
	print("MAX abs_disk_area=",peak_area," abs_view_area=",peak_view," rim_or_progress_length=",peak_arc,
		" radial_error=",max_radius_err," sagitta=",peak_sag)
	print("MAX relative disk=",peak_relative," view=",peak_sector_relative,
		" (area >= 1), abs_disk_after_chord_correction=",peak_corrected)

# Deterministic samples concentrated near tangencies, moving endpoints and
# simultaneous cuts. Use real projection scales, including fractional layouts.
func _stress(rng:RandomNumberGenerator,count:int)->void:
	for i in count:
		var z:=rng.randi_range(-1,3)
		var large:=z>=0
		var box:=probe.chart_box() if large else probe.mini_box()
		var k:float=box.size.x/(Atlas.RANGE[z] if large else 338.)
		var rect:=box.grow(-3.)
		var n:Vector2=EDGES[rng.randi()%4]
		var along:=n.orthogonal()
		var half:=rect.size.x*.5
		var edge:=rect.get_center()+n*half
		var corner:=edge+along*half
		var offs:=rng.randf_range(-half,half)
		var jitter:=rng.randf_range(-1.,1.)*pow(10.,rng.randf_range(-6.,-1.))
		if i%3==0:
			var r:=112. if large else 68.
			var angle:float=[.73,.272,.122][rng.randi()%3]
			var heading:=rng.randf_range(-TAU,TAU)
			var p:=edge+along*offs-n*rng.randf_range(1.01,r+5.)
			p=p.clamp(box.position+Vector2(4,4),box.end-Vector2(4.01,4.01))
			if i%4==0:
				var v:=corner+n*2.+along*2.-p
				heading=atan2(v.x,-v.y)+[0.,-angle,angle][rng.randi()%3]+jitter
			elif i%4==1:
				p=corner-(n+along)*rng.randf_range(1.01,4.)
			elif i%4==2:
				p=edge-n*(r-2.+jitter)
				heading=atan2(n.x,-n.y)+angle+jitter
			_sector(box,p,heading,angle,r)
			continue
		var m:=rng.randi_range(0,4)
		probe.game.cfg.mission=m%3
		var r:float=[26.,40.,30.][m%3]*k if m<3 else maxf(4.,k*rng.randf_range(1.55,11.9))
		var p:=edge+along*offs
		var progress:=rng.randf()
		match i%8:
			0:p+=n*(r+jitter)
			1:p-=n*(r+jitter)
			2:p=corner+n.rotated(-rng.randf_range(0.,PI*.5))*(r+jitter)
			3:p=corner+n*rng.randf_range(-r,r)+along*rng.randf_range(-r,r)
			4:p=corner-(n+along)*(r+jitter)
			5:
				var t:=atan2(n.x,-n.y)+rng.randf_range(0.,TAU)
				p-=Vector2.UP.rotated(t)*r
				progress=fposmod(t+jitter,TAU)/TAU
			6:p+=n*rng.randf_range(-1.25*r,1.25*r)
			7:
				var focus:=Mission.VILLAGE+(box.get_center()-p-n*rng.randf_range(-r,r))/k
				p=box.get_center()-focus*k+Mission.VILLAGE*k
		_zone(box,p,r,progress if m<3 else -1.)

# Real CanvasItem calls during _draw. Per-sample CPU cost includes the
# projections and draw submission, never rasterization in headless mode.
class Load extends Paper:
	const BATCH:=32
	var large:=false
	var samples:Array[float]=[]
	func _draw()->void:
		begin_page()
		var box:=chart_box() if large else mini_box()
		var rect:=box.grow(-3.)
		var k:=box.size.x/(215. if large else 338.)
		var r:=(40. if large else 30.)*k
		var smoke:=11.9*k
		var pos:=box.position+Vector2(15,35) if large else box.get_center()
		var start:=Time.get_ticks_usec()
		for i in BATCH:
			var t:=(samples.size()*BATCH+i)*.073
			var p:=Vector2(rect.end.x+sin(t)*r*.99,rect.get_center().y)
			_area_symbol(box,p,r,Color(GOLD,.215),GOLD,.5+.49*cos(t))
			_area_symbol(box,rect.position+Vector2(.6*sin(t),.3)*smoke,smoke,SMOKE,INK)
			_view_angle(box.grow(-1.),pos,.8*sin(t),.73,112. if large else 68.)
		samples.append(float(Time.get_ticks_usec()-start)/BATCH)

func _bench()->void:
	var draw:=Load.new()
	ui=draw
	draw.game={"cfg":{"mission":2,"colourblind":false},"age":0.}
	root.add_child(draw)
	for large in [false,true]:
		draw.large=large
		draw.game.cfg.mission=1 if large else 2
		await size_at(Vector2(1280,960) if large else Vector2(1280,720))
		draw.samples.clear()
		for j in 110:
			draw.queue_redraw()
			await process_frame
		await process_frame
		var samples:=draw.samples.slice(10,110)
		test(samples.size()==100,"100 timed batches")
		if samples.is_empty():continue
		samples.sort()
		print("CPU_US large=",large," batches=",samples.size()," sets_per_batch=",Load.BATCH,
			" median=",samples[samples.size()/2]," p95=",samples[floori(.95*samples.size())])
	draw.free()
	quit(1 if failures else 0)
