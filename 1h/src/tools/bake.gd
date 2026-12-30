extends SceneTree
const Field=preload("res://sim/field.gd")
const SIZE:=2048
const HALF:=Field.WORLD_RADIUS
const EXTENT:=HALF*2.
func _init():
	var begin:=Time.get_ticks_msec()
	var world:=Field.new()
	var pixels:=PackedByteArray()
	pixels.resize(SIZE*SIZE*4)
	for j in SIZE:
		var z:=(j+.5)*EXTENT/SIZE-HALF
		for i in SIZE:
			var x:=(i+.5)*EXTENT/SIZE-HALF
			var road:=Field.lane(x,z)
			var k:=(j*SIZE+i)*4
			pixels[k]=clampi(roundi(road*(255./12.)),0,255)
			var plaza:=maxf(absf(x)*1.02,absf(z+9.0)*1.34)
			var apron:=1.-smoothstep(6.,23.,plaza)
			var rail:=1.-smoothstep(1.67,3.95,absf(z-Field.Valley.LINE))
			var gravel:=1.-smoothstep(39.,84.,Vector2(x-307.,z+9.).length())
			var bank:=0.
			if absf(z-303.)<45.:
				bank=1.-smoothstep(1.34,5.11,absf(z-Field.Valley.river(x))-Field.Valley.span(x))
			pixels[k+1]=clampi(roundi(maxf(maxf(apron*.75,rail),maxf(bank,gravel*.82))*255.),0,255)
	for ob in world.pieces:
		var c:=Vector2i(((ob.origin+Vector2.ONE*HALF)*(SIZE/EXTENT)).round())
		var r:=int((ob.radius+7.)*SIZE/EXTENT)
		for j in range(c.y-r,c.y+r+1):
			for i in range(c.x-r,c.x+r+1):
				if i<0 or j<0 or j>=SIZE or i>=SIZE:continue
				var w:=(Vector2(i+.5,j+.5)*EXTENT/SIZE-Vector2.ONE*HALF)
				var q:=Field.local(w,ob)
				var half:Vector2=ob.foot
				var gap:=q.distance_to(q.clamp(-half,half))
				var k:=(j*SIZE+i)*4
				pixels[k+1]=maxi(pixels[k+1],roundi((1.-smoothstep(.18,4.01,gap))*250))
				pixels[k+2]=maxi(pixels[k+2],roundi((1.-smoothstep(.0,1.87,gap))*236))
				pixels[k+3]=maxi(pixels[k+3],roundi((1.-smoothstep(.0,.59,gap))*244))
	var result:=FileAccess.open("res://art/terrain.bin",FileAccess.WRITE)
	result.store_32(SIZE)
	var encoded:=pixels.compress(FileAccess.COMPRESSION_DEFLATE)
	result.store_32(encoded.size())
	result.store_buffer(encoded)
	var points:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var indices:=PackedInt32Array()
	var s:=Field.WIDTH
	for j in s:
		var z:=(j-Field.MID)*Field.PATCH
		for i in s:
			var x:=(i-Field.MID)*Field.PATCH
			points.append(Vector3(x,world.foundation(Vector2(x,z)),z))
			if i<s-1 and j<s-1:
				var k:=j*s+i
				indices.append_array(PackedInt32Array([k,k+1,k+s+1,k,k+s+1,k+s]))
	for j in s:
		for i in s:
			var k:=j*s+i
			var v:=points[k]
			if maxf(absf(v.x),absf(v.z))<169.:
				normals.append(Field.contact(v.x,v.z,.65))
			else:
				var gx:=points[k-1 if i>0 else k].y-points[k+1 if i<s-1 else k].y
				var gz:=points[k-s if j>0 else k].y-points[k+s if j<s-1 else k].y
				normals.append(Vector3(gx,Field.PATCH*2.,gz).normalized())
	var geometry:=points.to_byte_array()
	geometry.append_array(normals.to_byte_array())
	geometry.append_array(indices.to_byte_array())
	result.store_32(points.size())
	result.store_32(geometry.size())
	result.store_buffer(geometry.compress(FileAccess.COMPRESSION_DEFLATE))
	result.close()
	print("Baked ",points.size()," verts and road mask in ",Time.get_ticks_msec()-begin," ms")
	quit()
