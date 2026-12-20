extends SceneTree
## Integration test. Use a disposable APPDATA and pass front and side fixture paths after --.

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var paths := OS.get_cmdline_user_args()
	if paths.is_empty() or not "sk29-" in OS.get_user_data_dir() or OS.get_environment("SOLOKICK_FACE_TEST") != "1":
		quit(2)
		return
	create_timer(300).timeout.connect(func(): quit(2))
	change_scene_to_file("res://ui/MainMenu.tscn")
	await scene_changed
	if DisplayServer.get_name() != "headless":
		for i in 4:
			await RenderingServer.frame_post_draw
	var menu: Variant = current_scene
	menu.match_day.hide()
	menu.get_node("Margin").show()
	menu.customize_tab_btn.pressed.emit()
	menu._studio_equip()
	await process_frame
	var pm: Variant = root.get_node("ProfileManager")
	var original: Dictionary = pm.get_active_profile().appearance.duplicate(true)
	if OS.has_environment("SK_FIXTURE_DIR"):
		for side in [0, 35]:
			menu._preview_turntable.rotation.y = PI + deg_to_rad(float(side))
			for i in 4:
				await RenderingServer.frame_post_draw
			menu.preview_stage.get_viewport().get_texture().get_image().save_png(OS.get_environment("SK_FIXTURE_DIR")+"/view"+str(side)+".png")
		menu._preview_turntable.rotation.y = PI
	menu._face_scan_panel.visible = true
	menu._fs_front_path = paths[0]
	if paths.size() == 1:
		menu._use_front_photo()
	else:
		menu._fs_side_path = paths[1]
		menu._scan.progress.connect(func(message: String): print(message))
		await menu._on_generate_face_avatar()
	var data: Dictionary = pm.get_active_profile().appearance
	if not data.has("face_id"):
		print("FAIL ",menu._fs_status_lbl.text)
		quit(1)
		return
	var id: String = data.face_id
	var path := "user://avatars/" + id + (".jpg" if paths.size()==1 else ".glb")
	var valid: bool = FileAccess.file_exists(path) and menu._studio_page == "Photo"
	var lobby: Dictionary = root.get_node("NetworkManager").lobby_profile().appearance
	for key in ["face_id","face_fit","pre_scan_studio"]:
		valid = valid and not lobby.has(key)
	if paths.size() > 1:
		valid = valid and data.studio.has("Jaw_Width")
	if OS.has_environment("SK_FIXTURE_DIR") and paths.size() == 1:
		data.face_fit = preload("res://core/FaceScan.gd").from_eyes(Vector2(179,270),Vector2(228,270),Vector2(379,560))
	menu._fit_value(0.73,"strength",data.duplicate(true))
	pm.load_profiles()
	data = pm.get_active_profile().appearance
	valid = valid and is_equal_approx(data.face_fit.strength,0.73)
	var player: Variant = menu._preview_player
	player.apply_appearance(data)
	var body: MeshInstance3D = player._model_root.find_child("Player_Body",true,false)
	var skin := body.get_active_material(0) as ShaderMaterial
	valid = valid and skin != null and skin.get_meta("portrait_id","") == id and skin.get_shader_parameter("portrait") != null
	if OS.has_environment("SK_CAPTURE_FACE"):
		for i in 5:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("SK_CAPTURE_FACE"))
	menu._remove_scan()
	valid = valid and not FileAccess.file_exists(path) and body.get_active_material(0) is StandardMaterial3D
	valid = valid and not pm.get_active_profile().appearance.has("face_id")
	print("Scan, Studio projection, privacy, reload and removal ", valid)
	quit(0 if valid else 1)
