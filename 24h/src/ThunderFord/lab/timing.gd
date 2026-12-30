extends SceneTree
## Check clock labels against whole 60 Hz ticks, including the last defence wave.
const Options=preload("res://director/operation.gd")
var failed:=0
var checks:=0

func expect(ok:bool,tick:int,what:String)->void:
	checks+=1
	if not ok:
		if failed<5:print("FAILED ",what," at tick ",tick)
		failed+=1

func formatted(s:int)->String:
	return "%02d:%02d"%[floori(s/60.),s%60]

func _initialize()->void:
	var opts:=Options.new()
	opts.initialize(true)
	opts.mission=1
	var elapsed:=0.
	var left:=150.
	for i in 9001:
		var passed:=floori(i/60.)
		expect(Options.clock_text(elapsed)==formatted(passed),i,"elapsed")
		expect(Options.clock_text(left,true)==formatted(150-passed),i,"remaining")
		if i>0 and (i%60==0 or i%60==1):
			opts.best[1]=0
			opts.tally({"kills":0,"hits":0,"shots":0,"clock":elapsed,"result":1})
			expect(opts.best[1]==ceili(i/60.),i,"record")
		elapsed+=1./60.
		left-=1./60.
	expect(Options.clock_text(-1.)=="00:00",0,"negative")
	expect(Options.clock_text(3599.999)=="59:59",3599,"fraction")
	expect(Options.clock_text(366121.)=="6102:01",366121,"long career")
	print("TIMING ",checks-failed,"/",checks," failures=",failed)
	quit(1 if failed else 0)
