extends RefCounted

## The valley in metres. The simulation never needs to instantiate a Node.
## See lab/earth.py for the survey, grid construction and map authoring.
signal broken(p: Vector3, kind: String)
signal crumbling(p:Vector3,extent:Vector3,axis:Vector3)

const SIZE := 1281
const SPAN := 640
const LIMIT := 600.0
const STEP := 16
const CELLS := 80
const NAV := 301
const PITCH := 4.0
const DECK := 3.25
const WATER := 0.0
const S = preload("res://valley/scenery.gd")
const MATERIAL := ["stone", "wood", "wood", "stone", "metal", "stone", "wood", "stone", "stone", "metal", "wood", "wood", "wood", "wood", "wood", "wood", "leaf", "leaf", "wood", "stone", "stone", "wood", "metal"]

var rev: int = 0
var props: Array[S] = []
# One append-only list, consumed with a cursor by the stage. No simulation
# decisions depend on the render rate or whether the stage has been created.
var changes: Array[Dictionary] = []
var _terrain: PackedFloat32Array
var _surface: PackedByteArray
var _left: PackedFloat32Array
var _right: PackedFloat32Array
var _maxima: PackedFloat32Array
var _cost: PackedFloat32Array
var _cells: Array[Array] = []
var _fixed: Array[Array] = []
var _breakable: Array[Array] = []
var _dirty: Array[S] = []
var _nav: AStarGrid2D
var _atlas: Image
var _stamp: int = 0

func _init() -> void:
	var f := FileAccess.open("res://valley/river.bin",FileAccess.READ)
	var magic := f.get_32()
	var size := f.get_32()
	var count := f.get_32()
	var version := f.get_32()
	assert(magic==0x53414646 and size==SIZE and version==1)
	_terrain=f.get_buffer(4*SIZE*SIZE).to_float32_array()
	_surface=f.get_buffer(SIZE*SIZE)
	_left=f.get_buffer(SIZE*4).to_float32_array()
	_right=f.get_buffer(SIZE*4).to_float32_array()
	var data := f.get_buffer(count*40).to_float32_array()
	_maxima=f.get_buffer(CELLS*CELLS*4).to_float32_array()
	_cost=f.get_buffer(NAV*NAV*4).to_float32_array()
	f.close()
	_cells.resize(CELLS*CELLS)
	_fixed.resize(CELLS*CELLS)
	_breakable.resize(CELLS*CELLS)
	props.resize(count)
	for i in count:
		var q := S.new(i,data)
		props[i]=q
		# Separate collision and sight indexes keep tank ground checks cheap.
		# Expand both by a margin to allow a one-cell query of a whole hull.
		var pad := maxf(q.crown,5.0)
		var lo := q.p-q.bounds-Vector2(pad,pad)
		var hi := q.p+q.bounds+Vector2(pad,pad)
		for j in range(clampi(int(lo.y+SPAN)>>4,0,CELLS-1),clampi(int(hi.y+SPAN)>>4,0,CELLS-1)+1):
			for k in range(clampi(int(lo.x+SPAN)>>4,0,CELLS-1),clampi(int(hi.x+SPAN)>>4,0,CELLS-1)+1):
				var slot := j*CELLS+k
				_cells[slot].append(q)
				if q.solid:
					_fixed[slot].append(q)
				elif q.fragile:
					_breakable[slot].append(q)

func atlas() -> Image:
	if _atlas==null:
		_atlas=Image.new()
		_atlas.load_png_from_buffer(FileAccess.get_file_as_bytes("res://valley/map.bin"))
	return _atlas

func reset() -> void:
	changes.clear()
	if _dirty.is_empty():
		return
	var blocked := false
	for q in _dirty:
		if q.down and q.solid:
			blocked=true
		q.down=false
		q.fatigue=0.0
		q.glass.clear()
		q.dirty=false
	if blocked:
		rev+=1
		if _nav!=null:
			for q in _dirty:
				if q.solid:
					_rebuild_area(q)
	_dirty.clear()

func height(p: Vector2) -> float:
	if absf(p.x)<=9.05 and absf(p.y)<=32.0:
		return DECK
	return bed(p)

## Piecewise planar interpolation using the actual NE-SW diagonals.
func bed(p: Vector2) -> float:
	var u := clampf(p.x+SPAN,0.0,1279.9999)
	var v := clampf(p.y+SPAN,0.0,1279.9999)
	var i := int(u)+SIZE*int(v)
	u-=int(u)
	v-=int(v)
	if u+v<=1.0:
		return _terrain[i]*(1.0-u-v)+_terrain[i+1]*u+_terrain[i+SIZE]*v
	return _terrain[i+SIZE+1]*(u+v-1.0)+_terrain[i+1]*(1.0-v)+_terrain[i+SIZE]*(1.0-u)

func traction(p: Vector2) -> float:
	if absf(p.x)<=9.05 and absf(p.y)<=32:
		return 1.04
	return (_surface[clampi(roundi(p.x)+SPAN,0,1280)+SIZE*clampi(roundi(p.y)+SPAN,0,1280)]&127)*.01

func road(p: Vector2) -> bool:
	if absf(p.x)<=9.05 and absf(p.y)<=32:
		return true
	return _surface[clampi(roundi(p.x)+SPAN,0,1280)+SIZE*clampi(roundi(p.y)+SPAN,0,1280)]>=128

func wet(p: Vector2) -> bool:
	return absf(p.y)<58 and height(p)<-.025

# Deck height belongs to vehicles crossing the bridge, bed height to waders.
func depth_at(p: Vector2) -> float:
	if absf(p.y)>58.:return 0.
	return maxf(0.,WATER-height(p))

func _slot(p: Vector2) -> int:
	return clampi(int(p.x+SPAN)>>4,0,79)+CELLS*clampi(int(p.y+SPAN)>>4,0,79)

func _deep(p: Vector2, r: float) -> bool:
	if absf(p.y)>54+r:
		return false
	var j := clampi(roundi(p.x)+SPAN,0,1280)
	if p.y>_left[j]-r and p.y<_right[j]+r:
		return true
	# Prevent lateral access into deep water at ford and bridge edges.
	if r>.5:
		var a := maxi(j-roundi(r),0)
		var b := mini(j+roundi(r),1280)
		return (p.y>_left[a] and p.y<_right[a]) or (p.y>_left[b] and p.y<_right[b])
	return false

# Godot's Object.free() is reserved, so this query is called is_free().
func is_free(p: Vector2, r: float=2.0) -> bool:
	return _open_for(p,r,false)

func _open_for(p: Vector2, r:float, wading:bool)->bool:
	if absf(p.x)>LIMIT-r or absf(p.y)>LIMIT-r or (not wading and _deep(p,r)):
		return false
	if r<=5.0:
		for q: S in _fixed[_slot(p)]:
			if not q.down and q.distance_squared(p)<r*r:
				return false
	else:
		for j in range(int(p.y-r+SPAN)>>4,(int(p.y+r+SPAN)>>4)+1):
			for i in range(int(p.x-r+SPAN)>>4,(int(p.x+r+SPAN)>>4)+1):
				for q: S in _fixed[j*CELLS+i]:
					if not q.down and q.distance_squared(p)<r*r:
						return false
	return true

func resolve(p: Vector2, r: float) -> Vector2:
	return _resolve(p,r,false)

func drive_surface()->bool:
	return not _cells.is_empty()

func resolve_hull(p: Vector2, r: float) -> Vector2:
	return _resolve(p,r,true)

func _resolve(p:Vector2,r:float,wading:bool)->Vector2:
	var edge := LIMIT-r
	var out := p.clampf(-edge,edge)
	for pass_id in 5:
		var prior := out
		# Spawn, orders and AI routes still choose bridges and safe fords.
		# A manually driven hull can enter the water anywhere along the bank.
		if not wading and _deep(out,r):
			var j := roundi(out.x)+SPAN
			var low := _left[j]-r-.03
			var high := _right[j]+r+.03
			var q := Vector2(out.x,low if absf(out.y-low)<absf(out.y-high) else high)
			var span := absf(q.y-out.y)
			# The closest legal point to a ford's lip may be on its side.
			for ford in [-345.,0.,350.]:
				var width := (15. if ford<0. else (13. if ford>0. else 7.)) - r
				var offset := absf(out.x-ford)-width
				if offset<span and absf(out.x-ford)<32:
					var test := Vector2(clampf(out.x,ford-width,ford+width),out.y)
					if not _deep(test,r):
						q=test
						span=offset
			out=q
		for q: S in _fixed[_slot(out)]:
			if q.down:
				continue
			var diff := out-q.p
			var local := Vector2(diff.dot(q.u),diff.dot(q.v))
			var push := local-local.clamp(-q.size,q.size)
			var d2 := push.length_squared()
			if d2>=r*r:
				continue
			if d2>.0000001:
				push*=((r+.004)/sqrt(d2)-1.0)
			else:
				var off := q.size-local.abs()
				if off.x<off.y:
					push.x=(r+off.x+.004)*(-1 if local.x<0 else 1)
				else:
					push.y=(r+off.y+.004)*(-1 if local.y<0 else 1)
			out+=q.u*push.x+q.v*push.y
		out=out.clampf(-edge,edge)
		if out==prior:
			return out
	if _open_for(out,r,wading):
		return out
	# Congested corners such as adjacent silo foundations.
	for ring in range(1,17):
		for ray in 12:
			var test := out+Vector2.from_angle(ray*TAU/12.0)*(ring*.93)
			if _open_for(test,r,wading):
				return test
	return out

func _touch(q: S) -> void:
	if not q.dirty:
		_dirty.append(q)
		q.dirty=true

func _smash(q: S, dir: Vector2, contact:=Vector3.INF) -> void:
	if q.down:
		return
	_touch(q)
	q.down=true
	if q.solid:
		rev+=1
		if _nav!=null:
			_rebuild_area(q)
	var p := Vector3(q.p.x,q.y,q.p.y)
	var record:Dictionary={"op":"break","id":q.id,"p":p,"dir":dir.normalized()}
	if contact.is_finite():record.point=contact
	changes.append(record)
	broken.emit(p,MATERIAL[q.kind])
	if q.kind==S.HOUSE or q.kind==S.BARN or q.kind==S.SHED:
		crumbling.emit(p,Vector3(q.size.x,q.h,q.size.y),Vector3(q.u.x,0,q.u.y))

func rush(p: Vector2, direction: Vector2, speed: float, heavy: bool) -> void:
	if absf(speed)<.055:
		return
	var radius := 1.83 if heavy else 1.72
	for q: S in _breakable[_slot(p)]:
		if q.down or q.distance_squared(p)>radius*radius:
			continue
		_smash(q,direction if speed>=0. else -direction)

static func _barrier(q:S)->bool:
	return q.kind==S.WALL or q.kind==S.LOGS or (q.kind==S.BLOCK and q.h<1.5)

static func _work(q:S)->float:
	if q.kind==S.LOGS:return 3.
	if q.kind==S.BLOCK:return 2.4
	return 2. if q.h>1.55 else 1.65

# Kinetic work is represented as a speed reduction. The second component
# drives a single suspension impulse. Props leave the index logically on
# first contact, so neither effect can repeat on the same broken obstacle.
func hull_contact(p:Vector2,forward:Vector2,motion:Vector2,speed:float,heavy:bool,dt:float,pressing:bool)->Vector2:
	var side:=Vector2(-forward.y,forward.x)
	var resistance:=0.
	var bump:=0.
	var mass_scale:=.79 if heavy else 1.
	for q:S in _cells[_slot(p)]:
		if q.down or (not q.fragile and not _barrier(q)):continue
		var delta:=q.p-p
		if absf(delta.x)>q.bounds.x+3.7 or absf(delta.y)>q.bounds.y+3.7:continue
		# Four separating axes. Include the hull extremities before the
		# three support circles resolve a solid object and stop the vehicle.
		var fu:=absf(forward.dot(q.u))
		var fv:=absf(forward.dot(q.v))
		var along:=delta.dot(forward)
		var across:=delta.dot(side)
		if absf(along)>3.22+fu*q.size.x+fv*q.size.y:continue
		if absf(across)>1.63+fv*q.size.x+fu*q.size.y:continue
		var u:=delta.dot(q.u)
		var v:=delta.dot(q.v)
		if absf(u)>q.size.x+3.22*fu+1.63*fv:continue
		if absf(v)>q.size.y+3.22*fv+1.63*fu:continue
		var nearest:=delta-q.u*clampf(u,-q.size.x,q.size.x)-q.v*clampf(v,-q.size.y,q.size.y)
		var cosine:=motion.dot(nearest.normalized())
		if cosine<.015 and nearest.length_squared()>.02:continue
		var hit_speed:=speed*maxf(.08,cosine)
		var cost:=.08
		if _barrier(q):
			var capacity:=_work(q)
			var gate:=capacity*1.98*mass_scale*sqrt(maxf(.0,1.-q.fatigue/capacity))
			if hit_speed<gate:
				# Continued throttle can push a wall over from rest. A hull
				# that is merely parked alongside it applies no breaking force.
				if not pressing or cosine<.16:continue
				_touch(q)
				q.fatigue+=dt*1.16*cosine/mass_scale
				if q.fatigue<capacity:continue
			cost=.16+capacity*.065
		else:
			match q.kind:
				S.HAZEL:cost=.016
				S.FENCE:cost=.065
				S.BOX,S.DRUM:cost=.048
				S.HAY:cost=.056
				S.CART,S.POLE:cost=.1
				S.OAK,S.FIR,S.POPLAR,S.APPLE:cost=.074+q.size.x*.29
				S.SHED:cost=.19
			if speed<.05 and not pressing:continue
		var drag:=cost*mass_scale*lerpf(.42,1.,clampf(cosine,0.,1.))
		resistance+=drag
		bump=maxf(bump,clampf(.16+drag*2.6,.15,1.)*lerpf(.43,1.,smoothstep(.7,9.,speed)))
		_smash(q,motion,Vector3(p.x+nearest.x,q.y+.8,p.y+nearest.y))
	return Vector2(minf(.53,resistance),bump)

func impact(hit: Dictionary, power: float, direction: Vector3) -> void:
	if hit.is_empty():
		return
	var p: Vector3=hit.p
	var at := Vector2(p.x,p.z)
	var fwd := Vector2(direction.x,direction.z)
	var id := int(hit.get("id",-1))
	var kind: String=hit.kind
	if kind=="water":
		changes.append({"op":"water","p":p,"power":power})
	elif id<0:
		changes.append({"op":"pit","p":p,"n":hit.n,"power":power,"mat":kind})
	else:
		var q := props[id]
		if kind=="glass":
			_touch(q)
			var key := q.pane(p)
			if key>=0:
				q.glass[key]=true
				changes.append({"op":"pane","p":p,"id":id,"n":hit.n,"key":key})
				broken.emit(p,"glass")
		if q.fragile:
			_smash(q,fwd,p)
		elif (q.kind==S.BARN or q.kind==S.HOUSE) and kind!="glass" and not q.down:
			_touch(q)
			var resistance:=5.2 if q.kind==S.BARN else (11.8 if q.h>8.65 else 8.6)
			q.fatigue+=power if power>=1.5 else power*.60
			if q.fatigue>=resistance:_smash(q,fwd,p)
		elif _barrier(q):
			_touch(q)
			q.fatigue+=power
			if q.fatigue>=_work(q):
				_smash(q,fwd)
		if not q.down and kind!="glass":
			changes.append({"op":"scar","p":p,"id":id,"n":hit.n,"power":power,"mat":kind})
	if power>1.5:
		var radius := 1.65+power*.91
		for q: S in _breakable[_slot(at)]:
			if not q.down and absf(q.y-p.y)<radius and q.distance_squared(at)<radius*radius:
				_smash(q,q.p-at if q.p!=at else fwd)

## Traverse 16 m cells in depth order. A conservative height bound avoids
## marching through air. All t values are fractions of a finite segment.
func cast(a: Vector3, b: Vector3, mode: int=0) -> Dictionary:
	_stamp+=1
	var best := 1.000001
	var answer := {}
	var ab := b-a
	var start := Vector2(a.x,a.z)
	var delta := Vector2(ab.x,ab.z)
	var length := delta.length()
	var ix := floori((a.x+SPAN)/STEP)
	var iz := floori((a.z+SPAN)/STEP)
	var sx := signi(signf(ab.x))
	var sz := signi(signf(ab.z))
	var dx := absf(STEP/ab.x) if sx!=0 else INF
	var dz := absf(STEP/ab.z) if sz!=0 else INF
	var tx := (((ix+(1 if sx>0 else 0))*STEP-SPAN)-a.x)/ab.x if sx!=0 else INF
	var tz := (((iz+(1 if sz>0 else 0))*STEP-SPAN)-a.z)/ab.z if sz!=0 else INF
	var t0 := 0.
	var inv_y := 1.0/ab.y if absf(ab.y)>.0000001 else 0.
	var ceiling := maxf(a.y,b.y)
	var floor_y := minf(a.y,b.y)
	while t0<best and t0<=1.0:
		var t1 := minf(1.,minf(tx,tz))
		if ix>=0 and iz>=0 and ix<CELLS and iz<CELLS:
			var idx := ix+iz*CELLS
			var near_y := a.y+ab.y*t0
			var far_y := a.y+ab.y*t1
			for q: S in _cells[idx]:
				if q.stamp==_stamp or q.down:
					continue
				q.stamp=_stamp
				if q.y+q.h<floor_y or q.y-2.75>ceiling:
					continue
				if mode==2 and not q.solid and q.kind!=S.SHED and q.kind!=S.BEAM:
					continue
				if q.kind==S.HAZEL and mode!=1:
					continue
				if mode==1 and (q.kind==S.FENCE or q.kind==S.POLE or q.kind==S.BOX or q.kind==S.DRUM):
					continue
				var offset := start-q.p
				# Only a narrow core of a tree crown completely hides a tank.
				var leafy := mode==1 and q.crown>0.0 and ceiling>q.y+q.h*.34
				var radius := q.crown if leafy else maxf(q.bounds.x,q.bounds.y)*1.42
				if absf(offset.cross(delta))>radius*length+.0001:
					continue
				var locals := Vector3(offset.dot(q.u),a.y-q.y,offset.dot(q.v))
				var ray := Vector3(delta.dot(q.u),ab.y,delta.dot(q.v))
				var w := q.size.x
				var d := q.size.y
				var low := -1.35 if q.kind<=S.STONE else -.24
				var high := q.h
				if q.kind==S.BEAM:
					low=0.
				if q.kind>=S.OAK and q.kind<=S.APPLE:
					if leafy:
						low=high*(.24 if q.kind==S.FIR else .37)
						w=q.crown*.7
						d=w
					else:
						high*=.67
				if q.kind==S.HAZEL:
					w*=.72
					d*=.72
					high*=.85
				# A slab test without divisions on parallel axes.
				var enter := 0.
				var leave := best
				var axis := -1
				if absf(ray.x)<.0000001:
					if absf(locals.x)>w:
						continue
				else:
					var ta := (-w-locals.x)/ray.x
					var tb := (w-locals.x)/ray.x
					enter=maxf(0.,minf(ta,tb))
					leave=minf(leave,maxf(ta,tb))
					if enter>leave:
						continue
					axis=0
				if absf(ray.z)<.0000001:
					if absf(locals.z)>d:
						continue
				else:
					var ta := (-d-locals.z)/ray.z
					var tb := (d-locals.z)/ray.z
					if minf(ta,tb)>enter:
						axis=2
						enter=minf(ta,tb)
					leave=minf(leave,maxf(ta,tb))
					if enter>leave:
						continue
				if inv_y==0.:
					if locals.y<low or locals.y>high:
						continue
				else:
					var ta := (low-locals.y)*inv_y
					var tb := (high-locals.y)*inv_y
					if minf(ta,tb)>enter:
						axis=1
						enter=minf(ta,tb)
					leave=minf(leave,maxf(ta,tb))
					if enter>leave:
						continue
				if enter>=best or enter>1.0:
					continue
				var normal := -ab.normalized()
				match axis:
					0: normal=Vector3(q.u.x,0.,q.u.y)*-signf(ray.x)
					1: normal=Vector3.UP*-signf(ray.y)
					2: normal=Vector3(q.v.x,0.,q.v.y)*-signf(ray.z)
				# Cut the two sloping roof planes from the building prism.
				if q.kind<=S.SHED:
					var roof := minf(q.h*.42,q.size.y*.72)
					var miss := false
					for side in [-1.,1.]:
						var slope := float(side)*roof/d
						var dist := locals.y+slope*locals.z-q.h
						var aim := ray.y+slope*ray.z
						if absf(aim)<.0000001:
							if dist>0.: miss=true
						elif aim>0.:
							leave=minf(leave,-dist/aim)
						elif -dist/aim>enter:
							enter=-dist/aim
							normal=Vector3(q.v.x*slope,1.,q.v.y*slope).normalized()
					if miss or enter>leave or enter>=best or enter>1.:
						continue
				var point := a+ab*enter
				var mat: String="leaf" if leafy else MATERIAL[q.kind]
				if mode==0 and (q.kind==S.HOUSE or q.kind==S.MILL):
					var pane := q.pane(point)
					if pane>=0 and not q.glass.has(pane):
						mat="glass"
				best=enter
				answer={"p":point,"n":normal,"id":q.id,"kind":mat}
			if minf(near_y,far_y)<=_maxima[idx]+.002 and t0<best:
				var stop := minf(t1,best)
				var steps := maxi(ceili((stop-t0)*length*(.81 if mode==1 else 1.58)),1)
				var t := t0
				for j in range(steps+1):
					t=lerpf(t0,stop,j/float(steps))
					var at := start+delta*t
					if a.y+ab.y*t>maxf(WATER,height(at)):
						continue
					var prev := maxf(t0,t-(stop-t0)/steps)
					if j>0:
						for k in 8:
							var mid := (prev+t)*.5
							if a.y+ab.y*mid>maxf(WATER,height(start+delta*mid)):
								prev=mid
							else:
								t=mid
					at=start+delta*t
					var ht := height(at)
					var n := Vector3.UP
					var terrain := "soil"
					if ht<0:
						terrain="water"
					elif absf(at.x)<=9.05 and absf(at.y)<=32.:
						terrain="metal"
					else:
						var slope_x := height(at-Vector2(.4,0))-height(at+Vector2(.4,0))
						var slope_z := height(at-Vector2(0,.4))-height(at+Vector2(0,.4))
						n=Vector3(slope_x,.8,slope_z).normalized()
					return {"p":Vector3(at.x,maxf(WATER,ht),at.y),"n":n,"id":-1,"kind":terrain}
		if t1>=1. or best<=t1:
			break
		t0=t1
		if tx<=tz:
			ix+=sx
			tx+=dx
		else:
			iz+=sz
			tz+=dz
	return answer

## AStarGrid2D performs the search in native code. A destroyed wall only
## updates the small portion of the clearance field that it occupied.
func _prepare_nav() -> void:
	_nav=AStarGrid2D.new()
	_nav.region=Rect2i(0,0,NAV,NAV)
	_nav.cell_size=Vector2(PITCH,PITCH)
	_nav.offset=Vector2(-LIMIT,-LIMIT)
	_nav.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_nav.default_compute_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	_nav.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	_nav.update()
	for j in NAV:
		for i in NAV:
			var weight := _cost[i+NAV*j]
			if weight<=0. or i==0 or j==0 or i==NAV-1 or j==NAV-1:
				_nav.set_point_solid(Vector2i(i,j))
			elif weight>1.:
				_nav.set_point_weight_scale(Vector2i(i,j),weight)
	for q in props:
		if q.solid and not q.down:
			_rebuild_area(q,true)

func _point(p: Vector2) -> Vector2i:
	return Vector2i(roundi((p.x+LIMIT)/PITCH),roundi((p.y+LIMIT)/PITCH)).clampi(0,NAV-1)

func _rebuild_area(q: S, first: bool=false) -> void:
	var a := _point(q.p-q.bounds-Vector2(3,3))
	var b := _point(q.p+q.bounds+Vector2(3,3))
	for j in range(a.y,b.y+1):
		for i in range(a.x,b.x+1):
			var p := Vector2(i*PITCH-LIMIT,j*PITCH-LIMIT)
			if first:
				if q.distance_squared(p)<8.41:
					_nav.set_point_solid(Vector2i(i,j))
			else:
				_nav.set_point_solid(Vector2i(i,j),_cost[i+NAV*j]<=0. or not is_free(p,2.9))

func _nearby(p: Vector2) -> Vector2i:
	var v := _point(p)
	if not _nav.is_point_solid(v):
		return v
	var solution := v
	var best := INF
	for ring in range(1,24):
		for j in range(maxi(1,v.y-ring),mini(NAV-2,v.y+ring)+1):
			for i in range(maxi(1,v.x-ring),mini(NAV-2,v.x+ring)+1):
				if abs(i-v.x)!=ring and abs(j-v.y)!=ring:
					continue
				var d := p.distance_squared_to(Vector2(i*PITCH-LIMIT,j*PITCH-LIMIT))
				if d<best and not _nav.is_point_solid(Vector2i(i,j)):
					solution=Vector2i(i,j)
					best=d
		if best<INF:
			break
	return solution

func _line_free(a: Vector2, b: Vector2, avoid: PackedVector2Array) -> bool:
	for wreck in avoid:
		if Geometry2D.get_closest_point_to_segment(wreck,a,b).distance_squared_to(wreck)<17.64:
			return false
	var n := ceili(a.distance_to(b)*.67)
	for j in range(1,n):
		if not is_free(a.lerp(b,j/float(n)),2.42):
			return false
	return true

func route(from: Vector2, to: Vector2, avoid: PackedVector2Array=PackedVector2Array()) -> PackedVector2Array:
	if _nav==null:
		_prepare_nav()
	var restore: Array[Vector2i]=[]
	for wreck in avoid:
		var center := _point(wreck)
		# The bridge has two real lanes but only three raster columns.
		# Keep one side open beside a central wreck and bias that lane below.
		var on_bridge := absf(wreck.x)<=6. and absf(wreck.y)<=61.
		for j in range(maxi(1,center.y-2),mini(NAV-2,center.y+2)+1):
			for i in range(maxi(1,center.x-2),mini(NAV-2,center.x+2)+1):
				var cell := Vector2i(i,j)
				if _nav.is_point_solid(cell):
					continue
				var test := Vector2(i*PITCH-LIMIT,j*PITCH-LIMIT)
				if on_bridge and absf(test.x)==4.:
					test.x=signf(test.x)*5.12
				if test.distance_squared_to(wreck)<22.09:
					restore.append(cell)
					_nav.set_point_solid(cell)
	var first := _nearby(from)
	var last := _nearby(to)
	var path := _nav.get_point_path(first,last,true)
	for cell in restore:
		_nav.set_point_solid(cell,false)
	if path.is_empty():
		return path
	for wreck in avoid:
		if absf(wreck.x)>6. or absf(wreck.y)>61.:
			continue
		for i in path.size():
			var p := path[i]
			if absf(p.x)==4. and absf(p.y-wreck.y)<14.:
				p.x=signf(p.x)*5.12
				if is_free(p,2.5):
					path[i]=p
	# Adjust endpoints and smooth 45° turns locally. A short lookahead
	# preserves road preference and keeps large route requests bounded.
	if is_free(from) and _line_free(from,path[0],PackedVector2Array()):
		if path.size()==1:
			path.insert(0,from)
		else:
			path[0]=from
	if path[-1].distance_squared_to(to)<225. and is_free(to) and _line_free(path[-1],to,avoid):
		if path.size()==1:
			path.append(to)
		else:
			path[-1]=to
	var points := PackedVector2Array([path[0]])
	var j := 0
	while j<path.size()-1:
		var k := mini(path.size()-1,j+11)
		while k>j+1:
			if _line_free(path[j],path[k],avoid):
				break
			k-=1
		points.append(path[k])
		j=k
	return points
