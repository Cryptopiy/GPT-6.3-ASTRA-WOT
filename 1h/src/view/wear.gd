extends RefCounted
## Soft vegetation disturbance is persistent for this battle. Only the small soil tiles
## touched by a blast are retessellated. Their edges reuse the original terrain plane.
const Field=preload("res://sim/field.gd")
const SIZE:=1536
const SCALE:=1.5
var field:Field
var original:Dictionary={}
var tiles:Dictionary={}
var versions:Dictionary={}
var mark_image:Image
var tex:ImageTexture
var previous:Dictionary={}
var applied:=0
var next_upload:=0.
var dirt:=false
var written:=0

func make(terrain:Field,ground:ShaderMaterial,grass:ShaderMaterial)->void:
	field=terrain
	mark_image=Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
	mark_image.fill(Color(0,0,.5,.5))
	tex=ImageTexture.create_from_image(mark_image)
	for mat in [ground,grass]:mat.set_shader_parameter("wear",tex)

func register(id:Vector2i,tile:MeshInstance3D,source:Array)->void:
	original[id]={"mesh":tile.mesh,"data":source}
	tiles[id]=tile

func reset()->void:
	for id in versions:tiles[id].mesh=original[id].mesh
	versions.clear()
	previous.clear()
	applied=0
	next_upload=0.
	dirt=false
	if written:
		mark_image.fill(Color(0,0,.5,.5))
		tex.update(mark_image)
		written=0

func channel(p:Vector2)->Color:
	var k:=Vector2i((p*SCALE+Vector2.ONE*(SIZE*.5)).floor())
	if k.x<0 or k.x>=SIZE or k.y<0 or k.y>=SIZE:return Color(0,0,.5,.5)
	return mark_image.get_pixelv(k)

func stamp(p:Vector2,heading:Vector2,r:float,fire:bool)->void:
	var pos:=p*SCALE+Vector2.ONE*(SIZE*.5)
	var rr:=SCALE*r
	var from:=Vector2i((pos-Vector2.ONE*rr).floor())
	var to:=Vector2i((pos+Vector2.ONE*rr).ceil())
	for i in range(maxi(0,from.x),mini(SIZE,to.x)):
		for j in range(maxi(0,from.y),mini(SIZE,to.y)):
			var delta:=Vector2(i+.5,j+.5)-pos
			var strength:=1.-smoothstep(.36,1.,delta.length()/rr)
			if strength<.01:continue
			var old:=mark_image.get_pixel(i,j)
			var dir:=delta.normalized() if fire else heading
			var heat:=strength if fire else 0.
			var value:=Color(maxf(old.r,strength),maxf(old.g,heat),.5+.49*dir.x,.5+.49*dir.y)
			mark_image.set_pixel(i,j,value)
			written+=1
			dirt=true

func tracks(game)->void:
	for unit in game.units:
		if not unit.live() or unit.drive.speed==0 and absf(unit.drive.turn)<.03:continue
		var origin:=Field.flat(unit.position)
		var ahead:=Field.flat(unit.drive.forward())
		var side:=Vector2(-ahead.y,ahead.x)
		if previous.has(unit.id):
			var then:Dictionary=previous[unit.id]
			if origin.distance_to(then.p)<.22 and ahead.dot(then.f)>.998:continue
		previous[unit.id]={"p":origin,"f":ahead}
		var direction:=ahead*signf(unit.drive.speed)
		for signum in [-1.,1.]:
			var path:Vector2=origin+signum*1.30*side
			var bend:Vector2=(direction+side*signum*.46-ahead*unit.drive.turn*signum).normalized()
			for z in [-1.87,-1.1,-.35,.35,1.1,1.87]:stamp(path+ahead*z,bend,.66,false)

func _rebuild(tile:Vector2i)->void:
	if not original.has(tile):return
	var raw:Array=original[tile].data
	var data:Array=[]
	data.resize(Mesh.ARRAY_MAX)
	var verts:PackedVector3Array=raw[Mesh.ARRAY_VERTEX].duplicate()
	var norms:PackedVector3Array=raw[Mesh.ARRAY_NORMAL].duplicate()
	var ids:=PackedInt32Array()
	var cells:Dictionary=field.cells[tile]
	var detail:Dictionary={}
	for row in 50:
		for col in 50:
			var start:=tile*50+Vector2i(col,row)
			var n:=row*51+col
			if not cells.has(start):
				ids.append_array(PackedInt32Array([n,n+1,n+52,n,n+52,n+51]))
				continue
			for z in 4:
				for x in 4:
					var key:=start*3+Vector2i(x,z)
					if detail.has(key):continue
					detail[key]=verts.size()
					var q:=Vector2(key)*Field.DZ
					verts.append(field.sit(q))
					norms.append(field.surface_normal(q.x,q.y,.315))
			for z in 3:
				for x in 3:
					var a:=start*3+Vector2i(x,z)
					var aa:int=detail[a]
					var bb:int=detail[a+Vector2i.RIGHT]
					var cc:int=detail[a+Vector2i.DOWN]
					var dd:int=detail[a+Vector2i.ONE]
					ids.append_array(PackedInt32Array([aa,bb,dd,aa,dd,cc]))
	data[Mesh.ARRAY_VERTEX]=verts
	data[Mesh.ARRAY_NORMAL]=norms
	data[Mesh.ARRAY_INDEX]=ids
	var revised:=ArrayMesh.new()
	revised.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	tiles[tile].mesh=revised
	versions[tile]=field.cell_version[tile]

func advance(dt:float)->void:
	next_upload-=dt
	var blast:=false
	while applied<field.changed.size():
		var e:=field.changed[applied]
		stamp(e.origin,Vector2.ZERO,e.extent,true)
		applied+=1
		blast=true
	if blast:
		for tile in field.cell_version:
			if versions.get(tile,-1)!=field.cell_version[tile]:_rebuild(tile)
	if dirt and (next_upload<=0. or blast):
		tex.update(mark_image)
		next_upload=.131
		dirt=false
