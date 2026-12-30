extends SceneTree
const Mission=preload("res://sim/mission.gd")
const Field=preload("res://sim/field.gd")
const Land=preload("res://view/landscape.gd")
const Gun=preload("res://sim/gunnery.gd")
var count:=0
var errors:=0
func check(test:bool,tag:String):
	count+=1
	if not test:
		printerr("FAIL ",tag)
		errors+=1
func _initialize():call_deferred("run")
func run():
	var field:=Field.new()
	var game:=Mission.new(0,field)
	var land:=Land.new()
	root.add_child(land)
	land.make(field,false)
	land.step(.016,game.player.position)
	var v:=land.scenery
	var wear:=land.wear
	print("Loaded ",field.props.all.size()," props, ",v.links.size()," render links")
	check(v.links.size()==field.props.all.size(),"visible bindings")
	var found:={}
	for item in field.props.all:
		if found.has(item.kind):continue
		var diff:Vector3=item.box.basis.z*(item.half.z+.67)
		var loc:Vector3=item.box.origin
		var ray:=field.trace(loc+diff,loc,true)
		if ray.get("prop",-2)!=item.id:continue
		found[item.kind]=item
		var shot:={"ammo":Gun.Round.AP,"who":0,"v":-diff.normalized()*190.,"scale":1.,"p":loc+diff,"start":loc+diff,"bounced":false,"counted":false}
		game._impact(ray,shot)
		check(item.broken,"broken "+item.kind)
		var remaining:=field.trace(loc+diff,loc,true)
		check(remaining.get("prop",-2)!=item.id,"gone "+item.kind)
	for tag in ["pane","tree","shed","fence","pole","sign","fruit","cart","timber","gate","skip","bags"]:check(found.has(tag),tag+" located")
	land.step(.02,game.player.position)
	check(v.fragments.size()>23,"fragments spawned")
	check(v.falling.size()==2,"trunk and pole falling")
	for i in 230:v.advance(1./60.)
	check(v.falling.is_empty() and v.fragments.is_empty(),"debris settled")
	check(v.knocked[found.pole.id].basis.y.y<.24,"pole down")
	check(v.knocked[found.tree.id].basis.y.y<.24,"tree down")
	check(v.wires.get_surface_count()==1,"cables")
	var wall:Dictionary=field.pieces.filter(func(i):return i.kind=="wall")[0]
	var point:Vector3=wall.base
	check(not field.free_at(Field.flat(point),1.25),"intact wall")
	check(field.breach(wall,point,true),"breached")
	land.step(.016,point)
	check(field.free_at(Field.flat(point),1.16),"physical breach")
	check(v.last_gap==1,"drawn breach")
	var base:=field.surface(0.,0.)
	field.crater(Vector3(0,base,0),2.42,.39)
	land.step(.016,Vector3.ZERO)
	check(field.surface(0.,0.)<base-.29,"ground displacement")
	check(wear.versions.size()==4,"four patches across seam")
	check(wear.channel(Vector2.ZERO).g>.7,"scorched")
	var down:=field.trace(Vector3(0,2,0),Vector3(0,-2,0),true)
	check(absf(down.point.y-field.surface(0.,0.))<.016,"round sees hole")
	var tank=game.player
	tank.drive.speed=3.
	wear.tracks(game)
	check(wear.channel(Field.flat(tank.position)+Vector2(1.306,0.)).r>.43,"pressed grass")
	field.clear_battle()
	land.reset()
	check(wear.channel(Vector2.ZERO).g==0 and v.knocked.is_empty() and field.props.broken.is_empty(),"no dirty state")
	check(is_equal_approx(field.surface(.0,.0),base),"soil restored")
	check(not field.free_at(Field.flat(point),1.25),"wall restored")
	var river_point:=Vector2(78.,Field.Valley.river(78.))
	var riverbed:=field.sit(river_point)
	var ray:=field.trace(riverbed+Vector3.UP*3.,riverbed-Vector3.UP,true)
	verify_river(game,land,field,ray,riverbed)
	for pt in [Vector2(-432,-453),Vector2(455,-441),Vector2(455,432),Vector2(-444,452)]:
		var count_before:int=wear.versions.size()
		field.crater(field.sit(pt),2.1,.35)
		land.step(.02,field.sit(pt))
		check(wear.versions.size()>count_before,"outer displacement")
		check(wear.channel(pt).g>.7,"outer scorch")
	field.clear_battle()
	land.reset()
	check(wear.written==0 and wear.versions.size()==0 and land.ripple.z>3.,"effects reset")
	print("SCENERY ",count-errors,"/",count)
	quit(1 if errors else 0)
func verify_river(game,land,field,ray:Dictionary,pos:Vector3)->void:
	check(not ray.is_empty() and ray.zone==Gun.Zone.GROUND,"riverbed trace")
	if ray.is_empty():return
	var shot:={"ammo":Gun.Round.HE,"who":0,"v":Vector3.DOWN*120.,"scale":1.,"p":pos+Vector3.UP,"start":pos+Vector3.UP*4.,"bounced":false,"counted":false}
	game._impact(ray,shot)
	var e:Dictionary=game.events.back()
	check(e.get("material","")=="river","water impact")
	check(absf(e.p.y-Field.Valley.WATER)<.018,"surface disturbance")
	check(field.cells.is_empty(),"no scorch in water")
	land.splash(e.p)
	land.step(.021,pos)
	check(land.ripple.z>0. and land.ripple.z<.2,"ripple")
