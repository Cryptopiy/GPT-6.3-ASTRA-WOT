extends RefCounted

const Contact = preload("res://garage/contact.gdshader")

# Contact geometry is measured at the centre of the shoe hinge, in the local Z,Y plane.
const SHOES := 81
const PITCH := 0.16643
const WIDTH := 1.265
const HUB_Y := 0.875
const END_Z := 2.819
const ARC := 0.292
const DRIVE_RADIUS := PITCH * 11.0 / TAU
const DATUM := 0.048
const INSET := 0.023
const LEFT := Basis(Vector3.UP, PI)
const HIDE := Basis(Vector3(0.001,0,0),Vector3(0,0.001,0),Vector3(0,0,0.001))

var _count := 5
var _radius := 0.453
var _axle := 0.524
var _z_step := 1.05
var _parts: Array[MultiMeshInstance3D] = []
var _grids: Array[MultiMesh] = []
var _paths: Array[PackedVector2Array] = [PackedVector2Array(),PackedVector2Array()]
var _tangents: Array[PackedVector2Array] = [PackedVector2Array(),PackedVector2Array()]
var _arcs: Array[PackedVector3Array] = [PackedVector3Array(),PackedVector3Array()]
var _anchor := [0.0,0.0]
var _link_poses: Array[Transform3D] = []
var _hub_poses: Array[Transform3D] = []
var _distances: Array[PackedFloat32Array] = [PackedFloat32Array(),PackedFloat32Array()]
var _spring_cache := PackedFloat32Array()
var _failure := [false,false]
var _last_distance := [INF,INF]
var _lock := [0.0,0.0]
var _force := true
var _relock := false
var _level := -1
var _timer := 0.0
var _footprint: MeshInstance3D
var _shadow: ShaderMaterial
var _heights := PackedVector2Array()
var _strength := -1.0

func mount(parent: Node3D, heavy: bool, material: ShaderMaterial) -> void:
    if heavy:
        _count = 6
        _radius = 0.389
    _axle = _radius + DATUM + INSET
    _z_step = 4.2 / float(_count - 1)
    _spring_cache.resize(_count * 2)
    _link_poses.resize(SHOES*2)
    _hub_poses.resize(_count*2+4)
    _heights.resize(6)
    _shadow = ShaderMaterial.new()
    _shadow.shader = Contact
    _shadow.set_shader_parameter("axles",_count)
    var carpet := PlaneMesh.new()
    carpet.size = Vector2(4.46,7.14)
    carpet.subdivide_width = 3
    carpet.subdivide_depth = 19
    _footprint = MeshInstance3D.new()
    _footprint.name = "GroundContact"
    _footprint.mesh = carpet
    _footprint.material_override = _shadow
    _footprint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _footprint.custom_aabb = AABB(Vector3(-2.3,-.52,-3.6),Vector3(4.6,1.04,7.2))
    parent.add_child(_footprint)
    var sizes := [_count*2, 2, 2, SHOES*2, _count*2]
    for i in range(sizes.size()):
        var mm := MultiMesh.new()
        mm.transform_format = MultiMesh.TRANSFORM_3D
        mm.instance_count = sizes[i]
        mm.custom_aabb = AABB(Vector3(-1.88,-0.35,-3.27), Vector3(3.76,1.82,7.06))
        var node := MultiMeshInstance3D.new()
        node.name = ["RoadWheels","Idlers","DriveSprockets","CrawlerShoes","TrailingArms"][i]
        node.multimesh = mm
        node.material_override = material
        parent.add_child(node)
        _parts.append(node)
        _grids.append(mm)

# A hidden interval can contain a complete repair, motion and another break.
# Resample the belt on return, but keep the normal lock during a continuous break.
func resume(fresh: bool=false) -> void:
    _relock = true
    _force = true
    if fresh:
        _strength = -1.0
        _failure.fill(false)
        _lock.fill(0.0)
        _spring_cache.fill(0.0)

func level(bank: Dictionary, lod: int, _quality: int) -> void:
    if _level==2 and lod<2:
        resume()
    _level = lod
    for i in range(_grids.size()):
        _parts[i].visible = lod < 2
        if lod < 2:
            _grids[i].mesh = bank[10*lod + 4 + i]
        # Wheels and shoes share a low-cost external silhouette in the shadow pass.
        _parts[i].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _force = true

func _place_contact() -> void:
    for i in range(_count):
        _heights[i] = Vector2(_spring_cache[i],_spring_cache[i+_count])
    _shadow.set_shader_parameter("support",_heights)

func fade_contact(distance: float, wet: float) -> void:
    var strength := (1.0-smoothstep(25.0,45.0,distance)) * (1.0-.47*wet)
    if absf(_strength-strength)>.006 or (strength==0.0 and _strength>0.0):
        _strength = strength
        _footprint.visible = strength>.005
        if _footprint.visible:
            _shadow.set_shader_parameter("density",strength)

func _angle(a: Vector3, b: Vector3) -> float:
    var dz := b.x-a.x
    var dy := b.y-a.y
    return atan2(dy,dz) - asin(clampf((b.z-a.z)/sqrt(dz*dz+dy*dy),-.999,.999))

func _path(side: int, broken: bool) -> void:
    var route := PackedVector2Array()
    var tangents := PackedVector2Array()
    var arcs := PackedVector3Array()
    var points: Array[Vector3] = [Vector3(-END_Z,HUB_Y,ARC)]
    # A wheel lifted by its spring can leave the lower run. Keep the exterior tangents.
    for i in range(_count+1):
        var p := Vector3(END_Z,HUB_Y,ARC)
        if i < _count:
            p = Vector3(-2.1+_z_step*i,_axle+_spring_cache[i+side*_count],_radius+INSET)
        elif broken:
            p = Vector3(3.49,DATUM+.014,.014)
        while points.size() >= 2 and _angle(points[-2],points[-1]) >= _angle(points[-1],p)-.0001:
            points.pop_back()
        points.append(p)
    var start := -PI
    for i in range(points.size()):
        var center := points[i]
        if i==points.size()-1 and broken:
            route.append(Vector2(3.48,DATUM))
            route.append(Vector2(3.38,.615))
            route.append(Vector2(3.282,.858))
            route.append(Vector2(3.14,1.061))
            route.append(Vector2(2.928,1.147))
            route.append(Vector2(END_Z,HUB_Y+ARC))
            break
        var end := _angle(center,points[i+1]) if i<points.size()-1 else PI
        var segments := maxi(1,ceili((end-start)/.134))
        for k in range(segments+1):
            var t := lerpf(start,end,float(k)/segments)
            route.append(Vector2(center.x+center.z*sin(t),center.y-center.z*cos(t)))
            tangents.append(Vector2(cos(t),sin(t)))
            arcs.append(center if k>0 else Vector3.ZERO)
        start = end
    # Short free spans droop between the return rollers.
    var rollers := [END_Z,1.68,.84,0.,-.84,-1.68,-END_Z] if _count==6 else [END_Z,1.575,.525,-.525,-1.575,-END_Z]
    var drive_end := route.size()-1
    for i in range(rollers.size()-1):
        var z0: float = rollers[i]
        var z1: float = rollers[i+1]
        var h0 := HUB_Y+ARC if i==0 else 1.176
        var h1 := HUB_Y+ARC if i==rollers.size()-2 else 1.176
        var slack := .028 if broken else .012
        for k in range(1,5):
            var t := k*.25
            route.append(Vector2(lerpf(z0,z1,t),lerpf(h0,h1,t)-4.0*t*(1.0-t)*slack))
    var lengths := PackedFloat32Array()
    lengths.resize(route.size())
    arcs.resize(route.size())
    for i in range(1,route.size()):
        var length := route[i].distance_to(route[i-1])
        if arcs[i].z>0.0:
            length = arcs[i].z * absf(tangents[i-1].angle_to(tangents[i]))
        lengths[i] = lengths[i-1] + length
    for i in range(tangents.size(),route.size()-1):
        var before := (route[i]-route[i-1]).normalized()
        var after := (route[i+1]-route[i]).normalized()
        tangents.append((before+after).normalized())
    tangents.append(tangents[0])
    _paths[side] = route
    _tangents[side] = tangents
    _arcs[side] = arcs
    _distances[side] = lengths
    # Centre the pin gap on the drive tooth even as the lower run length changes.
    _anchor[side] = SHOES * lengths[drive_end] / lengths[-1] - .45

func _chain(side: int, advance: float, broken: bool, upload: bool) -> void:
    var path := _paths[side]
    var tangents := _tangents[side]
    var arcs := _arcs[side]
    var lengths := _distances[side]
    var step := lengths[-1] / float(SHOES)
    var phase := advance/PITCH + float(_anchor[side])
    var turn := floori(phase)
    var shift := phase - float(turn)
    var slot := posmod(-turn,SHOES)
    var sign_x := -1.0 if side == 0 else 1.0
    var s := 1
    var chain := _grids[3]
    for j in range(SHOES):
        var at := (float(j)+shift) * step
        while s<path.size()-1 and lengths[s] < at:
            s += 1
        var frac := (at-lengths[s-1]) / maxf(.000001,lengths[s]-lengths[s-1])
        var point := path[s-1].lerp(path[s],frac)
        var tangent := tangents[s-1].lerp(tangents[s],frac).normalized()
        var arc := arcs[s]
        if arc.z>0.0:
            point = Vector2(arc.x+arc.z*tangent.y,arc.y-arc.z*tangent.x)
        var orient := Basis(Vector3.RIGHT,Vector3(0,tangent.x,-tangent.y),Vector3(0,tangent.y,tangent.x))
        var off := WIDTH
        if broken:
            if point.x > 3.31 and point.y>.080 and point.y<.59:
                orient = HIDE
            off += .158*smoothstep(2.135,3.442,point.x)
        var link_index := slot+side*SHOES
        var link_pose := Transform3D(orient,Vector3(sign_x*off,point.y,point.x))
        _link_poses[link_index] = link_pose
        if upload:
            chain.set_instance_transform(link_index,link_pose)
        slot += 1
        if slot==SHOES:
            slot = 0

func _update_springs(side: int, springs: PackedFloat32Array, tolerance: float) -> bool:
    var changed := false
    for i in range(_count):
        var k := i+side*_count
        var spring := clampf(springs[k],-.22,.22) if k<springs.size() else 0.0
        if absf(spring-_spring_cache[k]) > tolerance:
            _spring_cache[k] = spring
            changed = true
    return changed

# Use the same kinematics for rendering and for an impact on a hidden side.
func _pose_side(side: int, travel: float, broken: bool, dirty: bool, upload: bool) -> void:
    var x := -WIDTH if side == 0 else WIDTH
    var sign_x := -1.0 if side == 0 else 1.0
    var facing := LEFT if side == 0 else Basis.IDENTITY
    for i in range(_count):
        var k := i+side*_count
        var y := _axle+_spring_cache[k]
        var z := -2.1+_z_step*i
        var spin := Basis(Vector3.RIGHT,-travel/_radius+.363*i)*facing
        var wheel_pose := Transform3D(spin,Vector3(x,y,z))
        _hub_poses[k] = wheel_pose
        if upload:
            _grids[0].set_instance_transform(k,wheel_pose)
        if dirty and upload:
            var link := Vector3(0.0,y-.696,.226)
            var arm := Basis(Vector3.RIGHT,link.normalized().cross(Vector3.RIGHT),link)
            _grids[4].set_instance_transform(k,Transform3D(arm,Vector3(1.021*sign_x,.696,z-.226)))
    var front_spin := Basis(Vector3.RIGHT,-travel/ARC)*facing
    var rear_spin := Basis(Vector3.RIGHT,-travel/DRIVE_RADIUS)*facing
    var guide := Transform3D(front_spin,Vector3(x,HUB_Y,-END_Z))
    var sprocket := Transform3D(rear_spin,Vector3(x,HUB_Y,END_Z))
    _hub_poses[2*_count+side] = guide
    _hub_poses[2*_count+2+side] = sprocket
    if upload:
        _grids[1].set_instance_transform(side,guide)
        _grids[2].set_instance_transform(side,sprocket)
    if dirty:
        _path(side,broken)
    _chain(side,travel,broken,upload)

# False means a new impact cannot use the cached poses for this sample.
func drive(belts: Vector2, springs: PackedFloat32Array, faults: Dictionary, dt: float) -> bool:
    if _level >= 2:
        return false
    _timer -= dt
    if not _force and _level == 1 and _timer > 0.0:
        return false
    _timer = .032
    var reposition := _force
    var travel_tolerance := .00035 if _level==0 else .0013
    for side in range(2):
        var broken := faults.has("left" if side == 0 else "right")
        var dirty := _update_springs(side,springs,travel_tolerance)
        dirty = dirty or _force or _failure[side]!=broken
        if broken and (_relock or not _failure[side]):
            _lock[side] = belts[side]
        _failure[side] = broken
        var travel: float = _lock[side] if broken else belts[side]
        if not dirty and absf(_last_distance[side]-travel)<.0001:
            continue
        _last_distance[side] = travel
        _pose_side(side,travel,broken,dirty,true)
        reposition = reposition or dirty
    if reposition:
        _place_contact()
    _force = false
    _relock = false
    return true

# Transform a simulation scar into the individual wheel or shoe's frame once.
# A steel skirt or fender remains in hull space, even if it covers a wheel.
func locate_scar(p: Vector3, n: Vector3, sample: Dictionary={}) -> Dictionary:
    if absf(p.x)<.953 or p.y>1.206 or absf(p.z)>3.23:
        return {}
    if _count==6 and p.y>.85 and absf(p.z)<2.739 and absf(n.x)>.51:
        return {}
    var side := 0 if p.x<0.0 else 1
    if not sample.is_empty():
        # This runs only for a newly seen mark. No MultiMesh or contact upload.
        var broken: bool = sample.get("faults",{}).has("left" if side==0 else "right")
        _update_springs(side,sample.springs,.00035)
        _pose_side(side,sample.belts[side],broken,true,false)
        _force = true
    var width := .328 if _count==6 else .30
    var best := .145*.145
    var id := -1
    var anchor := Transform3D.IDENTITY
    for j in range(side*SHOES,(side+1)*SHOES):
        var link := _link_poses[j]
        if absf(link.origin.z-p.z)>.26 or absf(link.origin.y-p.y)>.26 or link.basis.x.x<.95:
            continue
        var off := (link.inverse()*p).abs() - Vector3(width,.045,.084)
        var squared := off.max(Vector3.ZERO).length_squared()
        if squared<best:
            best = squared
            anchor = link
            id = 7*256+j
    for j in range(_count+2):
        var ix := side*_count+j if j<_count else 2*_count+2*(j-_count)+side
        var wheel := _hub_poses[ix]
        var off := wheel.inverse()*p
        var radius := _radius if j<_count else ARC-INSET
        var radial := maxf(0.0,Vector2(off.y,off.z).length()-radius)
        var axial := maxf(0.0,absf(off.x)-.209)
        var squared := radial*radial + axial*axial
        if squared<best:
            best = squared
            anchor = wheel
            id = 4*256+ix if j<_count else (5+j-_count)*256+side
    if id<0:
        return {}
    var q := anchor.inverse()*p
    var normal := anchor.basis.transposed()*n
    return {"p":q,"n":normal,"id":id}

