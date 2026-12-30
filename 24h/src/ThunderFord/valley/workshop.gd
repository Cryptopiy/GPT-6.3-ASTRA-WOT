extends RefCounted

## GPU resources are loaded once per game. All source maps and mesh bakers
## live in lab; the shipped runtime reads only these deterministic buffers.
var models: Array[ArrayMesh]=[]
var names: PackedStringArray=[]
var triangles: PackedInt32Array=[]
var placements: PackedFloat32Array
var materials: Dictionary={}
var contour: Texture2D
var harvest: Texture2D
var sky_map: Texture2D
var foliage: Texture2DArray
var residue: Texture2DArray
var earth: ShaderMaterial
var water: ShaderMaterial
var clouds: ShaderMaterial
var painted: ShaderMaterial
var leafy: ShaderMaterial
var backdrop: StandardMaterial3D

func _picture(key: String, mipmaps: bool=true) -> Texture2D:
	var im := Image.new()
	var error := im.load_png_from_buffer(FileAccess.get_file_as_bytes("res://valley/"+key+".bin"))
	assert(error==OK,key)
	if mipmaps:
		im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func _tiles(key: String) -> Texture2DArray:
	var f := FileAccess.open("res://valley/"+key+".bin",FileAccess.READ)
	var arr: Array[Image]=[]
	var count := f.get_32()
	arr.resize(count)
	for i in count:
		var im := Image.new()
		var size := f.get_32()
		var error := im.load_png_from_buffer(f.get_buffer(size))
		assert(error==OK,key)
		im.generate_mipmaps()
		arr[i]=im
	f.close()
	var tex := Texture2DArray.new()
	var result := tex.create_from_images(arr)
	assert(result==OK,key)
	return tex

func material(shader: Shader, attrs: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader=shader
	for param in attrs:
		mat.set_shader_parameter(param,attrs[param])
	return mat

func assemble() -> void:
	contour=_picture("contours",false)
	harvest=_picture("harvest")
	sky_map=_picture("clouds")
	foliage=_tiles("canopy")
	residue=_tiles("residue")
	var furrows := _tiles("furrows")
	earth=material(preload("res://valley/earth.gdshader"),{
		"contours":contour,"harvest":harvest,"field":_picture("field"),"loam":_tiles("loam"),"furrows":furrows
	})
	water=material(preload("res://valley/current.gdshader"),{"wavelets":_picture("wavelets"),"bank_profile":_picture("banks",false),"contours":contour,"dome":sky_map})
	clouds=material(preload("res://valley/cloudbank.gdshader"),{"dome":sky_map})
	painted=material(preload("res://valley/facing.gdshader"),{"tile":_tiles("joinery"),"grain":_tiles("grain")})
	leafy=material(preload("res://valley/leaves.gdshader"),{"canopy":foliage})
	backdrop=StandardMaterial3D.new()
	backdrop.vertex_color_use_as_albedo=true
	backdrop.vertex_color_is_srgb=true
	backdrop.cull_mode=BaseMaterial3D.CULL_DISABLED
	backdrop.roughness=1.
	_load_meshes()

func _load_meshes() -> void:
	var f := FileAccess.open("res://valley/craft.bin",FileAccess.READ)
	var magic := f.get_32()
	assert(magic==0x46524554)
	var length := f.get_32()
	var bytes := f.get_buffer(f.get_length()-8).decompress(length,FileAccess.COMPRESSION_DEFLATE)
	f.close()
	var count := bytes.decode_u32(0)
	var pos := 4
	models.resize(count)
	names.resize(count)
	triangles.resize(count)
	var finishes: Array[Material]=[painted,leafy,backdrop]
	for i in count:
		var size := bytes.decode_u32(pos)
		pos+=4
		names[i]=bytes.slice(pos,pos+size).get_string_from_utf8()
		pos+=size
		var kind := bytes.decode_u32(pos)
		var channels := bytes.decode_u32(pos+4)
		pos+=8
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		for j in channels:
			var slot := bytes.decode_u32(pos)
			var n := bytes.decode_u32(pos+4)
			pos+=8
			arrays[slot]=bytes_to_var(bytes.slice(pos,pos+n))
			pos+=n
		var mesh := ArrayMesh.new()
		mesh.resource_name=names[i]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(0,finishes[kind])
		triangles[i]=arrays[Mesh.ARRAY_INDEX].size()/3
		models[i]=mesh
	var final_size := bytes.decode_u32(pos)
	placements=bytes_to_var(bytes.slice(pos+4,pos+4+final_size))

func quality(k: int) -> void:
	earth.set_shader_parameter("detail_range",[92.,145.,226.][k])
	earth.set_shader_parameter("contact_range",[28.,78.,124.][k])
	leafy.set_shader_parameter("breeze",[.71,1.,1.12][k])
	painted.set_shader_parameter("relief_distance",[51.,89.,137.][k])
