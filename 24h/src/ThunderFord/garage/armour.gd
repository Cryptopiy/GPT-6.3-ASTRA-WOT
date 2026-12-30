extends Node3D

## Presentation only. All simulation transforms and distances use metres and radians.
const Gear = preload("res://garage/running_gear.gd")
const Enamel = preload("res://garage/enamel.gdshader")
const PIVOT := Vector3(0, 1.72, -.30)
const TRUNNION := Vector3(0, .57, -1.07)
const BARRELS := [3.50, 4.07]
const STROKE := [.31, .41]
const FILES := ["res://garage/swift.dat", "res://garage/tusk.dat"]
const RANGES := [Vector2(10.5,46), Vector2(16,68), Vector2(24,93)]

# One geometry bank per chassis, regardless of force, tactical marking or vehicle count.
static var _stock: Dictionary = {}
static var _surface: Texture2D
static var _digits: Texture2D
static var _seams: Dictionary = {}
var _bank: Dictionary
var _parts: Array[MeshInstance3D] = []
var _gear := Gear.new()
var _material: ShaderMaterial
var _hull: MeshInstance3D
var _shadow_hull: MeshInstance3D
var _turret: MeshInstance3D
var _gun: MeshInstance3D
var _slide: MeshInstance3D
var _model := 0
var _quality := 1
var _lod := -1
var _distance := 0.0
var _primary := false
var _scar_key := -1
var _scar_source: Array = []
var _latest_scar: Dictionary = {}
var _slide_offsets: Dictionary = {}
var _moving_marks: Dictionary = {}
var _fire := -1.0
var _dead := false
var _wet := 0.0
var _previous_speed := 0.0
var _controller: Node

static func _unpack(path: String) -> PackedByteArray:
    var bytes := FileAccess.get_file_as_bytes(path)
    assert(bytes.size() > 8, "Missing vehicle payload " + path)
    var size := bytes.decode_u32(0)
    var data := bytes.slice(4).decompress(size,FileAccess.COMPRESSION_DEFLATE)
    assert(data.size()==size,"Damaged vehicle payload " + path)
    return data

static func _texture(path: String, w: int, h: int, format: Image.Format) -> Texture2D:
    var image := Image.create_from_data(w,h,false,format,_unpack(path))
    image.generate_mipmaps()
    return ImageTexture.create_from_image(image)

static func _read_bank(path: String) -> Dictionary:
    var data := _unpack(path)
    var out := {}
    var pos := 0
    var slots := [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_INDEX]
    var tags := [TYPE_PACKED_VECTOR3_ARRAY,TYPE_PACKED_VECTOR3_ARRAY,TYPE_PACKED_COLOR_ARRAY,TYPE_PACKED_VECTOR2_ARRAY,TYPE_PACKED_VECTOR2_ARRAY,TYPE_PACKED_INT32_ARRAY]
    var strides := [12,12,16,8,8,4]
    while pos < data.size():
        var key := data.decode_u32(pos)
        var n := data.decode_u32(pos+4)
        var count := data.decode_u32(pos+8)
        pos += 12
        var arrays := []
        arrays.resize(Mesh.ARRAY_MAX)
        for k in range(6):
            var size := count if k==5 else n
            assert(data.decode_u32(pos)==tags[k] and data.decode_u32(pos+4)==size,"Unexpected vehicle vertex channel")
            arrays[slots[k]] = data.decode_var(pos,false)
            pos += 8 + size*int(strides[k])
        var mesh := ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        out[key] = mesh
    return out

static func prepare(model: int) -> void:
    if _surface == null:
        _surface = _texture("res://garage/foundry.dat",1024,1024,Image.FORMAT_RGBA8)
        _digits = _texture("res://garage/stencil.dat",960,128,Image.FORMAT_R8)
    if not _stock.has(model):
        var trace_path: String = "res://garage/swift_seams.dat" if model==0 else "res://garage/tusk_seams.dat"
        if FileAccess.file_exists(trace_path):
            _seams[model] = _texture(trace_path,1536,1536,Image.FORMAT_RG8)
        _stock[model] = _read_bank(FILES[model])

func _part(parent: Node3D, label: String, offset: Vector3) -> MeshInstance3D:
    var part := MeshInstance3D.new()
    part.name = label
    part.position = offset
    part.material_override = _material
    parent.add_child(part)
    _parts.append(part)
    return part

func setup(model: int, team: int, number: int, quality: int) -> void:
    assert(_parts.is_empty(),"Attach a fresh vehicle before calling setup")
    _model = clampi(model,0,1)
    prepare(_model)
    _bank = _stock[_model]
    _material = ShaderMaterial.new()
    _material.shader = Enamel
    _material.set_shader_parameter("foundry",_surface)
    _material.set_shader_parameter("stencil",_digits)
    if _seams.has(model):
        _material.set_shader_parameter("seams",_seams[model])
    var n := absi(number)%1000
    var code := Vector4(10.0+clampi(team,0,1),float(floori(n*.01)),float(floori(n*.1)%10),float(n%10))
    if n<100:
        code.y = 12.0
    _material.set_shader_parameter("callsign",code)
    var tint := Vector3(.368,.394,.266) if team==0 else Vector3(.416,.358,.291)
    tint *= .958 + .009*float(posmod(n*17,10))
    if _model==1:
        tint *= Vector3(.975,.958,.956)
    _material.set_shader_parameter("enamel",tint)
    _material.set_shader_parameter("lot",Vector2(fposmod(n*.1357,1.0),fposmod(n*.2911,1.0)))
    _material.set_shader_parameter("heavy",_model==1)
    _hull = _part(self,"Hull",Vector3.ZERO)
    # The sun sees the closed hull and wheel envelope instead of every hidden pin.
    # The actual camera still receives the full working suspension and linked shoes.
    _shadow_hull = MeshInstance3D.new()
    _shadow_hull.name = "ChassisShadow"
    _shadow_hull.mesh = _bank[20]
    _shadow_hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
    _shadow_hull.scale = Vector3(.974,.979,.979)
    _shadow_hull.position.y = .008
    add_child(_shadow_hull)
    _turret = _part(self,"Turret",PIVOT)
    _gun = _part(_turret,"Trunnion",TRUNNION)
    _slide = _part(_gun,"RecoilSlide",Vector3.ZERO)
    _gear.mount(self,_model==1,_material)
    detail(quality)
    _gear.drive(Vector2.ZERO,PackedFloat32Array(),{},0.0)
    _material.set_shader_parameter("to_hull",global_transform.affine_inverse())
    set_physics_process(false)
    visibility_changed.connect(_visibility_changed)

# Command skips sync() for the player in the sight or behind near cover.
# Read the current sample on entry, then follow the parent's physics ticks.
func _visibility_changed() -> void:
    if visible:
        _controller = null
        set_physics_process(false)
        _gear.resume()
    elif _primary and is_inside_tree():
        var scene := get_parent().get_parent()
        if scene!=null and scene.get("army")==get_parent():
            _controller = scene
            set_physics_process(true)
            _hidden_damage()

func _physics_process(_dt: float) -> void:
    if _controller!=null and not is_queued_for_deletion():
        _hidden_damage()

func _hidden_damage() -> void:
    var units: Array = _controller.get("units")
    if units.is_empty(): return
    var s: Dictionary = units[0]
    _condition(s)
    _damage(s,true)

func _select(reload_meshes: bool=false) -> void:
    var cuts: Vector2 = RANGES[_quality]
    if _primary:
        cuts.x = maxf(cuts.x,19.5)
    if _lod==0:
        cuts.x *= 1.135
    elif _lod==1:
        cuts.x *= .89
        cuts.y *= 1.116
    elif _lod==2:
        cuts.y *= .885
    var next := 0 if _distance<cuts.x else (1 if _distance<cuts.y else 2)
    if next==_lod and not reload_meshes:
        return
    _lod = next
    for i in range(_parts.size()):
        _parts[i].mesh = _bank[_lod*10+i]
        _parts[i].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _lod<2 or _quality>1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _shadow_hull.visible = _lod<2 or _quality>1
    _gear.level(_bank,_lod,_quality)
    _material.set_shader_parameter("fidelity",_lod)

func detail(level: int) -> void:
    _quality = clampi(level,0,2)
    if not _parts.is_empty():
        _select(true)

func _recoil(s: Dictionary) -> float:
    return clampf(float(s.kick),0.0,1.0)*float(STROKE[_model])

func _damage(s: Dictionary, skipped: bool) -> void:
    var scars: Array = s.get("scars",[])
    var key := scars.hash()
    var same_queue := is_same(scars,_scar_source)
    if key==_scar_key and (not same_queue or scars.is_empty() or is_same(scars[-1],_latest_scar)):
        return
    _scar_key = key
    var n := mini(22,scars.size())
    # Impact appends distinct records and evicts the oldest at 22. A second
    # hit at identical hull coordinates can belong to a different shoe.
    var added := 0 if same_queue else maxi(0,scars.size()-_scar_source.size())
    while added<n:
        var prior: Dictionary = scars[-1-added]
        if is_same(prior,_latest_scar) or (not same_queue and prior==_latest_scar):
            break
        added += 1
    _scar_source = scars
    _latest_scar = scars[-1] if n>0 else {}
    _material.set_shader_parameter("mark_count",n)
    if n<=0:
        _slide_offsets.clear()
        _moving_marks.clear()
        return
    var strikes := PackedVector4Array()
    var directions := PackedVector4Array()
    var retained := {}
    var anchors := {}
    strikes.resize(22)
    directions.resize(22)
    for i in range(n):
        var scar: Dictionary = scars[scars.size()-1-i]
        var previous := i-added
        var p: Vector3 = scar.p
        var frame: int = scar.piece
        # The collar moves with the trunnion. A mark on the tube must follow the recoil slide.
        if int(scar.piece)==2 and p.z<-.55:
            var offset: float = _slide_offsets.get(previous,_recoil(s))
            retained[i] = offset
            p.z -= offset
        var normal: Vector3 = scar.n
        normal = normal.normalized() if normal.length_squared()>.01 else Vector3.UP
        if frame==0 and absf(p.x)>.95 and p.y<1.21:
            var attached: Dictionary
            if _moving_marks.has(previous):
                attached = _moving_marks[previous]
            else:
                attached = _gear.locate_scar(p,normal,s if skipped else {})
            anchors[i] = attached
            if not attached.is_empty():
                p = attached.p
                normal = attached.n
                frame = attached.id
        strikes[i] = Vector4(p.x,p.y,p.z,1.0 if scar.through else 0.0)
        directions[i] = Vector4(normal.x,normal.y,normal.z,float(frame))
    _slide_offsets = retained
    _moving_marks = anchors
    _material.set_shader_parameter("strikes",strikes)
    _material.set_shader_parameter("directions",directions)

func _condition(s: Dictionary) -> void:
    var dead := not bool(s.get("live",true))
    var fire := 1.0 if float(s.get("blaze",0.0))>0.0 else 0.0
    if _dead and not dead:
        # The range reuses the display slot. Clear the wreck's water film
        # before evaluating this vehicle's own water and contact strength.
        _wet = 0.0
        _material.set_shader_parameter("splash",0.0)
        _gear.resume(true)
        _scar_key = -1
        _moving_marks.clear()
        _slide_offsets.clear()
    if _dead!=dead or _fire!=fire:
        _fire = fire
        _dead = dead
        _material.set_shader_parameter("burnt",1.0 if _dead else 0.0)
        _material.set_shader_parameter("flame",_fire)

func sync(s: Dictionary, dt: float, distance: float) -> void:
    var pose: Transform3D = s.pose
    global_transform = pose
    _primary = int(s.get("id", -1))==0
    _distance = maxf(distance,0.0)
    _select()
    _turret.rotation.y = float(s.turn)
    _gun.rotation.x = float(s.lift)
    _slide.position.z = _recoil(s)
    _material.set_shader_parameter("to_hull",pose.affine_inverse())
    var speed: float = s.get("speed",0.0)
    var accel := clampf((speed-_previous_speed)/maxf(.008,dt),-10.,10.)
    _previous_speed = speed
    _material.set_shader_parameter("travel",Vector2(speed,accel))
    _condition(s)
    var wet := 1.0 if bool(s.get("wet",false)) else move_toward(_wet,0.0,dt*.084)
    if wet!=_wet:
        _wet = wet
        _material.set_shader_parameter("splash",wet)
    _gear.fade_contact(_distance,_wet)
    var posed := _gear.drive(s.belts,s.springs,s.get("faults",{}),dt)
    _damage(s,not posed)

func muzzle() -> Vector3:
    return _slide.global_transform * Vector3(0,0,-float(BARRELS[_model]))

