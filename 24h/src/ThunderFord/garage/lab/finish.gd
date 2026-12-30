extends SceneTree
## TF4C material bench. Default: pose checks, also usable with --headless.
## GL: -- --shots [--before | --compare] [--valley]. Only writes to user://tf4c/.
const Car = preload("res://garage/armour.gd")
const Vehicle = preload("res://forces/vehicle.gd")
const Land = preload("res://valley/land.gd")
const Stage = preload("res://valley/stage.gd")
const Observer = preload("res://director/observer.gd")
const DT := 1.0 / 60.0
const ROAD := Vector2(0,103)
const FORD := Vector2(350,10)
const BEFORE := "user://tf4c/before"
const AFTER := "user://tf4c/after"

var land := Land.new()
var lens := Camera3D.new()
var rig: Observer
var stage := Stage.new()
var car: Car
var sim: Vehicle
var shots := false
var valley := false
var folder := AFTER
var compare := false
var records := {}
var prior := {}
var failures := 0

func _initialize() -> void:
    run.call_deferred()

func check(ok: bool, label: String) -> void:
    if not ok:
        failures += 1
        push_error("FAIL FINISH " + label)

# Actual one-metre survey and NE-SW diagonals. Neutral surfaces in place of
# the omitted scenery, water textures and cloud panorama. No scene import.
func patch(at: Vector2, half: int) -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var stride := 2*half+1
    for z in stride:
        for x in stride:
            var p := at + Vector2(x-half,z-half)
            st.add_vertex(Vector3(p.x,land.height(p),p.y))
            if x>0 and z>0:
                var i := z*stride+x
                for k in [i-stride-1,i-stride,i-1,i-1,i-stride,i]:
                    st.add_index(k)
    st.generate_normals()
    surface(st.commit(),Color("#695a46"))

func surface(mesh: Mesh, color: Color) -> void:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = .92
    var node := MeshInstance3D.new()
    node.mesh = mesh
    node.material_override = mat
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    stage.add_child(node)

func light() -> void:
    if valley:
        stage.setup(land,1)
        return
    var sky := Image.create(8,64,false,Image.FORMAT_RGB8)
    for y in 64:
        var t := (y+.5)/64.0
        var c := Color("#627e9a").lerp(Color("#a8afb3"),smoothstep(.05,.50,t))
        c = c.lerp(Color("#433c32"),smoothstep(.49,.60,t))
        sky.fill_rect(Rect2i(0,y,8,1),c)
    sky.generate_mipmaps()
    stage._assets = Stage.Workshop.new()
    stage._assets.clouds = stage._assets.material(preload("res://valley/cloudbank.gdshader"),
        {"dome":ImageTexture.create_from_image(sky)})
    stage._sky()
    stage.daylight.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
    stage.daylight.directional_shadow_max_distance = 91.0
    patch(ROAD,66)
    patch(FORD,32)
    var water := PlaneMesh.new()
    water.size = Vector2(62,50)
    water.center_offset = Vector3(FORD.x,Land.WATER,6)
    surface(water,Color("#6a8188"))

func vehicle(at: Vector2, yaw: float, turn: float, lift: float) -> void:
    sim = Vehicle.new(0,car._model,0,at,yaw,"player",1)
    sim.turn = turn
    sim.lift = lift
    sim.ground(land,true)
    sim.articulate()

func sync_car(distance: float) -> void:
    var s := sim.snapshot()
    s.wet = land.wet(sim.p)
    car.sync(s,DT,distance)
    check(car.muzzle().distance_to(s.muzzle)<.001,"muzzle")
    check(car._gear._footprint.visible==(distance<45.0),"footprint")
    check(car._material.get_shader_parameter("fidelity")==car._lod,"fidelity")

func view(offset: Vector3, aim: Vector3, fov: float=37.5) -> void:
    lens.fov = fov
    lens.look_at_from_position(sim.pose.origin+offset,sim.pose.origin+aim)

func take(label: String, lod: int=0) -> void:
    var key := ("swift_" if car._model==0 else "tusk_") + label
    check(car._lod==lod,key+" LOD")
    if not shots:
        records[key] = lod
        return
    if valley and label!="repeat":
        var state := sim.snapshot()
        state.wet = land.wet(sim.p)
        stage.tick(DT,lens.global_position,[state])
    for i in (2 if records.is_empty() else 1):
        await process_frame
        await RenderingServer.frame_post_draw
    var frame := root.get_texture().get_image()
    if frame==null or frame.is_empty():
        check(false,key+" missing image")
        return
    frame.convert(Image.FORMAT_RGB8)
    var path := folder.path_join(key+".png")
    check(frame.save_png(path)==OK,key+" PNG")
    var pose := hash([sim.pose,sim.turret,sim.gun,sim.belts,sim.springs,sim.scars,car._wet,car._gear._link_poses,
        car._gear._hub_poses,lens.global_transform,lens.fov,frame.get_size(),root.msaa_3d])
    var record := [pose,lod]
    for pass_id in [Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_TYPE_SHADOW]:
        record.append(root.get_render_info(pass_id,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
        record.append(root.get_render_info(pass_id,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
    records[key] = record
    check(record[2]>0 and record[3]>0,key+" empty view")
    print(key," pose/lod, visible and shadow calls/primitives ",record," wet=",snappedf(car._wet,.001))
    if label=="repeat":
        var still := Image.load_from_file(folder.path_join(key.replace("repeat","close")+".png"))
        check(still!=null and still.get_data()==frame.get_data(),key+" static image changed")
    if compare:
        var base_record: Array = prior.get(key,[])
        check(base_record.map(func(n): return int(n))==record,key+" mismatched pose, viewport or render counters")
        var base := Image.load_from_file(BEFORE.path_join(key+".png"))
        if base==null or base.get_size()!=frame.get_size():
            check(false,key+" missing or incompatible baseline")
        else:
            base.convert(Image.FORMAT_RGB8)
            var same := base.get_data()==frame.get_data()
            print(key," identical RGB: ",same)
            # With the same backend and settings the closed far hull should be untouched.
            if lod==2:
                check(same,key+" changed at far LOD")
            elif label=="yard" or label=="scars":
                check(not same,key+" no change, check the baseline and installed shaders")

func series(model: int) -> void:
    if valley and shots:
        stage.clear_changes()
    car = Car.new()
    root.add_child(car)
    car.setup(model,0,170,1)
    var heavy := model==1
    # Same presets and impact sites as the in-game showroom and lab/pictures.
    vehicle(ROAD,PI-.085,.295,.06)
    sync_car(6.)
    var d := 12.7 if heavy else 12.1
    rig.showroom(sim.snapshot(),land,.684,.165,d,d*.193,DT)
    await take("yard")
    vehicle(ROAD,PI-.085,.305,.054)
    sim.scars = [
        {"piece":1,"n":Vector3(-.671,.209,-.712) if heavy else Vector3(-.584,.242,-.775),"p":Vector3(-.970,.679,-.816) if heavy else Vector3(-.949,.679,-.788),"through":true},
        {"piece":0,"n":Vector3(0,.676,-.737) if heavy else Vector3(0,.782,-.623),"p":Vector3(-.024,1.567,-2.605) if heavy else Vector3(-.024,1.52,-2.537),"through":false},
        {"piece":1,"n":Vector3(-.983,.182,0),"p":Vector3(-1.318,.49,.473) if heavy else Vector3(-1.216,.49,.473),"through":true}]
    sync_car(6.)
    rig.showroom(sim.snapshot(),land,.625,.224,9.1,9.1*.193,DT)
    check(car._material.get_shader_parameter("mark_count")==3,"impact buffer")
    await take("scars")
    vehicle(ROAD,-.127,.16,.064)
    sync_car(6.)
    view(Vector3(-6.35,2.88,8.55),Vector3(-1.43,1.35,-1.04),37.)
    await take("light")
    vehicle(ROAD,PI-.085,.295,.06)
    sync_car(6.)
    view(Vector3(5.35,1.22,2.6),Vector3(.6,.77,.38),32.)
    await take("close")
    await take("repeat")
    view(Vector3(-6.0,1.45,-2.1),Vector3(-.65,.81,-.38),32.)
    await take("sun")
    for dist in [16.0,32.0,85.0]:
        sync_car(dist)
        view(Vector3(.92,.19,.35).normalized()*dist,Vector3(0,1.35,0))
        await take("range%d"%int(dist),0 if dist<20 else (1 if dist<80 else 2))
    # Fixed integration steps, independent of readback or PC frame time.
    sync_car(9.)
    var first := car._gear._link_poses[0]
    sim.scars = [{"piece":0, "n":Vector3.LEFT, "p":car._gear._hub_poses[1]*Vector3(.205,.0,.18),"through":false}]
    sync_car(9.)
    var anchors := car._moving_marks.duplicate(true)
    check(anchors.size()==1 and anchors.values()[0].get("id",-1)==1025,"wheel strike")
    for i in range(66):
        sim.drive(land,DT,{"throttle":.85,"steer":.16})
        sim.articulate()
        sync_car(9.)
        if i>=59 and i%2==1:
            view(Vector3(9.28,2.12,2.54),Vector3(0,1.30,.97))
            await take("drive%d"%(i+1))
    check(sim.speed>1.0 and sim.belts.x!=sim.belts.y and car._gear._link_poses[0]!=first,"drive")
    check(car._moving_marks==anchors,"moving target")
    for i in 5:
        var dist := 32.0 if i<3 else 85.0
        for step in 2:
            sim.drive(land,DT,{"throttle":.85,"steer":.16})
            sim.articulate()
            sync_car(dist)
        view(Vector3(.92,.19,.35).normalized()*dist,Vector3(0,1.35,0))
        await take("roll%d"%i,1 if i<3 else 2)
    vehicle(FORD,PI,.12,.056)
    sync_car(9.)
    check(land.wet(sim.p) and car._wet==1.0,"ford")
    for i in 360:
        sim.drive(land,DT,{"throttle":.87})
        sim.articulate()
        sync_car(9.)
        if i==45:
            view(Vector3(9.75,1.92,1.7),Vector3(0,1.18,1.15))
            await take("ford")
        if not land.wet(sim.p):
            break
    check(car._wet<1.0 and car._wet>.98 and sim.p.y>FORD.y+4.0,"bank")
    view(Vector3(7.1,1.72,-4.28),Vector3(.35,1.1,.0))
    await take("exit")
    # Same pose on the road with the game's lingering splash, then dried in place.
    vehicle(ROAD,PI-.085,.295,.06)
    sync_car(6.)
    view(Vector3(5.35,1.22,2.6),Vector3(.6,.77,.38),32.)
    await take("damp")
    car.sync(sim.snapshot(),12.,6.)
    check(car._wet==0.0,"dry")
    await take("dry")
    car.free()

func run() -> void:
    var args := OS.get_cmdline_user_args()
    shots = "--shots" in args
    valley = "--valley" in args
    compare = "--compare" in args
    if "--before" in args:
        folder = BEFORE
    root.add_child(stage)
    root.add_child(lens)
    rig = Observer.new(lens)
    if (compare or folder==BEFORE) and not shots:
        check(false,"--before and --compare require --shots")
    if valley and not shots:
        check(false,"--valley requires --shots")
    if shots:
        check(DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()=="gl_compatibility","use a GL Compatibility display")
        check(DirAccess.make_dir_recursive_absolute(folder)==OK,"output directory")
        if compare:
            var index := BEFORE.path_join("frames.json")
            check(folder!=BEFORE and FileAccess.file_exists(index),"capture --before first")
            if failures==0:
                var data = JSON.parse_string(FileAccess.get_file_as_string(index))
                if data is Dictionary:
                    prior = data
                else:
                    check(false,"invalid baseline index")
    if failures==0:
        # Freeze shader time. The vehicle simulation advances explicitly in series().
        Engine.time_scale = 0.0
        if shots:
            light()
            print("FINISH ",RenderingServer.get_video_adapter_name()," ",root.size," MSAA=",root.msaa_3d," ",folder)
        for model in 2:
            await series(model)
        if shots:
            var file := FileAccess.open(folder.path_join("frames.json"),FileAccess.WRITE)
            check(file!=null,"frames.json")
            if file:
                file.store_line(JSON.stringify(records,"  "))
        check(records.size()==44,"incomplete set")
    print("PASS FINISH" if failures==0 else "FAIL FINISH"," views=",records.size()," GL=",shots," errors=",failures)
    quit(0 if failures==0 else 1)
