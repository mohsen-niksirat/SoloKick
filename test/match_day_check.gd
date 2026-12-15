extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	change_scene_to_file("res://ui/MainMenu.tscn")
	await scene_changed
	create_timer(30.0).timeout.connect(func(): quit(2))
	var menu: Variant = current_scene
	var home: Variant = menu.match_day
	if home.formation == null:
		quit(1)
		return
	var gm: Variant = root.get_node("GameManager")
	gm.team_size = 7
	home.formation.pressed.emit()
	home.mode.pressed.emit()
	if gm.team_size != 11 or gm.team_mentality != 2:
		quit(1)
		return
	for frame in 8:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("TEMP") + "/SoloKick250/home.png")
	home._open_club()
	if not menu.get_node("Margin").visible:
		quit(1)
		return
	menu._show_home()
	menu._on_play_pressed()
	if not menu._match_setup_panel.visible:
		quit(1)
		return
	print("PASS home, tactics, format, squad and match setup")
	quit()
