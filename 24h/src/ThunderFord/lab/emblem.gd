extends SceneTree
## Godot's boot splash and the game's Windows icon. No scene or font imports.
## godot --headless --script lab/emblem.gd -- --build
## godot --headless --script lab/emblem.gd -- --check

const Paint=preload("res://interface/paint.gd")
const OUT:="res://interface/start/"
const SIZES:=[16,24,32,48,64,128,256]
const SPLASH:=Vector2i(880,420)
const CANVAS:=Color(.036,.045,.045,1)
const TITLE:="ГРОМ ЗА РЕКОЙ"
const LEFT:=[0,47,100,155,253,302,391,444,493,544,600]
const LINE_WIDTH:=642
const CAP_TOP:=305
const SS_POW:=3

# Hand-drawn outlines, 60-unit capitals. О and З overshoot by one unit.
# Leave five units of daylight below the separate breve of Й.
const LETTERS:={
	"Г":"M0 0H32V10H10V60H0Z",
	"Р":"M0 0H19C31 0 38 7 38 19S31 38 19 38H10V60H0Z M10 10V28H19C25 28 28 25 28 19S25 10 19 10Z",
	"О":"M20 -1C32 -1 40 7 40 20V40C40 53 32 61 20 61S0 53 0 40V20C0 7 8 -1 20 -1Z M20 9C13.5 9 10 13 10 20V40C10 47 13.5 51 20 51S30 47 30 40V20C30 13 26.5 9 20 9Z",
	"М":"M0 60V0H11L25 34L39 0H50V60H40V23L29 50H21L10 23V60Z",
	"З":"M1 17C1 6 8 -1 19 -1S36 6 36 16C36 22 34 26 29 29C35 31 37 36 37 43C37 54 30 61 18.5 61C7 61 0 54 0 43H10C10 48 13 51 18.5 51C24 51 27 48 27 42C27 37 24 34 18 34H12V25H18C23 25 26 22 26 17C26 12 23.5 9 18.5 9C14 9 11 12 11 17Z",
	"А":"M0 60L15.5 0H26.5L42 60H31L28 48H14L11 60Z M16 38H26L21 15Z",
	"Е":"M0 0H34V10H10V25H30V35H10V50H34V60H0Z",
	"К":"M0 0H10V25H15L28 0H39L23 29L40 60H28.5L15 35H10V60H0Z",
	"Й":"M0 0H10V39L32 0H42V60H32V21L10 60H0Z M7 -19H14C14 -14.5 16.5 -12 21 -12S28 -14.5 28 -19H35C35 -10 30 -5 21 -5S7 -10 7 -19Z"
}

# Capture the real Paint.insignia() primitives, without entering the tree.
class Mark extends Paint:
	var paths:Array[PackedVector2Array]=[]

	func poly(points:PackedVector2Array,_c:Color)->void:
		paths.append(points)

	func stroke(a:Vector2,b:Vector2,_c:Color,thick:=1.)->void:
		var side:=(b-a).orthogonal().normalized()*thick*.5
		paths.append(PackedVector2Array([a+side,b+side,b-side,a-side]))

var paths:Array[PackedVector2Array]=[]
var bounds:=Rect2()
var failures:=0
var checks:=0

func _expect(ok:bool,what:String)->void:
	checks+=1
	if ok:return
	failures+=1
	printerr("FAIL ",what)

func _insignia()->void:
	var mark:=Mark.new()
	mark.insignia(Vector2.ZERO,1.,Paint.FIRE)
	paths=mark.paths
	mark.free()
	for polygon in paths:
		for point in polygon:bounds=bounds.expand(point)

# Only the SVG coverage is needed. Keep straight RGB at antialiased
# edges to avoid dark fringing on light window chrome.
func _mask(size:Vector2i,body:String,ink:Color)->Image:
	var svg:='<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d">%s</svg>'%[size.x,size.y,body]
	var mask:=Image.new()
	var err:=mask.load_svg_from_string(svg,1<<SS_POW)
	if err!=OK or mask.get_size()!=size*(1<<SS_POW):
		_expect(false,"SVG rasterization")
		return Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	for i in SS_POW:mask.shrink_x2()
	var rgba:=mask.get_data()
	for i in range(0,rgba.size(),4):
		if rgba[i+3]==0:continue
		rgba[i]=ink.r8
		rgba[i+1]=ink.g8
		rgba[i+2]=ink.b8
	return Image.create_from_data(size.x,size.y,false,Image.FORMAT_RGBA8,rgba)

func _symbol(side:int,pad:int)->Image:
	# Fit the original contour as a whole, snapping the top and left to pixels.
	var scale:=(side-2.*pad)/bounds.size.x
	var top:=roundf((side-bounds.size.y*scale)*.5)
	var svg:=""
	for polygon in paths:
		var points:=PackedStringArray()
		for point in polygon:
			var pos:=Vector2(pad,top)+(point-bounds.position)*scale
			# At 16 px each detached stroke is only one pixel thick.
			# Hint horizontal edges and bar ends, retaining the oblique cuts.
			if side==16:
				pos.y=roundf(pos.y)
				if polygon.size()==4:pos.x=roundf(pos.x)
			points.append("%.5f,%.5f"%[pos.x,pos.y])
		svg+='<polygon points="%s"/>'%" ".join(points)
	return _mask(Vector2i(side,side),svg,Paint.FIRE)

func _splash()->Image:
	var canvas:=Image.create_empty(SPLASH.x,SPLASH.y,false,Image.FORMAT_RGBA8)
	# Use exactly the project's 8-bit boot color to the perimeter.
	canvas.fill(Color(CANVAS.to_html(false)))
	var symbol:=_symbol(236,11)
	canvas.blend_rect(symbol,Rect2i(Vector2i.ZERO,symbol.get_size()),Vector2i(322,37))
	var type_svg:=""
	var letters:=TITLE.replace(" ","")
	for i in letters.length():
		type_svg+='<path fill-rule="evenodd" transform="translate(%d 23)" d="%s"/>'%[LEFT[i]+2,LETTERS[letters[i]]]
	var line:=_mask(Vector2i(LINE_WIDTH+4,88),type_svg,Paint.BONE)
	var left:=(SPLASH.x-LINE_WIDTH)>>1
	canvas.blend_rect(line,Rect2i(Vector2i.ZERO,line.get_size()),Vector2i(left-2,CAP_TOP-23))
	canvas.convert(Image.FORMAT_RGB8)
	return canvas

# Small ICO entries use a 32-bit, bottom-up Windows DIB.
# XOR holds straight BGRA. AND uses high bit first, with DWORD-aligned rows.
func _dib(image:Image)->PackedByteArray:
	var n:=image.get_width()
	var pixels:=image.get_data()
	var stride:=((n+31)>>5)*4
	var mask_at:=40+n*n*4
	var bytes:=PackedByteArray()
	bytes.resize(mask_at+stride*n)
	bytes.fill(0)
	bytes.encode_u32(0,40)
	bytes.encode_u32(4,n)
	bytes.encode_u32(8,2*n)
	bytes.encode_u16(12,1)
	bytes.encode_u16(14,32)
	bytes.encode_u32(20,n*n*4)
	for row in n:
		for x in n:
			var src:=((n-1-row)*n+x)*4
			var dst:=40+(row*n+x)*4
			if pixels[src+3]==0:
				bytes[mask_at+row*stride+(x>>3)]|=128>>(x&7)
			else:
				bytes[dst]=pixels[src+2]
				bytes[dst+1]=pixels[src+1]
				bytes[dst+2]=pixels[src]
				bytes[dst+3]=pixels[src+3]
	return bytes

func _ico(icons:Dictionary,png:PackedByteArray)->PackedByteArray:
	var file:=PackedByteArray()
	file.resize(6+16*SIZES.size())
	file.fill(0)
	file.encode_u16(2,1)
	file.encode_u16(4,SIZES.size())
	for i in SIZES.size():
		var n:int=SIZES[i]
		var body:=png if n==256 else _dib(icons[n])
		var pos:=6+16*i
		file[pos]=n&255 # 0 denotes 256.
		file[pos+1]=n&255
		file.encode_u16(pos+4,1)
		file.encode_u16(pos+6,32)
		file.encode_u32(pos+8,body.size())
		file.encode_u32(pos+12,file.size())
		file.append_array(body)
	return file

# At half coverage the pointed end can meet its neighbor diagonally.
# Count 8-connected islands on a mask with an empty one-pixel border.
func _islands(icon:Image,min_alpha:int)->int:
	var n:=icon.get_width()
	var stride:=n+2
	var mask:=PackedByteArray()
	mask.resize(stride*stride)
	var rgba:=icon.get_data()
	for y in n:
		for x in n:
			if rgba[(y*n+x)*4+3]>=min_alpha:mask[(y+1)*stride+x+1]=1
	var steps:=[-stride-1,-stride,-stride+1,-1,1,stride-1,stride,stride+1]
	var count:=0
	var stack:Array[int]=[]
	for i in mask.size():
		if mask[i]==0:continue
		count+=1
		stack.append(i)
		mask[i]=0
		while not stack.is_empty():
			var pos:int=stack.pop_back()
			for delta:int in steps:
				if mask[pos+delta]:
					mask[pos+delta]=0
					stack.append(pos+delta)
	return count

func _check_icon(icon:Image,n:int)->void:
	var label:="%d px"%n
	var area:=icon.get_used_rect()
	_expect(icon.get_size()==Vector2i(n,n) and icon.get_format()==Image.FORMAT_RGBA8,label+" square RGBA")
	_expect(area.has_area() and Rect2i(1,1,n-2,n-2).encloses(area),label+" transparent margin")
	var shapes:=_islands(icon,128)
	_expect(shapes==3,label+" body and two separate strokes")
	_expect(_islands(icon,1)==3,label+" gaps stay transparent through antialiasing")
	var edges:=0
	var good:=true
	var rgba:=icon.get_data()
	for i in range(0,rgba.size(),4):
		if rgba[i+3]==0:continue
		if rgba[i+3]<255:edges+=1
		if rgba[i]!=Paint.FIRE.r8 or rgba[i+1]!=Paint.FIRE.g8 or rgba[i+2]!=Paint.FIRE.b8:good=false
	_expect(good and edges>0,label+" straight alpha and edge coverage")
	print("ICON ",n," bounds=",area," contours=",shapes," edge pixels=",edges)

func _runs(bits:PackedByteArray)->int:
	var count:=0
	for i in bits.size():
		if bits[i]!=0 and (i==0 or bits[i-1]==0):count+=1
	return count

func _check_launch(image:Image)->void:
	_expect(image.get_size()==SPLASH and image.get_format()==Image.FORMAT_RGB8,"splash dimensions and format")
	if image.get_size()!=SPLASH or image.get_format()!=Image.FORMAT_RGB8:return
	var bg:Color=ProjectSettings.get_setting("application/boot_splash/bg_color")
	_expect(bg.is_equal_approx(CANVAS),"boot background")
	var cols:=PackedByteArray()
	var rows:=PackedByteArray()
	cols.resize(SPLASH.x)
	rows.resize(SPLASH.y)
	var raw:=image.get_data()
	var x_min:=SPLASH.x
	var x_max:=-1
	var orange:=0
	var ivory:=0
	for y in SPLASH.y:
		for x in SPLASH.x:
			var i:=(y*SPLASH.x+x)*3
			if raw[i]==bg.r8 and raw[i+1]==bg.g8 and raw[i+2]==bg.b8:continue
			x_min=mini(x_min,x)
			x_max=maxi(x_max,x)
			rows[y]=1
			if y>=CAP_TOP-1:cols[x]=1
			if raw[i]==Paint.FIRE.r8 and raw[i+1]==Paint.FIRE.g8 and raw[i+2]==Paint.FIRE.b8:orange+=1
			if raw[i]==Paint.BONE.r8 and raw[i+1]==Paint.BONE.g8 and raw[i+2]==Paint.BONE.b8:ivory+=1
	var y_min:=rows.find(1)
	var y_max:=rows.rfind(1)
	_expect(orange>17000 and ivory>13000,"both foreground colors")
	_expect(x_min==119 and x_max==760 and y_min==54 and y_max==365,"centered safe area")
	_expect(_runs(rows)==3 and rows[CAP_TOP-19]==1 and rows[CAP_TOP-3]==0,"mark, separate breve and cap line")
	_expect(_runs(cols)==11,"eleven distinct letters")
	var inset:=(SPLASH.x-LINE_WIDTH)>>1
	for i in LEFT.size():_expect(cols[inset+LEFT[i]]==1,"letter "+str(i+1))
	for size in [Vector2i(960,540),Vector2i(1280,720),Vector2i(1440,810),Vector2i(1920,1080)]:
		var offset:Vector2i=(size-SPLASH)/2
		_expect(offset.x>=0 and offset.y>=0,"unscaled fit "+str(size))
		print("BOOT ",size," image offset=",offset," artwork margin=",offset+Vector2i(x_min,y_min))
	# Magnify the actual raster in memory. Inspect the boundaries and the
	# whitespace between characters, including the accent above the final Й.
	for zoom in [1.25,1.5,2.,2.5,4.]:
		var proof:Image=image.duplicate()
		var w:=roundi(SPLASH.x*zoom)
		var h:=roundi(SPLASH.y*zoom)
		proof.resize(w,h,Image.INTERPOLATE_BILINEAR)
		var enlarged:=proof.get_data()
		var occupied:=PackedByteArray()
		occupied.resize(w)
		var clear:=true
		for y in h:
			for x in w:
				var p:=(y*w+x)*3
				if enlarged[p]==bg.r8 and enlarged[p+1]==bg.g8 and enlarged[p+2]==bg.b8:continue
				if y>=roundi((CAP_TOP-1)*zoom):occupied[x]=1
				if x<117.*zoom or x>=w-117.*zoom or y<52.*zoom or y>=h-52.*zoom:clear=false
		_expect(clear and _runs(occupied)==11,"margins and letters at "+str(zoom))
		var center:=roundi((inset+LEFT[-1]+21)*zoom)
		_expect(proof.get_pixel(center,roundi((CAP_TOP-8)*zoom)).r8==Paint.BONE.r8 and
			proof.get_pixel(center,roundi((CAP_TOP-3)*zoom)).r8==bg.r8,"breve at "+str(zoom))

func _build(files:Dictionary)->void:
	_expect(DirAccess.make_dir_recursive_absolute(OUT)==OK,"create artwork folder")
	if failures>0:return
	for name in files:
		var stream:=FileAccess.open(OUT+name,FileAccess.WRITE)
		if not stream:
			_expect(false,"open "+name)
			return
		_expect(stream.store_buffer(files[name]),"write "+name)
		stream.close()

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty() and (args.size()!=1 or args[0] not in ["--build","--check"]):
		printerr("Use --build to generate files or --check to verify them.")
		quit(2)
		return
	_insignia()
	var icons:={}
	for n in SIZES:
		icons[n]=_symbol(n,maxi(1,roundi(n*.05)))
		_check_icon(icons[n],n)
	var launch:=_splash()
	_check_launch(launch)
	var png:PackedByteArray=icons[256].save_png_to_buffer()
	var files:={"emblem.png":png,"emblem.ico":_ico(icons,png),"launch.png":launch.save_png_to_buffer()}
	if "--build" in args and failures==0:_build(files)
	# The default and --check only read the three existing files.
	for name in files:
		if not FileAccess.file_exists(OUT+name):
			_expect(false,"missing "+name)
			continue
		var contents:=FileAccess.get_file_as_bytes(OUT+name)
		_expect(not contents.is_empty() and contents==files[name],"reproducible "+name)
		if name.ends_with(".png"):
			var decoded:=Image.new()
			var expected:Image=launch if name=="launch.png" else icons[256]
			_expect(decoded.load_png_from_buffer(contents)==OK and decoded.get_size()==expected.get_size() and decoded.get_data()==expected.get_data(),"decoded pixels "+name)
	print("EMBLEM ",checks-failures,"/",checks," failures=",failures)
	quit(1 if failures>0 else 0)
