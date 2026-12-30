extends SceneTree
const Gun=preload("res://sim/gunnery.gd")
const Systems=preload("res://sim/systems.gd")
const Field=preload("res://sim/field.gd")
var game
var successes:=0
var fail:=0
func _initialize():call_deferred("run")
func verify(ok:bool,name:String)->void:
	if ok:successes+=1
	else:
		printerr("FAIL ",name)
		fail+=1

func order(code:Key):
	# Delivers an event directly to the isolated scene, never to the desktop.
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.pressed=true
	game._input(event)

func advance(n:int)->void:
	for k in n:
		game._physics_process(1./60.)
		if k%3==0:game._process(.05)

func run()->void:
	if "--iv-check" not in OS.get_cmdline_user_args():
		quit(1)
		return
	game=load("res://battle.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	order(KEY_3)
	order(KEY_ENTER)
	await process_frame
	verify(game.selection==2,"training controls")
	var field:Field=game.land.field
	var data:Dictionary=field.props.all[field.props.poles[3]]
	var p=game.active.player
	order(KEY_X)
	order(KEY_2)
	order(KEY_SHIFT)
	var angle:Vector3=data.pose.origin+Vector3.UP*1.51-p.bore.origin
	game.sight.yaw=Gun.heading(angle)
	game.sight.pitch=atan2(angle.y,Field.flat(angle).length())
	advance(189)
	verify(game.status_panel and p.drive.ammo==Gun.Round.HE and p.drive.ready(),"inspect + high explosive")
	verify(game.sight.aim_point.distance_to(data.pose.origin+Vector3.UP*1.51)<.75,"visible pole")
	game.override_input={"fire":true}
	advance(1)
	game.override_input={}
	advance(47)
	verify(game.active.shots==1,"one order, one shell")
	verify(data.broken,"shot topples pole")
	verify(game.land.wear.written>0,"burnt ground")
	verify(game.land.scenery.falling.size()>0,"fall in progress")
	advance(170)
	verify(game.land.scenery.knocked.has(data.id) and game.land.scenery.knocked[data.id].basis.y.y<.29,"fell")
	verify(game.land.scenery.wires.get_surface_count()==1,"wires redrawn")
	order(KEY_R)
	advance(3)
	verify(not data.broken and field.props.broken.is_empty() and game.land.wear.written==0,"training reset")
	p=game.active.player
	p.gear.start_fire(2,Vector3.ZERO)
	p.gear.fail(Systems.LEFT)
	order(KEY_E)
	order(KEY_F)
	advance(1)
	verify(p.gear.service and not p.gear.burning() and p.gear.bottles==1,"emergency key bindings")
	order(KEY_E)
	advance(1)
	verify(not p.gear.service,"cancel repairs")
	game.fx.event({"type":"impact","p":Vector3(0.,2.,0.),"normal":Vector3.FORWARD,"material":"house","zone":Gun.Zone.WALL,"ammo":1,"detonate":false})
	verify(game.fx.strike_count==1 and game.fx.strikes.visible_instance_count==1,"scorched facade")
	order(KEY_ESCAPE)
	game.choose("home")
	advance(6)
	verify(game.page==0 and game.cars.size()==1,"return")
	print("LIVE SIM ",successes,"/",successes+fail)
	quit(1 if fail else 0)
