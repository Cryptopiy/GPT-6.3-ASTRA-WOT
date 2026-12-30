extends SceneTree
func _initialize()->void:
	var file:=FileAccess.open("res://lab/THIRD-PARTY.txt",FileAccess.WRITE)
	if not file:
		quit(1)
		return
	file.store_line("GODOT ENGINE  •  "+Engine.get_version_info().string+"\nhttps://godotengine.org/license/\n")
	file.store_line(Engine.get_license_text())
	file.store_line("\nThird-party notices for the Godot engine\n")
	for info in Engine.get_copyright_info():
		file.store_line(info.name)
		for p in info.parts:
			file.store_line("   "+"\n   ".join(p.copyright))
			file.store_line("   "+p.license)
		file.store_line("")
	var data:=Engine.get_license_info()
	for k in data:
		file.store_line(k+"\n"+data[k]+"\n")
	file.close()
	print("NOTICES ",data.size())
	quit()
