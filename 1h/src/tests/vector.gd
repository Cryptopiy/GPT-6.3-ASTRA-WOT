extends SceneTree
## Snapshot vector draw commands even when DisplayServer is headless.
var world
var snap
const SCRIPTS:="""
var commands:Array=[]
func _v(c):return c.to_html()
func _xy(pos):return [pos.x,pos.y]
func _points(pts):
	var l:=[]
	for p in pts:l.append_array([p.x,p.y])
	return l
func emit_transform(pos,rot,sc):commands.append(["transform",pos.x,pos.y,rot,sc.x,sc.y])
func emit_rect(box,c,filled=true,width=1.,_aa=false):
	commands.append(["rect",box.position.x,box.position.y,box.size.x,box.size.y,_v(c),width if not filled else 0])
func emit_line(a,b,c,width=1.,_aa=false):
	commands.append(["line",_points([a,b]),_v(c),width])
func emit_polygon(q,c,_tex=null):
	var k:=0
	for i in c.size():
		if c[0]!=c[i]:
			k=i
			break
	commands.append(["gradient",_points(q),_v(c[0]),_v(c[k]),k])
func emit_string_outline(_f,_p,_s,_alignment,_wid,_sz,_out,_c):
	pass
func emit_string(f,p,s,_alignment,_wid,sz,c):
	var l=f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz)
	commands.append(["text",p.x,p.y,s,sz,_v(c),0 if f==face else (2 if f==digits else 1),l.x])
func emit_colored_polygon(q,c):commands.append(["fill",_points(q),_v(c)])
func emit_polyline(q,c,width=1.,_aa=false):commands.append(["line",_points(q),_v(c),width])
func emit_arc(p,r,a,b,count,c,width=1.,_aa=false):
	var q:=[]
	for i in count+1:q.append(p+Vector2.RIGHT.rotated(lerpf(a,b,float(i)/count))*r)
	commands.append(["line",_points(q),_v(c),width])
func emit_circle(p,r,c):commands.append(["round",p.x,p.y,r,_v(c)])
func emit_texture_rect_region(_tex,area,src,_color):
	commands.append(["crop",area.position.x,area.position.y,area.size.x,src.position.x,src.position.y,src.size.x])
func emit_texture_rect(_tex,area,_tiled,_color):
	if _tex is GradientTexture2D:return
	commands.append(["map",area.position.x,area.position.y,area.size.x])
"""
func _initialize()->void:call_deferred("run")
func save_frame(tag:String)->void:
	snap.commands.clear()
	snap._draw()
	var fh:=FileAccess.open("res://../frame_"+tag+".json",FileAccess.WRITE)
	if not fh:
		printerr("Cannot write snapshot")
		return
	fh.store_string(JSON.stringify(snap.commands))
	fh.close()
	print(tag,": ",snap.commands.size())
func run()->void:
	if "--iv-check" not in OS.get_cmdline_user_args():
		quit(1)
		return
	var input:=FileAccess.get_file_as_string("res://view/interface.gd")
	for method in ["rect","line","polygon","string","colored_polygon","polyline","arc","circle","texture_rect"]:
		input=input.replace("draw_"+method,"emit_"+method)
	input=input.replace("draw_set_transform","emit_transform")
	var record:=GDScript.new()
	record.source_code=input+"\n"+SCRIPTS
	if record.reload()!=OK:
		quit(1)
		return
	root.content_scale_size=Vector2i(1440,810)
	root.size=Vector2i(1440,810)
	world=load("res://battle.tscn").instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	world.set_process(false)
	snap=record.new()
	snap.manager=world
	root.add_child(snap)
	snap.visible=false
	snap.size=Vector2(1440,810)
	await process_frame
	save_frame("menu")
	world.choose("inspect")
	world.choose("part_6")
	save_frame("workshop")
	world.choose("side")
	world.choose("part_2")
	save_frame("crewlayout")
	world.back()
	world.choose("settings")
	save_frame("settings")
	world.back()
	world.choose("help")
	save_frame("keys")
	world.back()
	world.start_mode(0)
	for n in 20:world._physics_process(1./60)
	save_frame("drive")
	world.status_panel=true
	save_frame("mechanic")
	world.profile_view=true
	save_frame("profile")
	world.profile_view=false
	world.active.player.drive.turret=1.483
	save_frame("turn")
	world.active.player.drive.turret=0.
	world.status_panel=false
	world.sight.scope(1,world.active)
	for n in 12:world._physics_process(1./60)
	save_frame("scope")
	world.override_input={"fire":true}
	for j in 72:world._physics_process(1./60)
	world.override_input={}
	save_frame("report")
	world.active.player.gear.incapacitate(0)
	world.active.player.gear.fail(4)
	world.active.player.gear.start_fire(1,Vector3.ZERO)
	world.status_panel=true
	world._physics_process(1./60)
	save_frame("emergency")
	world.profile_view=true
	save_frame("service")
	world.profile_view=false
	world.status_panel=false
	world.show_map=true
	save_frame("map")
	world.active.mark_route(Vector2(283,-20),true)
	save_frame("journey")
	world.map_zoom=1
	world.map_focus=Vector2(167.,-116.)
	snap.cursor=Vector2(668.,375.)
	save_frame("enlarged")
	world.show_map=false
	save_frame("bearing")
	world.pause_battle()
	save_frame("pause")
	world.choose("inspect")
	save_frame("atlasfire")
	world.back()
	world.start_mode(2)
	save_frame("range")
	world.district=4
	world.start_mode(3)
	world.show_map=true
	save_frame("column")
	world.show_map=false
	world.pause_battle()
	world.choose("home")
	save_frame("trip")
	world.start_mode(3,1)
	world.active.player.gear.leave(1)
	world._physics_process(1./60.)
	save_frame("reserve")
	world.district=0
	world.start_mode(0)
	for i in 9000:
		world._physics_process(1./60.)
		if world.page==3:break
	if world.page==1:world.pause_battle()
	world.choose("inspect")
	if world.hit_index<0:world.browse_hits(1)
	save_frame("analysis")
	world.choose("side")
	save_frame("plating")
	quit()
