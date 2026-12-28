extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm: Variant = root.get_node("GameManager")
	var pm: Variant = root.get_node("ProfileManager")
	gm.team_size = 11
	gm.weather_mode = 2
	change_scene_to_file("res://levels/MainMatch.tscn")
	await scene_changed
	var pitch: Variant = current_scene.get_node("Pitch5v5")
	var match_scene: Variant = current_scene
	var bot: Variant = match_scene.red_players[1]
	assert(match_scene._spawn_models.is_empty())
	for actor in match_scene.all_players:
		assert(actor.spawn_models == null)
	var initial: Vector3 = bot.global_position
	var teammate: Variant = match_scene.red_players[2]
	var old_pos: Vector3 = teammate.global_position
	teammate.global_position = initial + Vector3(0.7,0,0)
	match_scene._collect_neighbours()
	assert(bot.close_players.has(teammate) and teammate.close_players.has(bot))
	teammate.global_position = old_pos
	match_scene._collect_neighbours()
	assert(not bot.close_players.has(teammate))
	if bot._model_root and bot._anim_player:
		bot.set_distant(true)
		bot._proxy.pose(0.25,5.0)
		assert(bot._proxy.visible and not bot._model_root.visible)
		var phase: float = bot._boot.phase
		bot._update_procedural_anim(1.0/60,4.0)
		assert(bot._boot.phase > phase)
		assert(not bot._dust_particles.emitting)
		assert(not bot._anim_player.active and bot._proxy.multimesh.instance_count == 18)
		var stride_pose: Transform3D = bot._proxy.multimesh.get_instance_transform(7)
		bot._proxy.pose(1.3,0.0)
		var idle_pose: Transform3D = bot._proxy.multimesh.get_instance_transform(7)
		bot._proxy.pose(4.0,0.0)
		assert(bot._proxy.multimesh.get_instance_transform(7) == idle_pose)
		bot._proxy.pose(0.25,5.0)
		assert(bot._proxy.multimesh.get_instance_transform(7) == stride_pose)
		if DisplayServer.get_name() != "headless":
			assert(not idle_pose.is_equal_approx(stride_pose))
		bot.set_distant(false)
		assert(bot._model_root.visible and bot._anim_player.active and not bot._proxy.visible)
		assert(bot.global_position == initial)
		var velocity: Vector3 = bot.velocity
		bot.global_position = Vector3.ZERO
		bot.velocity = Vector3(3,0,-6)
		bot.commit_motion(1.0/60.0, Vector2(20,30))
		assert(bot.global_position.is_equal_approx(Vector3(0.05,0,-0.1)))
		bot.global_position = Vector3(gm.get_pitch_width()/2.0,0,0)
		bot.commit_motion(1.0/60.0, Vector2(20,30))
		assert(bot.global_position.x <= gm.get_pitch_width()/2.0 - 0.5)
		bot.global_position = initial
		bot.velocity = velocity
	assert(pm._normalize_settings({"performance_mode":true}).graphics_mode == 2)
	gm.apply_graphics(0)
	gm._sample_fps(8)
	assert(gm.graphics_level == 4)
	gm._sample_fps(9)
	assert(gm.graphics_level == 1)
	assert(not pitch.get_node("VenueTrim").visible)
	assert(not pitch.get_node("SnowParticles").emitting)
	pm.update_settings({"graphics_mode":4})
	assert(pitch.get_node("VenueTrim").visible and pitch.get_node("SnowParticles").emitting)
	assert(not pitch.get_node("SunLight").shadow_enabled)
	for mode in [4,1,2,3]:
		pm.update_settings({"graphics_mode":mode})
		gm._sample_fps(8)
		gm._sample_fps(8)
		assert(gm.graphics_level == mode and pm.settings.graphics_mode == mode)
		assert(Engine.physics_ticks_per_second == 60)
		assert(Engine.max_fps == (30 if mode <= 2 else 60))
		if DisplayServer.get_name() == "headless":
			continue
		paused = not OS.has_environment("SK_LIVE")
		Engine.max_fps = 60
		for step in 6:
			await process_frame
		var start := Time.get_ticks_msec()
		var frames := 0
		while Time.get_ticks_msec() - start < 4000:
			await process_frame
			frames += 1
		print("BENCH ",gm.QUALITY_NAMES[mode]," ",RenderingServer.get_video_adapter_name()," ",root.size," FPS ",frames*1000.0/(Time.get_ticks_msec()-start)," draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	gm.apply_graphics(1)
	current_scene.queue_free()
	await process_frame
	await process_frame
	assert(Engine.physics_ticks_per_second == 60)
	print("Graphics checks passed")
	quit()
