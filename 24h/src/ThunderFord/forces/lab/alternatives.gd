extends "res://forces/lab/exercise.gd"
## Try alternate public inputs with identical game rules. Keep all outcomes.
## No changes to health, perception, ballistics, positions, victory conditions or RNG.
## "both" includes the T-52 defence. "heavy" selects those 24 trials alone.
var variant:=0
var examples:=0
var wins:=0
const MARKERS:=[Vector2(15,4),Vector2(-8,11),Vector2(-21,-7),Vector2(13,-12),
	Vector2(-6,-15),Vector2(3,16),Vector2(21,-2),Vector2(-14,4)]

func _drive(game:Game,cars:Array,status:Dictionary,cmd:Dictionary)->void:
	if game.mode==1 and previous_order!=status.wave:
		var mark:Vector2=MARKERS[(variant+status.wave-1)%MARKERS.size()]
		tactical_position=game.land.resolve(status.objective+mark,3.4)
		if cars[1].live:
			if variant<8:game.order(game.land.resolve(status.objective-mark,3.4))
			elif previous_order<0 and variant%8!=0:
				game.order(game.land.resolve(status.objective+MARKERS[variant%8],3.4))
		previous_order=status.wave
	if game.mode==1 and profile!="tactical":
		# Keep the chosen order. The base stationary profile would replace it with its own.
		cmd.brake=true
		return
	# Reproduce a player waiting briefly in the start area after pressing Enter.
	if game.mode==0 and status.clock<1.25*(variant+1):
		cmd.brake=true
		return
	super._drive(game,cars,status,cmd)

func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=",0)]=arg.get_slice("=",1)
	metrics=true
	var field:=Valley.new()
	var missing:=0
	var series:=[Vector2i(0,1),Vector2i(1,0)]
	if args.has("heavy"):series.clear()
	if args.has("both") or args.has("heavy"):series.append(Vector2i(1,1))
	var requested:=0
	for pair in series:
		var mode:int=pair.x
		var model:int=pair.y
		var passed:=0
		var attempts:=8 if mode==0 else 24
		requested+=attempts
		for i in attempts:
			variant=i
			profile="tactical" if i%2==0 else ("field" if mode==0 else "hull")
			if i>=8:profile="hull" if i<16 else "basic"
			field.reset()
			var errors:=failed
			print("ALTERNATIVE trial=",i," mode=",mode," motion=",profile)
			run(field,mode,model,2,int(args.get("seed","172")))
			examples+=1
			if failed==errors:
				wins+=1
				passed+=1
		print("ALTERNATIVE mode=",mode," model=",model," wins=",passed,"/",attempts)
		if passed==0:missing+=1
	print("ALTERNATIVES runs=",examples," wins=",wins," without_win=",missing)
	quit(1 if examples!=requested or (args.has("required") and missing>0) else 0)
