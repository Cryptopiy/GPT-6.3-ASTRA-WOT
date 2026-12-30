extends SceneTree
## Checks the real MultiMesh matrices, the wrapped chain and the recoil-local bullet marks.
const Car = preload("res://garage/armour.gd")
const STEP := 1.0/60.0
func _initialize() -> void:
    run.call_deferred()

func _check(ok: bool, label: String) -> bool:
    if not ok:
        print("FAIL ",label)
        quit(2)
    return ok

func audit(model: int) -> bool:
    var car := Car.new()
    root.add_child(car)
    car.setup(model,0,105,1)
    var gear := car._gear
    var road := gear._grids[0]
    var treads := gear._grids[3]
    var initial: Transform3D = gear._link_poses[0]
    print("first shoe sent to the renderer ",initial)
    var n := gear._count
    var springs := PackedFloat32Array()
    springs.resize(n*2)
    var state := {"id":0,"pose":Transform3D.IDENTITY,"turn":0.0,"lift":0.0,"kick":0.0,"speed":4.0,"belts":Vector2(0.,0.),"springs":springs,"live":true,"faults":{},"scars":[]}
    var probes := 0
    var span := Vector2(100.,0.)
    var error := 0.
    var step_max := .0
    var turn_max := .0
    var supported := initial.origin.length()>.8
    var previous: Array[Transform3D] = []
    for j in range(gear.SHOES*2):previous.append(gear._link_poses[j])
    for k in range(241):
        var moved: float = k*gear.PITCH*.29
        state.belts = Vector2(moved,-moved)
        car.sync(state,STEP,7.)
        if not supported:
            continue
        for side in [0,1]:
            var sign_x := -1.0 if side==0 else 1.0
            for i in range(n):
                var w: Transform3D = gear._hub_poses[side*n+i]
                var expected := Vector3(sign_x*1.265,gear._axle,-2.1+4.2*i/float(n-1))
                error = maxf(error,w.origin.distance_to(expected))
            for i in range(gear.SHOES):
                var index: int = i+side*gear.SHOES
                var next: int = (i+1)%gear.SHOES+side*gear.SHOES
                var a: Transform3D = gear._link_poses[index]
                var b: Transform3D = gear._link_poses[next]
                var slot := previous[index]
                var width := a.origin.distance_to(b.origin)
                span.x = minf(span.x,width)
                span.y = maxf(span.y,width)
                error = maxf(error,absf(a.basis.determinant()-1.0))
                step_max = maxf(step_max,slot.origin.distance_to(a.origin))
                turn_max = maxf(turn_max,slot.basis.z.angle_to(a.basis.z))
                previous[index] = a
                probes += 1
    if supported:
        print("model ",model," links checked ",probes," pitch range ",span," largest frame step ",step_max,", angle ",turn_max,", pose error ",error)
        if not _check(span.x>.158 and span.y<.169 and step_max<.052 and turn_max<.235 and error<.00002,"continuous drive"):return false
    # Tensioner and spring-limit pass. Unloaded wheels must not punch through the lower run.
    var gap_min := 1.0
    for k in range(94):
        for j in range(springs.size()):
            springs[j] = .22*sin(.18*k+2.5*j)
        state.springs = springs
        car.sync(state,STEP,7.)
        for side in range(2):
            var path: PackedVector2Array = gear._paths[side]
            if not _check(gear._tangents[side].size()==path.size(),"tangent table"):return false
            for j in range(n):
                var centre := Vector2(-2.1+4.2*j/float(n-1),gear._axle+springs[side*n+j])
                for i in range(1,path.size()):
                    if path[i].y>.82:continue
                    var near := Geometry2D.get_closest_point_to_segment(centre,path[i-1],path[i])
                    gap_min = minf(gap_min,near.distance_to(centre)-gear._radius-gear.INSET)
    print("spring limit clearance ",gap_min)
    if not _check(gap_min>-.003,"wheel/chain interference"):return false
    state.springs.fill(0.0)
    state.belts = Vector2.ZERO
    state.scars = [{"p":Vector3(1.565,.57,-2.08),"n":Vector3.RIGHT,"piece":0,"through":false},{"p":Vector3(-1.565,.055,.47),"n":Vector3.LEFT,"piece":0,"through":true}]
    car.sync(state,STEP,7.)
    var references: PackedVector4Array = car._material.get_shader_parameter("directions")
    var saved: PackedVector4Array = car._material.get_shader_parameter("strikes")
    if not _check(int(references[0].w)/256==7 and int(references[1].w)/256==4,"track and wheel frames"):return false
    state.belts = Vector2(2.713,-1.913)
    state.scars.append({"p":Vector3(0.,.44,-.334),"n":Vector3.FORWARD,"piece":2,"through":false})
    car.sync(state,STEP,7.)
    var updated: PackedVector4Array = car._material.get_shader_parameter("strikes")
    if not _check(updated[1]==saved[0] and updated[2]==saved[1],"moving marks after new hit"):return false
    var scar := {"p":Vector3(.103,0.,-1.891),"n":Vector3.RIGHT,"piece":2,"through":true}
    state.kick = .75
    state.scars = [scar]
    car.sync(state,STEP,8.)
    var marks: PackedVector4Array = car._material.get_shader_parameter("strikes")
    var z: float = scar.p.z-.75*float(car.STROKE[model])
    if not _check(absf(marks[0].z-z)<.00001,"recoil offset capture"):return false
    state.kick = .0
    for i in range(21):state.scars.append({"p":Vector3(.02*i,.621,-.29),"n":Vector3.FORWARD,"piece":2,"through":i%3==0})
    car.sync(state,STEP,8.)
    marks = car._material.get_shader_parameter("strikes")
    if not _check(marks.size()==22 and absf(marks[21].z-z)<.00001,"persistent sliding mark"):return false
    car.free()
    return true

func run() -> void:
    for model in range(2):
        if not audit(model):return
    print("PASS MECHANICS")
    quit(0)

