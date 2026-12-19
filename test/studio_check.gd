extends SceneTree
const Studio = preload("res://core/PlayerStudio.gd")
var failures := 0
func _initialize() -> void:
	run.call_deferred()

func check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		print("FAIL ",label)

func run() -> void:
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var pm: Variant = root.get_node("ProfileManager")
	var menu: Variant = load("res://ui/MainMenu.tscn").instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	menu.match_day.hide()
	menu.get_node("Margin").show()
	menu.customize_tab_btn.pressed.emit()
	menu._studio_equip()
	await process_frame
	check(menu._studio_active and menu._studio_close, "studio opens in close-up")
	var options: Array = menu.customize_box.find_children("*", "OptionButton", true, false)
	check(options.size() == 3, "page, hair and beard selectors")
	options[1].item_selected.emit(8)
	options[2].item_selected.emit(4)
	check(pm.get_active_profile().appearance.studio.hair == 8 and pm.get_active_profile().appearance.studio.beard == 4, "hair and beard handlers")
	options[0].item_selected.emit(1)
	await process_frame
	var shape: HSlider = menu.customize_box.find_children("*","HSlider",true,false)[0]
	shape.drag_started.emit()
	shape.value = 0.55
	shape.drag_ended.emit(true)
	check(is_equal_approx(pm.get_active_profile().appearance.studio.Jaw_Width, 0.55), "face slider")
	var dna: Dictionary = pm.get_active_profile().appearance.duplicate(true)
	dna.studio = Studio.normalize({"hair": 3, "beard": 2, "gear": 16})
	for key in Studio.FACE + Studio.BODY:
		dna.studio[key] = 0.35
	menu._save_appearance(dna)
	for page in ["Body", "Gear", "Kit", "Face"]:
		menu._studio_page = page
		menu._studio_redraw()
		await process_frame
		await process_frame
		check(menu._studio_close == (page == "Face"), "zoom " + page)
		if OS.has_environment("SK_STUDIO_CAPTURE"):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_environment("SK_STUDIO_CAPTURE")+page+".png")
	pm.load_profiles()
	check(pm.get_active_profile().appearance.studio == Studio.normalize(dna.studio), "save and reload")
	menu.queue_free()
	await process_frame
	change_scene_to_file("res://levels/MainMatch.tscn")
	await scene_changed
	var p: Variant = current_scene.human_player
	check(p._loaded_model_path == Studio.MODEL, "match model")
	var model: Node = p._model_root
	var body: MeshInstance3D = model.find_child("Player_Body",true,false)
	if body == null:
		print("FAIL missing body ",model.find_children("*","MeshInstance3D",true,false))
		quit(1)
		return
	var uniform := 0
	for surface in body.mesh.get_surface_count():
		var mat: Material = body.get_active_material(surface)
		if mat == p.kit_materials.get("atlas_jersey") or mat == p.kit_materials.shorts or mat == p.kit_materials.socks:
			uniform += 1
	check(uniform == 3, "separate jersey, shorts and socks")
	check(body.get_blend_shape_count()==18,"18 shapes")
	for i in body.get_blend_shape_count():
		check(is_equal_approx(body.get_blend_shape_value(i),0.35),String(body.mesh.get_blend_shape_name(i)))
	for prefix in ["Hair_03","Beard_02","Acc_05"]:
		check(model.find_child(prefix+"*",true,false).visible, prefix)
	for i in 11:
		dna.studio.hair = i
		dna.studio.beard = i % 9
		dna.studio.gear = 0
		p.apply_appearance(dna)
		for piece in model.find_children("Hair_*","MeshInstance3D",true,false):
			check(piece.visible == piece.name.begins_with("Hair_%02d_" % i),"hair selection")
		for piece in model.find_children("Beard_*","MeshInstance3D",true,false):
			check(piece.visible == piece.name.begins_with("Beard_%02d_" % (i%9)),"beard selection")
	dna.studio = Studio.normalize({"gear":63})
	p.apply_appearance(dna)
	for piece in model.find_children("Acc_*","MeshInstance3D",true,false):
		check(piece.visible,"gear")
	for i in body.get_blend_shape_count():
		check(is_zero_approx(body.get_blend_shape_value(i)),"reset")
	print("Studio failures ",failures)
	quit(int(failures>0))
