extends "res://audio/lab/release.gd"
## Same measurements as release.gd, with the actual game input handler.
## This exercises the Escape dispatch without sending keys to the desktop.
var delivered_esc:=0

func _manual()->void:
	_check(app.screen==Mode.SORTIE and app.focused and not app.planning,"Esc in active sortie")
	var event:=InputEventKey.new()
	event.physical_keycode=KEY_ESCAPE
	event.pressed=true
	app._input(event)
	event.echo=true
	app._input(event)
	event.echo=false
	event.pressed=false
	app._input(event)
	_check(app.screen==Mode.BREAK and app.previous==Mode.BREAK and not app.planning,"Esc remains paused on repeat and release")
	delivered_esc+=1
	print("ESC_INPUT ",delivered_esc," ",trial)
