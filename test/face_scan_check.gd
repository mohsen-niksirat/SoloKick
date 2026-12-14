extends SceneTree
## Integration test. Use a disposable APPDATA and pass front and side fixture paths after --.

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var paths := OS.get_cmdline_user_args()
	if paths.size() < 2 or OS.get_environment("SOLOKICK_FACE_TEST") != "1":
		quit(2)
		return
	create_timer(100).timeout.connect(func(): quit(2))
	change_scene_to_file("res://ui/MainMenu.tscn")
	await scene_changed
	if DisplayServer.get_name() != "headless":
		for i in 4:
			await RenderingServer.frame_post_draw
	var menu: Variant = current_scene
	menu._face_scan_panel.visible = true
	menu._fs_front_path = paths[0]
	menu._fs_side_path = paths[1]
	menu._scan.progress.connect(func(message: String): print(message))
	await menu._on_generate_face_avatar()
	var player: Variant = menu._preview_player
	var model: Variant = player._head_attach.get_node_or_null("ScannedFace")
	if model == null:
		print(menu._fs_status_lbl.text)
		quit(1)
		return
	var id: String = model.get_meta("face_id")
	var profile: Variant = root.get_node("ProfileManager").get_active_profile()
	player.apply_appearance(profile.appearance)
	if paths.size() == 3 and DisplayServer.get_name() != "headless":
		menu._face_scan_panel.visible = false
		menu._user_rotated_preview = true
		menu._preview_turntable.rotation.y = PI
		for i in 6:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(paths[2])
	var valid: bool = profile.appearance.face_id == id and not root.get_node("NetworkManager").lobby_profile().appearance.has("face_id")
	menu._remove_scan()
	valid = valid and not FileAccess.file_exists("user://avatars/" + id + ".glb") and not player._head_attach.has_node("ScannedFace")
	print("Face generation, attachment and removal: ", valid)
	quit(0 if valid else 1)
