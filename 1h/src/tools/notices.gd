extends SceneTree
## Dump the exact notices supplied by the build of Godot used for export.
func _init():
	var dir:=ProjectSettings.globalize_path("res://../../outputs/IronVale-0.3.1")
	DirAccess.make_dir_recursive_absolute(dir)
	var fp:=FileAccess.open(dir+"/Godot-LICENSE.txt",FileAccess.WRITE)
	fp.store_string(Engine.get_license_text()+"\n\nThird-party components\n")
	for entry in Engine.get_copyright_info():
		fp.store_line("\n"+entry.name)
		for part in entry.parts:
			fp.store_line("Files: "+", ".join(part.files))
			for notice in part.copyright:fp.store_line("Copyright "+notice)
			fp.store_line("License: "+part.license)
	var legal:=Engine.get_license_info()
	for tag in legal:
		fp.store_line("\n\n"+tag+"\n"+legal[tag])
	print("License bytes ",fp.get_position())
	fp.close()
	quit()
