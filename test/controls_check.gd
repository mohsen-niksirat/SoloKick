extends SceneTree
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok

func run() -> void:
	change_scene_to_file("res://ui/MainMenu.tscn")
	await scene_changed
	await process_frame
	var menu: Variant = current_scene
	menu._on_play_pressed()
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not menu._match_setup_panel.visible,"back closes setup")
	menu._last_back_ms = -500
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(menu._exit_prompt.visible,"home asks before exit")
	menu._exit_prompt.hide()
	change_scene_to_file("res://levels/MainMatch.tscn")
	await scene_changed
	await process_frame
	var game: Variant = current_scene
	var hud: Variant = game.match_hud
	hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	hud._handle_back()
	check(paused and hud._pause_panel.visible,"duplicate back pauses once")
	hud._pause_main_box.hide()
	hud._pause_settings_box.show()
	hud._last_back_ms = -500
	hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(paused and hud._pause_main_box.visible,"back from settings")
	hud._last_back_ms = -500
	hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not paused,"back resumes match")
	var controls: Variant = game.touch_controls
	game.ball.owner_player = game.human_player
	controls._last_aim_dir = Vector3.BACK
	controls._shoot_charging = true
	controls._shoot_charge = 0.8
	controls._update_guide(0.016)
	check(controls._route.z>5,"backwards shot guide")
	await process_frame
	current_scene.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)
