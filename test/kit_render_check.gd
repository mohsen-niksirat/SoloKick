extends SceneTree

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var pm: Variant = root.get_node("ProfileManager")
	pm.custom_kit = pm._normalize_custom_kit({"enabled": true, "pattern": "chevron", "crest": "shield", "sponsor": "apex", "collar": "polo"})
	if "--atlas" in OS.get_cmdline_user_args():
		pm.get_active_profile().appearance.custom_model_id = "res://assets/models/skins/atlas_fc.glb"
	change_scene_to_file("res://ui/MainMenu.tscn")
	await scene_changed
	var menu: Variant = current_scene
	menu._active_right_tab = 1
	menu._refresh_ui()
	menu._user_rotated_preview = true
	for i in 8:
		await RenderingServer.frame_post_draw
	var texture: Texture2D = menu._preview_materials.jersey.get_shader_parameter("atlas")
	var img := texture.get_image()
	if img == null or img.get_size() != Vector2i(512,512):
		quit(1)
		return
	var base := img.get_pixel(30,200)
	var accent := img.get_pixel(128,110)
	var matches := base.b > base.r and accent.r > 0.8
	print("Kit preview ", base, " ", accent)
	if "--capture" in OS.get_cmdline_user_args():
		root.get_texture().get_image().save_png(OS.get_environment("TEMP").path_join("solokick-kit.png"))
		menu._preview_turntable.rotation.y = 0
		for i in 4:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("TEMP").path_join("solokick-back.png"))
	quit(0 if matches else 1)
