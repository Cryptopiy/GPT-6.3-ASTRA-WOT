extends Control
## Common drafting conventions. All screens use the same 1440 x 810 safe area.
const Ops=preload("res://director/operation.gd")
const Sheet=preload("res://director/atlas.gd")
const Book=preload("res://director/logbook.gd")
const Mode=Ops.Screen
const INK:=Color("111716")
const BLACK:=Color("080d0c")
const WASH:=Color("141b1ad9")
const BONE:=Color("f2eddf")
const SOFT:=Color("c9c9bc")
const SMOKE:=Color("abb3a9")
const PINE:=Color("23322d")
const BRICK:=Color("cf5433")
const FIRE:=Color("fa7040")
const GOLD:=Color("e8b872")
const LIME:=Color("c1d393")
const TRACE:=Color("a7e2d0")
const RULE:=Color("e9f0d12c")
const SHADOW:=Color(.012,.018,.016,.84)
var friend:=Color("84cbd0")
var enemy:=Color("f18553")
var fonts:Array[Font]=[]
var f:Font
var strong:Font
var numeric:Font
var head:Font
var display:Font
var game
var scale_px:=1.
var width:=1440.
var height:=810.
var mid:=Vector2(720,405)
var page:=Rect2(0,0,1440,810)
var zones:Array[Dictionary]=[]
var hover:=""
var cursor:=Vector2(-50,-50)
var now:=.0
var debug:=false
var debug_shapes:Array[Dictionary]=[]
var bounds_active:=false
var typing:=false

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	f=_system(["Segoe UI","Arial"],430)
	strong=_system(["Segoe UI","Arial"],650)
	head=_system(["Bahnschrift","Segoe UI","Arial"],680)
	numeric=_system(["Consolas","Courier New"],630)
	var letter:=FontVariation.new()
	letter.base_font=_system(["Bahnschrift","Arial","Segoe UI"],790)
	letter.variation_transform=Transform2D(Vector2(.83,0.),Vector2(0.,1.),Vector2.ZERO)
	letter.spacing_glyph=1
	display=letter
	fonts=[f,strong,head,numeric,display]
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _system(families:Array,weight:int)->SystemFont:
	var font:=SystemFont.new()
	font.font_names=PackedStringArray(families)
	font.font_weight=weight
	font.allow_system_fallback=true
	font.subpixel_positioning=TextServer.SUBPIXEL_POSITIONING_DISABLED
	font.antialiasing=TextServer.FONT_ANTIALIASING_GRAY
	return font

func measure(text:String,px:int,type:Font)->float:
	return type.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x

func new_page()->void:
	hover=""
	cursor=Vector2(-50,-50)
	zones.clear()
	queue_redraw()

func anchor(pos:Vector2)->Vector2:return pos/scale_px

func hit(pos:Vector2)->String:
	cursor=anchor(pos)
	hover=""
	var best:=INF
	for z in zones:
		var a:Rect2=z.rect
		if a.has_point(cursor):
			var dist:=a.get_center().distance_squared_to(cursor)
			if dist<best:
				hover=z.id
				best=dist
	return hover

func click(id:String,x:float,y:float,w:float,h:float)->bool:
	zones.append({"id":id,"rect":Rect2(x,y,w,h)})
	return hover==id

func begin_page()->void:
	scale_px=minf(size.x/1400.,size.y/810.)
	if scale_px<.05:scale_px=1.
	width=size.x/scale_px
	height=size.y/scale_px
	mid=Vector2(width,height)*.5
	page=Rect2(Vector2.ZERO,Vector2(width,height))
	now=game.age
	if game.cfg.colourblind:
		friend=Color("5cc9fc")
		enemy=Color("ffcb57")
	else:
		friend=Color("84cbd0")
		enemy=Color("f18553")
	zones.clear()
	debug_shapes.clear()
	draw_set_transform(Vector2.ZERO,0.,Vector2.ONE*scale_px)

func block(x:float,y:float,w:float,h:float,c:Color)->void:
	if w>.01 and h>.01:draw_rect(Rect2(x,y,w,h),c)

func stroke(a:Vector2,b:Vector2,c:Color,thick:=1.)->void:
	if a.distance_squared_to(b)>.001:draw_line(a,b,c,thick,true)

func border(box:Rect2,c:Color,weight:=1.)->void:
	draw_rect(box,c,false,weight,true)

func disk(p:Vector2,r:float,tint:Color)->void:
	if r>.0:draw_circle(p,r,tint)

func ring(p:Vector2,r:float,tint:Color,weight:=1.,start:=0.,end:=TAU)->void:
	if r<=0. or absf(end-start)<.001:return
	draw_arc(p,r,start,end,clampi(ceili(absf(end-start)*sqrt(r)*2.9),12,196),tint,weight,true)

func rule(x:float,y:float,w:float,c:=RULE)->void:
	block(x,y,w,1.,c)

func wash(box:Rect2,l:Color,r:Color,top_down:=false)->void:
	var points:=PackedVector2Array([box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)])
	draw_polygon(points,PackedColorArray([l,l,r,r] if top_down else [l,r,r,l]))

func poly(points:PackedVector2Array,c:Color)->void:
	if points.size()>=3:draw_colored_polygon(points,c)

func word(x:float,y:float,message:String,px:int,c:=BONE,type:Font=null,align:=0,shadow:=false,limit:=0.)->float:
	if message.is_empty():return 0.
	var font:Font=f if type==null else type
	var measured:=measure(message,px,font)
	if limit>0:
		while measured>limit and px>10:
			px-=1
			measured=measure(message,px,font)
	var offset:float=measured*align*.5
	var pos:=Vector2(roundf(x-offset),roundf(y))
	if debug:debug_shapes.append({"msg":message,"rect":Rect2(pos-Vector2(0.,font.get_ascent(px)),Vector2(measured,font.get_height(px))),"size":px})
	if shadow:draw_string_outline(font,pos,message,HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,Color(SHADOW,SHADOW.a*c.a))
	draw_string(font,pos,message,HORIZONTAL_ALIGNMENT_LEFT,-1,px,c)
	return measured

func paragraph(x:float,y:float,lines:Array,px:int,dy:float,tint:=SOFT,max_width:=0.)->void:
	for i in lines.size():word(x,y+dy*i,str(lines[i]),px,tint,f,0,false,max_width)

func diamond(p:Vector2,r:float,c:Color,solid:=true)->void:
	var vertices:=PackedVector2Array([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r,p+Vector2.UP*r])
	if solid:poly(vertices.slice(0,4),c)
	else:draw_polyline(vertices,c,1.6,true)

func cap(x:float,y:float,key:String,c:=BONE,min_w:=31.,size_px:=14)->float:
	var w:=maxf(min_w,measure(key,size_px,numeric)+15.)
	var r:=Rect2(x,y-14,w,24.)
	border(r,Color(c,.51),1.)
	word(x+w*.5,y+3,key,size_px,c,numeric,1)
	return w

func tab(x:float,y:float,key:String,label:String,id:String,span:float)->void:
	var focus:=click(id,x-5.,y-26.,span,38.)
	var c:=GOLD if focus else BONE
	if focus:rule(x-3.,y+10.,span-10.,c)
	var a:=cap(x,y-4.,key,c) if not key.is_empty() else -10.
	word(x+a+10.,y,label,17,c,strong,0,true,span-a-17.)

func button(x:float,y:float,w:float,h:float,id:String,label:String,key:="",primary:=false)->void:
	var hot:=click(id,x,y,w,h)
	var color:=BLACK if primary else (GOLD if hot else BONE)
	var shade:Color=(Color("ff9655") if hot else Color("f4834d")) if primary else Color(BONE,.16 if hot else .055)
	var notch:=minf(h*.25,12.) if primary else 0.
	var shape:=PackedVector2Array([Vector2(x,y),Vector2(x+w-notch,y),Vector2(x+w,y+notch),Vector2(x+w,y+h),Vector2(x,y+h)])
	if primary:
		poly(shape,shade)
		rule(x+1,y+1,w-notch-1.,Color(BONE,.49))
		for i in 3:
			var u:=x+10.+i*4.
			stroke(Vector2(u,y+h-8.),Vector2(u+6.,y+h-18.),Color(INK,.35),1.25)
	else:
		block(x,y,w,h,shade)
		border(Rect2(x,y,w,h),Color(GOLD,.57) if hot else RULE)
	var keywidth:=0.
	if not key.is_empty():
		var cw:=maxf(31.,15.+measure(key,14,numeric))
		keywidth=cap(x+w-cw-18.,y+h*.5+2.,key,color,cw)
	var indent:=37. if primary else 17.
	word(x+indent,y+h*.5+7.,label,23 if primary else 18,color,head if primary else strong,0,false,w-indent-29.-keywidth)

func compass_cross(p:Vector2,size:float,tint:Color)->void:
	for i in 4:
		var u:=Vector2.RIGHT.rotated(PI*.5*i)
		stroke(p+u*size*.45,p+u*size,tint,1.35)

func insignia(p:Vector2,r:float,c:Color)->void:
	# Two chevrons cut by the river. No texture or font icon.
	var v:=PackedVector2Array()
	for pt in [Vector2(-1,-.86),Vector2(.28,-.86),Vector2(-.09,-.16),Vector2(.96,-.16),Vector2(-.37,1.01),Vector2(-.12,.24),Vector2(-.87,.24),Vector2(-.36,-.54),Vector2(-1,-.54)]:
		v.append(p+pt*r)
	poly(v,c)
	stroke(p+Vector2(.49,-.77)*r,p+Vector2(.98,-.77)*r,c,r*.18)
	stroke(p+Vector2(.32,-.41)*r,p+Vector2(.85,-.41)*r,c,r*.16)
