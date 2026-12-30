extends RefCounted
static var hard_surfaces:Dictionary={}
static var _cache:Dictionary={}

static func fetch(label:String)->ArrayMesh:
	if _cache.has(label):return _cache[label]
	var file:=FileAccess.open("res://art/geo/"+label+".bin",FileAccess.READ)
	assert(file!=null,label)
	var count:=file.get_32()
	var total:=file.get_32()
	var length:=file.get_32()
	var bytes:=file.get_buffer(file.get_length()-12).decompress(length,FileAccess.COMPRESSION_DEFLATE)
	assert(bytes.size()==length,label)
	var data:=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=bytes.slice(0,12*count).to_vector3_array()
	data[Mesh.ARRAY_NORMAL]=bytes.slice(12*count,24*count).to_vector3_array()
	data[Mesh.ARRAY_TEX_UV]=bytes.slice(24*count,32*count).to_vector2_array()
	data[Mesh.ARRAY_COLOR]=bytes.slice(32*count,48*count).to_color_array()
	var offset:=48*count+total*4
	data[Mesh.ARRAY_INDEX]=bytes.slice(48*count,offset).to_int32_array()
	var lods:Dictionary={}
	while offset<bytes.size():
		var error:=bytes.decode_float(offset)
		var n:=bytes.decode_u32(offset+4)
		offset+=8
		if n<total:lods[error]=bytes.slice(offset,offset+n*4).to_int32_array()
		offset+=n*4
	assert(data[Mesh.ARRAY_INDEX].size()==total)
	if label.begins_with("hull") or label.begins_with("tower_") or label.begins_with("gun_"):hard_surfaces[label]=data
	var result:=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],lods)
	result.resource_name=label
	_cache[label]=result
	return result

static func part(parent:Node3D,label:String,mat:Material,shadow:=true)->MeshInstance3D:
	var item:=MeshInstance3D.new()
	item.name=label
	item.mesh=fetch(label)
	item.material_override=mat
	if not shadow:item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item

static func batch(parent:Node3D,model:Mesh,mat:Material,poses,shadow:=true,colors=null)->MultiMeshInstance3D:
	var item:=MultiMeshInstance3D.new()
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=colors!=null
	mm.mesh=model
	mm.instance_count=poses.size()
	for i in poses.size():
		mm.set_instance_transform(i,poses[i])
		if colors!=null:mm.set_instance_color(i,colors[i])
	item.multimesh=mm
	item.material_override=mat
	if not shadow:item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item
