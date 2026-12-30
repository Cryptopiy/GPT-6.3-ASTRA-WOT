extends SceneTree

func _init() -> void:
	print("type ids ",[TYPE_PACKED_FLOAT32_ARRAY,TYPE_PACKED_VECTOR2_ARRAY,TYPE_PACKED_VECTOR3_ARRAY,TYPE_PACKED_COLOR_ARRAY,TYPE_PACKED_INT32_ARRAY])
	for obj in [PackedVector2Array([Vector2(.5,12)]),PackedVector3Array([Vector3(1,2,3)]),PackedColorArray([Color(1,.25,.1,1)])]:
		print(var_to_bytes(obj).hex_encode())
	var a=Texture2DArray.new()
	var im=Image.create(64,64,false,Image.FORMAT_RGBA8)
	im.fill(Color.WHITE)
	im.generate_mipmaps()
	print(a.create_from_images([im,im]))
	print("layers ",a.get_layers()," pixels ",a.get_height())
	quit()
