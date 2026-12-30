extends SceneTree
## Run with godot --headless --path . --script res://lab/vehicle_cycle.gd
## Exit 1 on any discrepancy. Append -- --cycles-only for the lifecycle subset.
const Main = preload("res://command.gd")
const Car = preload("res://garage/armour.gd")
const Impact = preload("res://forces/impact.gd")
const DT := 1.0/60.0
const CYCLES := 48

# Only replace startup. Keep the actual yard, mission, optics and model lifecycle.
class Bench extends Main:
    func _ready() -> void:
        qa = true
        cfg.initialize(true)
        cfg.mission = 1
        land = Land.new()
        army = Node3D.new()
        camera = Camera3D.new()
        effects = Plumes.new()
        audio = Sound.new()
        ui = UI.new()
        ui.visible = false
        ui.game = self
        for node in [army,camera,effects,audio,ui]: add_child(node)
        rig = Sight.new(camera)
        set_process(false)
        set_physics_process(false)
        reset_orbit()
        yard()
        ready_for_input = true

var game: Bench
var errors := 0
var steps := 0
var released := 0
var cases := 0

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool, label: String) -> void:
    if not ok:
        if errors<20: printerr("FAIL ",label)
        errors += 1

func hidden(m: Car) -> bool:
    if m.is_visible_in_tree(): return false
    for child in m.find_children("*","GeometryInstance3D",true,false):
        if child.is_visible_in_tree(): return false
    return true

func clean(m: Car) -> bool:
    for key in ["mark_count","burnt","flame","splash"]:
        if m._material.get_shader_parameter(key): return false
    return m._gear._failure==[false,false] and m._slide.position.z==0.0 and m._wet==0.0 \
        and m._moving_marks.is_empty() and m._slide_offsets.is_empty()

# Record IDs only, so the test cannot keep a material or MultiMesh alive.
func retired(m: Car) -> Array:
    check(m.is_queued_for_deletion() and hidden(m),"visible while queued")
    var ids := []
    for obj in [m,m._material,m._gear,m._gear._shadow,m._gear._footprint.mesh]+m._gear._grids:
        ids.append(obj.get_instance_id())
    return ids

func bank_ids() -> Array:
    var ids := [Car._surface.get_instance_id(),Car._digits.get_instance_id()]
    for model in 2:
        ids.append(Car._seams[model].get_instance_id())
        for mesh in Car._stock[model].values(): ids.append(mesh.get_instance_id())
    return ids

func inspect_lod(m: Car, lod: int, q: int) -> void:
    var gear := m._gear
    var ok := m.is_visible_in_tree() and m._lod==lod and m._quality==q and gear._level==lod
    ok = ok and m._material.get_shader_parameter("fidelity")==lod
    ok = ok and m._shadow_hull.is_visible_in_tree()==(lod<2 or q==2)
    ok = ok and m._shadow_hull.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
    for i in 4:
        ok = ok and m._parts[i].mesh==m._bank[10*lod+i] and m._parts[i].is_visible_in_tree()
    for i in 5:
        ok = ok and gear._parts[i].is_visible_in_tree()==(lod<2)
        if lod<2: ok = ok and gear._grids[i].mesh==m._bank[10*lod+4+i]
    if m._distance>=45.0 or m._distance<=25.0:
        ok = ok and gear._footprint.is_visible_in_tree()==(m._distance<=25.0)
    check(ok,"model=%d quality=%d d=%.2f expected LOD=%d actual=%d"%[m._model,q,m._distance,lod,m._lod])
    steps += 1

func cycle() -> Array:
    var old := game.gallery_model
    game.change_model()
    var ids := retired(old)
    var show_car := game.gallery_model
    check(show_car._model!=old._model and clean(show_car),"showcase reset")
    game.start(false)
    var player := game.models[0]
    var ally := game.models[1]
    check(player._model==show_car._model and clean(player) and clean(ally),"new squad")
    check(player._material.get_shader_parameter("callsign")!=ally._material.get_shader_parameter("callsign"),"callsigns")
    var owned := {}
    for m in game.models+[show_car]:
        var mat: ShaderMaterial = m._material
        for item in [mat,m._gear._shadow,m._gear._grids[3]]:
            check(not owned.has(item),"shared mutable resource")
            owned[item] = true
        for node in m._parts+m._gear._parts: check(node.material_override==mat,"material binding")
        check(m._gear._footprint.material_override==m._gear._shadow and mat.shader==Car.Enamel,"shader binding")
        check(mat.get_shader_parameter("foundry")==Car._surface and mat.get_shader_parameter("stencil")==Car._digits \
            and mat.get_shader_parameter("seams")==Car._seams[m._model],"duplicated atlas")
        check(is_same(m._bank,Car._stock[m._model]) and m._gear._grids[3].instance_count==162,"bank or shoes")
        check(m._gear._count==5+m._model and mat.get_shader_parameter("heavy")==bool(m._model),"chassis")
    var s: Dictionary = game.units[0]
    for turn in 3:
        game.camera.global_position = s.pose.origin+Vector3.RIGHT*59.
        game._process(DT)
        game._scope()
        game._process(DT)
        check(hidden(player) and game.rig.scope==1,"scope entry")
        game._preference(0,1)
        check(hidden(player) and player._lod==(2 if game.cfg.quality==0 else 1),"quality while hidden")
        game.rig.change_scope(2,s)
        game._process(DT)
        check(hidden(player) and hidden(show_car) and hidden(game.models[4]) and ally.is_visible_in_tree(),"scope or inactive wave")
        game._scope()
        game._process(DT)
        var q: int = game.cfg.quality
        var x: float = [19.5,19.5,24.0][q]
        var y: float = [46.0,68.0,93.0][q]
        # Each boundary is approached from both directions, including its dead band.
        var route := [8.,x*1.05,x*1.2,x*.95,x*.8,32.,y*1.05,y*1.16,y*.94,y*.8,128.,8.]
        var expected := [0,0,1,1,0,1,1,2,2,1,2,0]
        for i in route.size():
            s.belts += Vector2(.115,.071)
            game.camera.global_position = s.pose.origin+Vector3.RIGHT*route[i]
            game._process(DT)
            inspect_lod(player,expected[i],q)
        for side in 2:
            check(absf(player._gear._last_distance[side]-s.belts[side])<.0001,"stale track after far LOD")
    var dirty := s.duplicate(true)
    dirty.faults = {"left":3.0}
    dirty.wet = true
    dirty.blaze = 2.0
    dirty.kick = .7
    dirty.scars = [{"piece":0,"p":Vector3(-1.56,.07,.44),"n":Vector3.LEFT,"through":false},
        {"piece":2,"p":Vector3(.08,0,-1.3),"n":Vector3.RIGHT,"through":true}]
    player.sync(dirty,DT,8.)
    check(player._gear._failure[0] and player._moving_marks.size()==1 and player._slide_offsets.size()==1 \
        and player._material.get_shader_parameter("mark_count")==2 and player._wet==1.0 \
        and player._material.get_shader_parameter("flame")==1.0 and player._slide.position.z>0.0,"damage fixture")
    check(clean(ally) and clean(show_car) and hidden(show_car),"cross-vehicle contamination")
    var squad := game.models.duplicate()
    game.yard()
    for m in squad+[show_car]: ids.append_array(retired(m))
    return ids

func cycles() -> void:
    for warm in 2:
        cycle()
        await process_frame
    var shared := bank_ids()
    var base := get_node_count()
    var before := OS.get_static_memory_usage()
    var low := before
    var high := before
    for i in CYCLES:
        var ids := cycle()
        await process_frame
        for id in ids:
            check(not is_instance_id_valid(id),"retained instance %s"%id)
            released += 1
        ids.clear()
        check(game.army.get_child_count()==0 and get_node_count()==base and clean(game.gallery_model),"yard cycle %d"%i)
        check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)==0,"orphan cycle %d"%i)
        check(shared==bank_ids() and shared.size()==48,"bank growth")
        low = mini(low,OS.get_static_memory_usage())
        high = maxi(high,OS.get_static_memory_usage())
    print("CYCLES ",CYCLES," + 2 warm, LOD checks=",steps," released IDs=",released," yard nodes=",base,
        " shared IDs=",shared.size()," static bytes (before/min/max/end)=", [before,low,high,OS.get_static_memory_usage()])

func hit(v, z: float) -> void:
    var h := Impact.contact(v,v.pose*Vector3(-3,.073,z),v.pose*Vector3(0,.073,z))
    check(h.get("part")=="left","impact missed belt")
    Impact.hit_vehicle(v,h,{"id":1,"ammo":1,"v":v.pose.basis.x*500.},game.sim.rng,game.sim.clock)

# All three assemblies consume the same sample. Only their visibility/LOD differs.
func tick(near_car: Car, far_car: Car, input: Dictionary={}) -> void:
    game.sim.step(DT,input)
    game.units = game.sim.sample()
    game._process(DT)
    near_car.sync(game.units[0],DT,8.)
    far_car.sync(game.units[0],DT,128. if game.rig.scope else 8.)

func history(model: int, repeat_hit: bool) -> void:
    game.start(false)
    var player := game.models[0]
    var v := game.sim.vehicles[0]
    var ref := Car.new()
    var far_car := Car.new()
    for car in [ref,far_car]:
        root.add_child(car)
        car.setup(model,0,170,1)
        car.sync(game.units[0],DT,8.)
        check(car._gear._link_poses==player._gear._link_poses,"initial shoe poses")
    if not repeat_hit: game._scope()
    hit(v,.44)
    tick(ref,far_car)
    if repeat_hit: game._scope()
    for i in 480:
        tick(ref,far_car,{"repair":i==0,"throttle":1.0 if i>=420 else 0.0})
    check(hidden(player) and far_car._lod==2 and v.faults.is_empty() and v.belts.x>1.0,"repair/motion while hidden")
    if repeat_hit:
        hit(v,-.61)
        tick(ref,far_car)
    game._scope()
    game._process(DT)
    far_car.sync(game.units[0],DT,8.)
    for car in [player,far_car]:
        var tag := "model=%d %s"%[model,"scope" if car==player else "LOD2"]
        check(car.is_visible_in_tree() and car._lod==0 and car._material.get_shader_parameter("mark_count")==v.scars.size(),tag+" reveal")
        if repeat_hit:
            var a: float = car._gear._last_distance[0]
            var b: float = ref._gear._last_distance[0]
            var delta: float = car._gear._link_poses[0].origin.distance_to(ref._gear._link_poses[0].origin)
            check(v.faults.has("left") and absf(b-v.belts.x)<.0001,tag+" control lock")
            check(absf(a-b)<.0001 and delta<.002,tag+" rebreak belt=%.6f expected=%.6f shoe0_delta=%.6f"%[a,b,delta])
        else:
            var a := int(car._material.get_shader_parameter("directions")[0].w)
            var b := int(ref._material.get_shader_parameter("directions")[0].w)
            # Independent spring caches ignore changes up to 0.35 mm each.
            var peak := 0.0
            for i in 162:
                var point: Vector3 = car._gear._link_poses[i].origin
                peak = maxf(peak,point.distance_to(ref._gear._link_poses[i].origin))
            check(b/256==7 and peak<.001,tag+" control shoes")
            check(a==b,tag+" scar slot=%d expected=%d max_pose_mm=%.4f"%[a,b,1000.*peak])
        cases += 1
    ref.free()
    far_car.free()

func respawn(model: int) -> void:
    game.start(false)
    var sim := game.sim
    var v := sim.vehicles[0]
    v.p = Vector2(350,10)
    v.ground(game.land,true)
    v.articulate()
    hit(v,.44)
    sim.wreck(v,1,"QA")
    for i in 183:
        game.units = sim.sample()
        game.camera.global_position = game.units[0].pose.origin+Vector3(7,2,1)
        game._process(DT)
        if sim.vehicles[0]!=v: break
        if i==0: check(game.models[0]._wet==1.0 and game.models[0]._dead,"wet wreck")
        sim.step(DT)
    var m := game.models[0]
    var fresh := Car.new()
    root.add_child(fresh)
    fresh.setup(model,0,170,1)
    fresh.sync(game.units[0],DT,8.)
    check(sim.vehicles[0]!=v and game.units[0].live and not game.land.wet(game.units[0].p),"dry replacement")
    check(not m._dead and m._moving_marks.is_empty() and not m._gear._failure[0] and clean(fresh),"wreck reset")
    check(clean(m) and m._gear._strength==fresh._gear._strength,
        "model=%d dry respawn splash=%.6f/%.1f contact=%.6f/%.1f"%[model,m._wet,fresh._wet,m._gear._strength,fresh._gear._strength])
    fresh.free()
    cases += 1

func run() -> void:
    var only := "--cycles-only" in OS.get_cmdline_user_args()
    var initial := get_node_count()
    game = Bench.new()
    root.add_child(game)
    await cycles()
    check(steps==(CYCLES+2)*36 and released==100*CYCLES,"incomplete cycles")
    if not only:
        game.cfg.mission = 3
        for model in 2:
            if game.cfg.model!=model: game.change_model()
            history(model,false)
            history(model,true)
            respawn(model)
            game.yard()
            await process_frame
        check(cases==10,"incomplete histories")
    game.free()
    await process_frame
    check(get_node_count()==initial and Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)==0,"scene teardown")
    print("PASS" if errors==0 else "FAIL"," VEHICLE_CYCLE histories=",cases," errors=",errors," final_nodes=",get_node_count())
    quit(int(errors!=0))
