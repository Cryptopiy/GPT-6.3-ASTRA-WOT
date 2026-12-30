extends RefCounted
## Local, permanent geometry changes. The cached meshes shared by other vehicles stay intact.
const Gun=preload("res://sim/gunnery.gd")
const Geo=preload("res://view/geometry.gd")
var pos:PackedVector3Array
var norms:PackedVector3Array
var uvs:PackedVector2Array
var paint:PackedColorArray
var edges:Dictionary={}
var dest:=PackedInt32Array()
var center:=Vector3.ZERO
var axis:=Vector3.UP
var limit:=0.
var resolution:=.005
var added:=0
var layers:Dictionary={}
var last_depth:=0.
var total_splits:=0
var committed:Array[Dictionary]=[]

func _mid(a:int,b:int)->int:
	var k:=Vector2i(mini(a,b),maxi(a,b))
	if edges.has(k):return edges[k]
	var idx:=pos.size()
	pos.append(pos[a].lerp(pos[b],.5))
	norms.append(norms[a].lerp(norms[b],.5).normalized())
	paint.append(paint[a].lerp(paint[b],.5))
	uvs.append(uvs[a].lerp(uvs[b],.5))
	edges[k]=idx
	added+=1
	return idx

func _emit(a:int,b:int,c:int,depth:int)->void:
	if depth<16 and added<1250:
		var lo:=pos[a].min(pos[b]).min(pos[c])
		var hi:=pos[a].max(pos[b]).max(pos[c])
		if center.distance_squared_to(center.clamp(lo,hi))<limit:
			var ab:=pos[a].distance_squared_to(pos[b])
			var bc:=pos[b].distance_squared_to(pos[c])
			var ca:=pos[c].distance_squared_to(pos[a])
			var maximum:=maxf(ab,maxf(bc,ca))
			if maximum>resolution:
				var ia:=a
				var ib:=b
				var ic:=c
				if maximum==bc:
					ia=b
					ib=c
					ic=a
				elif maximum==ca:
					ia=c
					ib=a
					ic=b
				var halfway:=_mid(ia,ib)
				_emit(ia,halfway,ic,depth+1)
				_emit(halfway,ib,ic,depth+1)
				return
	dest.append(a)
	dest.append(b)
	dest.append(c)

func _pick(ix:PackedInt32Array,mark:Dictionary)->void:
	center=mark.pos
	axis=mark.n
	var ray:Vector3=mark.dir
	var a:=center-ray*.74
	var b:=center+ray*1.07
	var nearest:=INF
	for i in range(0,ix.size(),3):
		var v0:=pos[ix[i]]
		var v1:=pos[ix[i+1]]
		var v2:=pos[ix[i+2]]
		var lo:=v0.min(v1).min(v2)
		var hi:=v0.max(v1).max(v2)
		if mark.pos.distance_squared_to(mark.pos.clamp(lo,hi))>1.18:continue
		var intersect=Geometry3D.segment_intersects_triangle(a,b,v0,v1,v2)
		if intersect==null:continue
		var dst:=a.distance_squared_to(intersect)
		if dst>=nearest:continue
		nearest=dst
		center=intersect
		var n:Vector3=(v1-v0).cross(v2-v0).normalized()
		if n.length_squared()>.1:axis=n if ray.dot(n)<0. else -n

func strike(node:MeshInstance3D,tag:String,mark:Dictionary)->void:
	for old in committed:
		if old.body==mark.body and old.kind==mark.kind and old.pos.distance_squared_to(mark.pos)<.012:return
	committed.append(mark)
	var data:Array=layers.get(tag,Geo.hard_surfaces[tag])
	var mask:=int(mark.kind)
	var punch:=mask==Gun.Outcome.THROUGH
	var glance:=mask==Gun.Outcome.GLANCE
	var radius:=.334 if punch else (.131 if glance else .218)
	if mark.body==2:radius=.143
	var depth:=.157 if punch else (.013 if glance else .062)
	if mark.body==2:depth=.067
	pos=data[Mesh.ARRAY_VERTEX].duplicate()
	norms=data[Mesh.ARRAY_NORMAL].duplicate()
	paint=data[Mesh.ARRAY_COLOR].duplicate()
	uvs=data[Mesh.ARRAY_TEX_UV].duplicate()
	var ix:PackedInt32Array=data[Mesh.ARRAY_INDEX]
	dest=PackedInt32Array()
	edges.clear()
	added=0
	last_depth=0.
	_pick(ix,mark)
	limit=pow(radius*(2.08 if glance else 1.12),2.)
	resolution=pow(radius*.233,2.)
	for i in range(0,ix.size(),3):_emit(ix[i],ix[i+1],ix[i+2],0)
	var scrape:Vector3=mark.dir-axis*axis.dot(mark.dir)
	scrape=scrape.normalized()
	for i in pos.size():
		var delta:=pos[i]-center
		if delta.length_squared()>limit:continue
		var height:=delta.dot(axis)
		if absf(height)>.139:continue
		var flat:=delta-axis*height
		if glance:flat-=scrape*.49*flat.dot(scrape)
		var distance:=flat.length()/radius
		var angle:=sin(47.*pos[i].x+24.*pos[i].y+61.*pos[i].z)
		var r:=distance*(1.+angle*.059)
		if r>1.:continue
		var crater:=1.-smoothstep(.16,.745,r)
		var lip:=smoothstep(.47,.68,r)*(1.-smoothstep(.68,.97,r))
		var shift:=depth*(lip*.23-crater)
		pos[i]+=axis*shift
		last_depth=maxf(last_depth,-shift)
		var tilt:=smoothstep(.06,.346,r)*(1.-smoothstep(.38,.763,r))
		norms[i]=(norms[i]-flat.normalized()*tilt*(depth/radius)*1.93).normalized()
		var color:=paint[i]
		var black:=Color(.055,.046,.038,color.a)
		var metal:=Color(.498,.462,.368,color.a)
		var damaged:=black if punch else Color(.136,.121,.102,color.a)
		if glance:damaged=metal
		paint[i]=color.lerp(damaged,1.-smoothstep(.45,1.,r)).lerp(metal,lip*(.51+.42*angle))
	var new_data:=[]
	new_data.resize(Mesh.ARRAY_MAX)
	new_data[Mesh.ARRAY_VERTEX]=pos
	new_data[Mesh.ARRAY_NORMAL]=norms
	new_data[Mesh.ARRAY_COLOR]=paint
	new_data[Mesh.ARRAY_TEX_UV]=uvs
	new_data[Mesh.ARRAY_INDEX]=dest
	var result:=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,new_data)
	node.mesh=result
	total_splits+=added
	layers[tag]=new_data
