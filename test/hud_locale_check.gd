extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var screen := SubViewport.new()
	screen.size = Vector2i(1600, 720)
	root.add_child(screen)
	var reference := []
	for locale in ["en", "fa", "ar", "he"]:
		TranslationServer.set_locale(locale)
		var touch: Variant = load("res://ui/TouchControls.tscn").instantiate()
		var hud: Variant = load("res://ui/MatchHUD.tscn").instantiate()
		screen.add_child(touch)
		screen.add_child(hud)
		await process_frame
		await process_frame
		var rects := []
		var event := InputEventScreenTouch.new()
		event.pressed = true
		event.position = screen.get_visible_rect().size * Vector2(0.18,0.75)
		touch._input(event)
		var ok: bool = touch.joystick_base.get_global_rect().get_center().distance_to(event.position) < 1.0 and touch._joystick_touch_index == 0
		for action in ["pass","shoot","tackle","cross"]:
			var rect: Rect2 = touch.get(action + "_btn").get_global_rect()
			rects.append(rect)
			event.index += 1
			event.position = rect.get_center()
			touch._input(event)
			ok = ok and screen.get_visible_rect().encloses(rect) and event.position.x > screen.get_visible_rect().size.x / 2 and touch.get("_" + action + "_touch_index") == event.index
		rects.append(hud._pause_btn.get_global_rect())
		rects.append(hud._tactic_btn.get_global_rect())
		if reference.is_empty():
			reference = rects
		if not ok or rects != reference:
			print("FAIL ",locale,rects)
			quit(1)
			return
		print("PASS ", locale, " HUD ",rects[1])
		touch.apply_layout({"button_scale":1.35,"fixed":true,"offsets":{"0":[0.93,0.7],"4":[0.14,0.74]}})
		for width in [1024,1280,1600,1920]:
			screen.size = Vector2i(width,720)
			await process_frame
			for control in touch.controls():
				if not screen.get_visible_rect().encloses(control.get_global_rect()):
					print("FAIL resized HUD ",locale," ",width)
					quit(1)
					return
		screen.size = Vector2i(1600,720)
		touch.queue_free()
		hud.queue_free()
		await process_frame
	quit(0)
