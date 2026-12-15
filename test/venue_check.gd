extends SceneTree
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, message: String) -> void:
	if not value:
		print("FAIL ",message)
		failed = true

func run() -> void:
	create_timer(180).timeout.connect(func(): quit(2))
	change_scene_to_file("res://ui/MainMenu.tscn")
	await scene_changed
	var menu: Variant = current_scene
	var gm: Variant = root.get_node("GameManager")
	menu._on_play_pressed()
	for i in 9:
		gm.selected_stadium = i % 3
		gm.team_size = [5,7,11][i%3] if i < 3 else [11,5,7,7,11,5][i-3]
		gm.stadium_time_mode = (i + floori(i/3.0))%3
		gm.weather_mode = (i+2*floori(i/3.0))%3
		menu._refresh_match_setup_ui()
		var pitch: Variant = menu._ms_pitch
		check(pitch != null and pitch.preview, "preview scene")
		check(pitch._pitch_w == gm.get_pitch_width() and pitch._pitch_l == gm.get_pitch_length(),"format")
		check(pitch.has_node("RainParticles") == (gm.weather_mode==1),"rain")
		check(pitch.has_node("SnowParticles") == (gm.weather_mode==2),"snow")
		check(pitch.has_node("FootballCourtShell") == (gm.selected_stadium==1),"court")
		check(pitch.has_node("VenueTrim/Architecture") and not pitch.has_node("GoalBlue/GoalTrigger"),"trim and isolation")
		check(menu._ms_view.get_child_count()==2,"stale nodes")
		if i in [3,6]:
			menu._match_setup_panel.find_child("ViewAngle",true,false).pressed.emit()
		check(menu._ms_angle == floori(i/3.0),"camera selector")
		await process_frame
		await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_environment("TEMP")+"/SoloKick250/venue%d.png"%i)
	menu._ms_format_btn.pressed.emit()
	check(menu._ms_pitch._pitch_l == gm.get_pitch_length(),"format control")
	menu._ms_stadium_btn.pressed.emit()
	menu._ms_wx_btn.pressed.emit()
	menu._ms_time_btn.pressed.emit()
	var expected: Array = [gm.team_size,gm.selected_stadium,gm.weather_mode,gm.stadium_time_mode]
	var rendered: Variant = menu._ms_pitch
	var surface: Variant = rendered.get_node("PitchGround/PBRTurf").material_override
	check(surface.get_shader_parameter("surface") == gm.selected_stadium,"preview surface")
	check(surface.get_shader_parameter("weather") == gm.weather_mode,"preview weather")
	var sun: Variant = rendered.get_node("SunLight").light_color
	menu._close_top_modal()
	check(menu._ms_pitch == null and not menu._ms_shade.visible,"release")
	change_scene_to_file("res://levels/MainMatch.tscn")
	await scene_changed
	var actual: Variant = current_scene.get_node("Pitch5v5")
	check(not actual.preview and actual.has_node("GoalRed/GoalTrigger"),"live match")
	check(expected == [gm.team_size,gm.selected_stadium,gm.weather_mode,gm.stadium_time_mode],"preserved setup")
	check(actual.get_node("SunLight").light_color == sun,"same lighting")
	var turf: Variant = actual.get_node("PitchGround/PBRTurf").material_override
	for key in ["surface","pitch_length","weather","stripe_count"]:
		check(surface.get_shader_parameter(key) == turf.get_shader_parameter(key),"live "+key)
	print("Venue tests ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)
