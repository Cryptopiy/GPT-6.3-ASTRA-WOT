extends RefCounted
## Minimal offline test double. All positions and materials are synthetic.
var rev := 0
var rise := Vector2.ZERO
var wall := -INF

func height(p: Vector2) -> float:
	return rise.dot(p)

func traction(_p: Vector2) -> float:
	return 1.0

func wet(_p: Vector2) -> bool:
	return false

func is_free(p: Vector2, r: float = 2.0) -> bool:
	return absf(p.x) + r < 600.0 and absf(p.y) + r < 600.0 and absf(p.y - wall) > r

func resolve(p: Vector2, r: float) -> Vector2:
	if absf(p.y - wall) < r:
		p.y = wall + signf(p.y - wall) * r
	return p.clamp(Vector2.ONE * (r - 600.0), Vector2.ONE * (600.0 - r))

func cast(a: Vector3, b: Vector3, _mode: int = 0) -> Dictionary:
	if (a.z > wall) != (b.z > wall):
		return {"p": a.lerp(b, (wall - a.z)/(b.z - a.z)), "n": Vector3.BACK * signf(a.z - wall), "kind": "stone", "id": 0}
	var u := a.y - height(Vector2(a.x, a.z))
	var v := b.y - height(Vector2(b.x, b.z))
	if v <= 0.0 and u > 0.0:
		return {"p": a.lerp(b, u / (u - v)), "n": Vector3(-rise.x, 1.0, -rise.y).normalized(), "kind": "soil", "id": -1}
	return {}

func impact(_hit: Dictionary, _power: float, _direction: Vector3) -> void:
	pass

func rush(_p: Vector2, _direction: Vector2, _speed: float, _heavy: bool) -> void:
	pass

func route(a: Vector2, b: Vector2, _avoid: PackedVector2Array = PackedVector2Array()) -> PackedVector2Array:
	return PackedVector2Array([a, b])
