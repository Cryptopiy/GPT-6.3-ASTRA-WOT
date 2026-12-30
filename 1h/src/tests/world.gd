extends SceneTree
const Unit=preload("res://sim/unit.gd")
const Field=preload("res://sim/field.gd")
func _init():
	var map=Field.new()
	var p=Unit.new(0,0,Vector2.ZERO,0.)
	p.gear.tick(.05,p.drive,false,false,false)
	p.travel(.0166,map,[p],1.,0.,false)
	var counts:={}
	for i in map.props.all:counts[i.kind]=counts.get(i.kind,0)+1
	print("Game world ",counts, " / elevation ",p.position)
	quit()
