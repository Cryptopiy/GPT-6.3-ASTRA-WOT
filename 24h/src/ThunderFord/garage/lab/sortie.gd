extends SceneTree
## Real battle, real height field and damage volumes. Does not touch the user's save directory.
const Vehicle = preload("res://garage/armour.gd")
const Land = preload("res://valley/land.gd")
const Battle = preload("res://forces/battle.gd")
const Impact = preload("res://forces/impact.gd")
const STEP := 1./60.

func _initialize() -> void:
    run.call_deferred()

func _expect(ok: bool, message: String) -> bool:
    if ok:
        return true
    print("FAIL ",message)
    quit(1)
    return false

func _visit(model: int, land) -> bool:
    land.reset()
    var battle = Battle.new(land,3,model,1,172)
    var sim = battle.vehicles[0]
    var car = Vehicle.new()
    root.add_child(car)
    car.setup(model,0,32 if model==0 else 154,1)
    var max_muzzle := 0.0
    var max_angular := 0.0
    var max_spring := 0.0
    var max_ground := 0.0
    var path_min := 99.0
    var path_max := 0.0
    var max_pivot := 0.0
    var max_slip := 0.0
    var stationary := false
    var repaired := false
    var recoils := 0
    var pivoted := false
    var snapshots := 0
    var positions := []
    for k in range(810):
        var t := k*STEP
        var cmd := {"throttle":1.0 if k<225 else (-.7 if k>609 else 0.),"steer":.48*sin(t*2.8) if k<196 else (1.0 if k>464 and k<592 else .0),"brake":k>=225 and k<430,"yaw":.58*sin(t*.7),"pitch":.117*cos(t*1.5),"trigger":k%20==6,"repair":k==342}
        if k==316:
            sim.faults["left"] = .81
        battle.step(STEP,cmd)
        var s: Dictionary = battle.sample()[0]
        s["wet"] = land.wet(s.p)
        car.sync(s,STEP,8.25)
        snapshots+=1
        var muzzle_error := car.muzzle().distance_to(s.muzzle)
        max_muzzle = maxf(max_muzzle,muzzle_error)
        max_angular = maxf(max_angular,(-car._slide.global_transform.basis.z).distance_to(s.direction))
        max_pivot = maxf(max_pivot,car._turret.global_transform.origin.distance_to(s.turret.origin))
        if s.kick>.98:recoils+=1
        if k==324:stationary = car._gear._failure[0] and not car._gear._failure[1]
        if k==425:repaired = not car._gear._failure[0] and not car._gear._failure[1]
        if k>485 and k<578 and absf(s.belts.x-s.belts.y)>1.0:pivoted=true
        var n := 5+model
        for i in range(2*n):
            var displ: float = s.springs[i]
            max_spring = maxf(max_spring,absf(displ))
            var local := Vector3(-1.265 if i<n else 1.265,displ,-2.1+4.2*(i%n)/float(n-1))
            var wp: Vector3 = s.pose*local
            max_ground = maxf(max_ground,absf(wp.y-land.height(Vector2(wp.x,wp.z))))
            max_slip = maxf(max_slip,absf(car._gear._spring_cache[i]-displ))
        for side in range(2):
            var path: PackedVector2Array = car._gear._paths[side]
            if not _expect(path[0].distance_to(path[-1])<.0001,"open chain"):return false
            if not car._gear._failure[side]:
                path_min = minf(path_min,car._gear._distances[side][-1])
                path_max = maxf(path_max,car._gear._distances[side][-1])
        if k in [165,324,511]:
            positions.append([s.pose,s.belts,s.springs,s.turn,s.lift,s.kick])
    if not _expect(max_muzzle<.000155 and max_angular<.000005,"muzzle transform"):return false
    if not _expect(stationary and repaired and pivoted and recoils>0,"repair, steering, recoil"):return false
    if not _expect(max_slip<.00131,"suspension tolerance"):return false
    if not _expect(path_min>12.5 and path_max<14.3,"unexpected path length"):return false
    print("model=",model," snapshots=",snapshots," muzzle=",max_muzzle," direction=",max_angular," pivot=",max_pivot," shots=",recoils," spring span=",max_spring," spring error=",max_slip," ground error=",max_ground," chain=",Vector2(path_min,path_max))
    sim.turn=0.
    sim.lift=0.
    sim.kick=0.
    sim.articulate()
    sim.scars.clear()
    var probes := [[0, Vector3(.55,1.44,-4.1),Vector3(.55,1.44,-1.78)],[1,Vector3(2.75,.6,.041),Vector3(0,.6,.041)],[2,Vector3(1.5,.04,-1.88),Vector3(-.3,.04,-1.88)],[2,Vector3(.303,.088,-1.39),Vector3(.303,.088,.36)]]
    var parts := [sim.pose,sim.turret,sim.gun]
    for probe in probes:
        var tf:Transform3D = parts[probe[0]]
        var hit: Dictionary = Impact.contact(sim,tf*probe[1],tf*probe[2])
        if not _expect(not hit.is_empty() and hit.piece==probe[0],"wrong impact frame "+str(probe[0])):return false
        Impact._scar(sim,hit,sim.scars.size()%2==0)
    var sample: Dictionary = sim.snapshot()
    car.sync(sample,STEP,7.2)
    if not _expect(car._material.get_shader_parameter("mark_count")==4,"impact projection count"):return false
    var strikes: PackedVector4Array = car._material.get_shader_parameter("strikes")
    var directions: PackedVector4Array = car._material.get_shader_parameter("directions")
    for i in range(4):
        var strike := strikes[3-i]
        var normal := directions[3-i]
        var expected: Dictionary = sample.scars[i]
        if not _expect(Vector3(strike.x,strike.y,strike.z).distance_to(expected.p)<.00001,"wrong strike placement"):return false
        if not _expect(Vector3(normal.x,normal.y,normal.z).distance_to(expected.n)<.00001,"wrong strike orientation"):return false
    print("simulated strike coordinates ",strikes.slice(0,4))
    car.free()
    return true

func run() -> void:
    var land=Land.new()
    for model in range(2):
        if not _visit(model,land):return
    print("PASS SORTIE")
    quit(0)

