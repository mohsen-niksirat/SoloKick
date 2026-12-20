extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var editor: Variant = load("res://ui/HudEditor.gd").new()
	root.add_child(editor)
	await process_frame
	var size := root.get_visible_rect().size
	var targets := [Vector2(0.67,0.50),Vector2(0.25,0.64)]
	for i in [0,4]:
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		down.position = editor.preview.controls()[i].get_global_rect().get_center()
		editor._input(down)
		var move := InputEventMouseMotion.new()
		move.position = targets[0 if i==0 else 1]*size
		editor._input(move)
		down.pressed = false
		editor._input(down)
	editor.opacity.value = 0.6
	if editor.save.disabled or not editor.preview.fixed_stick:
		print("FAIL layout")
		quit(1)
		return
	editor.commit()
	await process_frame
	var touch: Variant = load("res://ui/TouchControls.tscn").instantiate()
	root.add_child(touch)
	await process_frame
	var ok: bool = touch.fixed_stick and is_equal_approx(touch.shoot_btn.modulate.a,0.6)
	for i in 2:
		var rect: Rect2 = touch.controls()[i*4].get_global_rect()
		ok = ok and rect.get_center().distance_to(targets[i]*size)<2
		var event := InputEventScreenTouch.new()
		event.pressed = true
		event.index = i
		event.position = rect.get_center()+Vector2(24,0)
		touch._input(event)
	ok = ok and touch._shoot_charging and touch._touch_move_dir.x>0
	touch.reset_input()
	ok = ok and touch.joystick_base.visible and not touch._shoot_charging
	ok = ok and ProjectSettings.get_setting("display/window/handheld/orientation")==DisplayServer.SCREEN_SENSOR_LANDSCAPE
	print("HUD editor + dual touch + orientation ",ok)
	quit(0 if ok else 1)
