extends SceneTree
## Print a north-up tactical survey from the live collision field. No decorative
## road or building can drift out of alignment when the map scale changes.
const Field=preload("res://sim/field.gd")
const V=Field.Valley
const S:=1800
const U:=S/(2.*Field.MAP_HALF)
const O:=Vector2.ONE*Field.MAP_HALF
var img:=Image.create(S,S,false,Image.FORMAT_RGB8)
var rng:=RandomNumberGenerator.new()

func _init()->void:
	var f:=Field.new()
	assert(Field.base_vertices.size()==Field.WIDTH*Field.WIDTH)
	rng.seed=71531
	for j in S:
		var z:=(j+.5)/U-Field.MAP_HALF
		for i in S:
			var x:=(i+.5)/U-Field.MAP_HALF
			var h:=Field.base(x,z)
			var dx:=Field.base(x+.83,z)-h
			var dz:=Field.base(x,z+.83)-h
			var pitch:=sqrt(dx*dx+dz*dz)
			var light:=clampf(1.+.61*dx+.49*dz-.21*pitch,.65,1.25)
			var c:=Color("7c8269").lerp(Color("b1a080"),smoothstep(-5.,13.,h))
			var a:=(x*.993-z*.124)/61.
			var b:=(z*.993+x*.124)/38.
			var seed_value:=sin(floorf(a)*7.94+floorf(b)*13.12)
			var crop:=.5+.031*sin(2.13*x-.256*z)+.48*seed_value
			var strip:=minf(absf(fposmod(a+.5,1.)-.5),absf(fposmod(b+.5,1.)-.5))
			if h<9. and pitch<.17:
				c=c.lerp(Color("b8a975"),clampf(crop,0.,1.)*.37)
				c*=1.-.061*(1.-smoothstep(.001,.021,strip))
			var pit:=Vector2(x-307.,z+9.).length()
			c=c.lerp(Color("a19884"),.91*(1.-smoothstep(48.,98.,pit)))
			var weight:=clampf(pitch*.62,.033,.254)
			var contour:=1.-smoothstep(.0,weight,absf(fposmod(h+1.25,2.5)-1.25))
			c*=light*(1.-.257*contour*smoothstep(.025,.087,pitch))+rng.randf_range(-.019,.022)
			var lanes:=Field.lane(x,z)
			c=c.lerp(Color("554e3e"),1.-smoothstep(3.44,4.33,lanes))
			c=c.lerp(Color("e1ce9e"),1.-smoothstep(2.45,3.2,lanes))
			if absf(z-303.)<46.:
				var bank:=absf(z-V.river(x))-V.span(x)
				if absf(x-roundf(x/300.)*300.)>5.15:
					c=c.lerp(Color("445c58"),1.-smoothstep(.11,1.72,bank))
					c=c.lerp(Color("5f9097").lerp(Color("82b1b3"),smoothstep(-6.,-.75,bank)),1.-smoothstep(-.41,.32,bank))
				elif absf(z-303.)<13.5:c=Color("e2d4af")
			if absf(z-V.LINE)<1.73:
				c=Color("393830")
				if absf(z-V.LINE)<.8 and fposmod(x,9.)>4.:c=Color("d4c7a3")
			if maxf(absf(x),absf(z))>Field.EDGE:c*=.53
			img.set_pixel(i,j,c)
	for t in f.props.all:
		if t.kind!="tree":continue
		var p:Vector2=(t.origin+O)*U
		var r:float=(3.15 if t.variant!=2 else 2.18)*t.scale*U
		_dot(p+Vector2(.96,1.74),r+.77,Color("354634"),.53)
		_dot(p,r,Color("48634b") if t.variant!=3 else Color("5f734f"),.86)
		_dot(p-Vector2(.8,.86),r*.66,Color("829064"),.48)
	for t in f.props.all:
		if t.kind=="fence":
			var d:=Vector2.RIGHT.rotated(-t.yaw)
			for k in range(-3,4):_dot((t.origin+O)*U+d*k,.78,Color("645b46"),.81)
	for ob in f.pieces:
		var pt:=Vector2i((ob.origin+O)*U)
		var size:=ceili(ob.radius*U)+3
		var half:Vector2=ob.foot
		var rock:bool=ob.kind=="rock"
		for i in range(pt.x-size,pt.x+size+1):
			for j in range(pt.y-size,pt.y+size+1):
				var p:=Vector2(i+.5,j+.5)/U-O
				var local:=Field.local(p,ob)
				var gap:=local.abs()-half
				if rock:
					var l:=(local/half).length()
					if l>1.:continue
					var shade:=.87-.12*local.normalized().dot(Vector2(.78,.69))
					img.set_pixel(i,j,Color("827965")*shade)
				elif maxf(gap.x,gap.y)<.58:
					var c:=Color("3e3b32")
					if maxf(gap.x,gap.y)<-.53:c=Color("9a7053") if local.y<0 else Color("715943")
					if ob.kind in ["wall","wagon","parapet"]:c=Color("524738")
					img.set_pixel(i,j,c)
	var code:=img.save_png("res://art/map.png")
	print("SURVEY ",S," × ",S," | obstacles ",f.pieces.size()," | scenery ",f.props.all.size()," | ",code)
	quit(code)
func _dot(at:Vector2,r:float,c:Color,a:float)->void:
	var k:=ceili(r+.5)
	for x in range(maxi(0,int(at.x)-k),mini(S,int(at.x)+k+1)):
		for y in range(maxi(0,int(at.y)-k),mini(S,int(at.y)+k+1)):
			var d:=at.distance_to(Vector2(x,y))
			if d<r+.35:img.set_pixel(x,y,img.get_pixel(x,y).lerp(c,a*(1.-smoothstep(r-.62,r+.35,d))))
