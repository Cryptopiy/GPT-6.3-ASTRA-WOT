extends RefCounted

enum { HOUSE, BARN, SHED, CHURCH, SILO, MILL, LOGS, WALL, STONE, BEAM,
	FENCE, POLE, OAK, FIR, POPLAR, APPLE, HAZEL, HAY, BOX, BLOCK, CHIMNEY, CART, DRUM }

var id: int
var kind: int
var p: Vector2
var y: float
var size: Vector2
var h: float
var yaw: float
var style: int
var aux: int
var u: Vector2
var v: Vector2
var bounds: Vector2
var solid: bool
var fragile: bool
var crown: float
var down: bool = false
var fatigue: float = 0.
var stamp: int = 0
var dirty: bool = false
var glass: Dictionary = {}

func _init(index: int, data: PackedFloat32Array) -> void:
	id=index
	var i := index*10
	kind=int(data[i])
	p=Vector2(data[i+1],data[i+2])
	y=data[i+3]
	size=Vector2(data[i+4],data[i+5])
	h=data[i+6]
	yaw=data[i+7]
	style=int(data[i+8])
	aux=int(data[i+9])
	u=Vector2(cos(yaw),-sin(yaw))
	v=Vector2(-u.y,u.x)
	bounds=u.abs()*size.x+v.abs()*size.y
	solid=(kind<BEAM and kind!=SHED) or (kind==BEAM and aux==0) or kind==BLOCK or kind==CHIMNEY
	fragile=kind==SHED or (kind>=FENCE and kind<=BOX) or kind==CART or kind==DRUM
	if kind>=OAK and kind<=APPLE:
		crown=h*(.17 if kind in [FIR,POPLAR] else .315)

func distance_squared(at: Vector2) -> float:
	var d := at-p
	var dx := maxf(0.,absf(d.dot(u))-size.x)
	var dz := maxf(0.,absf(d.dot(v))-size.y)
	return dx*dx+dz*dz

## Pane coordinates match the facade module used by the mesh baker.
func pane(at: Vector3) -> int:
	if kind!=HOUSE and kind!=MILL:
		return -1
	var diff := Vector2(at.x,at.z)-p
	var a := diff.dot(u)
	var b := diff.dot(v)
	var gable := absf(a)/size.x>absf(b)/size.y
	var half := size.y if gable else size.x
	var face := (2 if a>0 else 3) if gable else (0 if b>0 else 1)
	var count := maxi(roundi(half*2./3.35),2)
	var pitch := 2.*half/count
	var along := (b if gable else a)+half
	var col := floori(along/pitch)
	var level := roundi((at.y-y-1.79)/3.)
	var stories := (2 if h>8.65 else 1) if kind==HOUSE else maxi(2,floori((h-2.)/3.))
	if col<0 or col>=count or level<0 or level>=stories:
		return -1
	if face==0 and level==0 and col==count>>1:
		return -1
	if absf(along-(col+.5)*pitch)>.64 or absf(at.y-y-1.79-level*3)>.79:
		return -1
	return face*10000+level*100+col
