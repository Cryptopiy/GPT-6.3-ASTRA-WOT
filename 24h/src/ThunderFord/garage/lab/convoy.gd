extends SceneTree
const Vehicle = preload("res://garage/armour.gd")
const NUM := 12
const STEP := 1.0/60.0
const FRAMES := 180

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var cars: Array = []
    var snapshots: Array = []
    var distances := [9.,24.,31.,48.,78.,86.,92.,141.,196.,217.,336.,473.]
    var start := Time.get_ticks_usec()
    for i in range(NUM):
        var car = Vehicle.new()
        root.add_child(car)
        car.setup(i%2, i%3, 16+i*20, 1)
        cars.append(car)
        var springs := PackedFloat32Array()
        springs.resize((5+i%2)*2)
        snapshots.append({"id":i,"pose":Transform3D.IDENTITY,"turn":.04,"lift":.036,"kick":.0,"speed":3.7,"belts":Vector2.ZERO,"springs":springs,"faults":{},"live":true,"blaze":0.0,"scars":[]})
    print("Loaded ", NUM, " units, ",(Time.get_ticks_usec()-start)*.001,"ms")
    for q in [0,1,2]:
        for car in cars:car.detail(q)
        var checks := 0
        var worst := .0
        var timings := PackedFloat32Array()
        var counts := [0,0,0]
        for k in range(FRAMES):
            for i in range(NUM):
                var s: Dictionary = snapshots[i]
                var t := k*STEP
                var a := t*1.8+i*.48
                s.pose = Transform3D(Basis.from_euler(Vector3(.086*cos(a),.14*sin(a),.062*sin(a))),Vector3(i*7.,cos(a),-t*6.))
                s.turn = .985*sin(a)
                s.lift = .149*cos(a)
                s.kick = maxf(.0,cos(6.*a))
                s.belts = Vector2(t*8.71,t*6.13)
                for j in range(s.springs.size()):
                    s.springs[j] = .088*sin(a*7.+j*.438)
                if k==45:
                    s.faults = {"left":7.2}
                    s.scars = [{"p":Vector3(0.,.61,-1.046),"n":Vector3.FORWARD,"through":false,"piece":1}]
                elif k==90:
                    s.faults = {"right":3.1}
                elif k==132:
                    s.faults.clear()
                    s.blaze = 1.0
                elif k==157:
                    s.blaze = 0.0
                    s.live = false
            start = Time.get_ticks_usec()
            for i in range(NUM):
                cars[i].sync(snapshots[i],STEP,distances[i])
            timings.append((Time.get_ticks_usec()-start)*.001)
            for i in range(NUM):
                var car = cars[i]
                if k==0:counts[car._lod]+=1
                if car._lod>1:continue
                for side in range(2):
                    var p: PackedVector2Array = car._gear._paths[side]
                    var d: PackedFloat32Array = car._gear._distances[side]
                    if p.size()<10 or p[0].distance_to(p[-1])>.00001 or not is_finite(d[-1]) or d[-1]<12.0 or d[-1]>15.5:
                        print("BAD CHAIN ",i," ",side," ",d[-1])
                        quit(1)
                        return
                    for z in range(1,d.size()):
                        if d[z]<=d[z-1]:
                            print("ZERO SEGMENT ",i," ",side," ",z)
                            quit(2)
                            return
                    var s: Dictionary = snapshots[i]
                    var pt: Vector3 = s.pose*(Vector3(0,1.72,-.30)+Basis(Vector3.UP,s.turn)*(Vector3(0,.57,-1.07)+Basis(Vector3.RIGHT,s.lift)*Vector3(0,0,-float([3.5,4.07][i%2])+s.kick*float([.31,.41][i%2]))))
                    worst = maxf(worst,car.muzzle().distance_to(pt))
                    checks += 1
        timings.sort()
        print("Quality ",q,", near/mid/far ",counts,", median ",timings[FRAMES/2],", p95 ",timings[floori(.95*FRAMES)],", max ",timings[-1]," ms, ",checks," paths, worst muzzle ",worst)
        if worst>.00002:
            quit(3)
            return
    for car in cars:car.free()
    print("PASS CONVOY")
    quit()

