extends RefCounted

static func run(tree: SceneTree) -> void:
	var gm: Variant = tree.root.get_node("GameManager")
	DisplayServer.screen_set_keep_on(true)
	var repeats := 2 if OS.has_feature("performance_probe") or "--repeat" in OS.get_cmdline_user_args() else 1
	for trial in repeats*2:
		var size := 7 if trial%2 == 0 else 11
		if size == 7 and "--large" in OS.get_cmdline_user_args():
			continue
		seed(313)
		gm.team_size = size
		gm.apply_graphics(0 if OS.has_feature('android') else 1)
		print("SK315 loading ",size)
		var loading := Time.get_ticks_msec()
		tree.change_scene_to_file("res://levels/MainMatch.tscn")
		await tree.scene_changed
		var game: Variant = tree.current_scene
		print("SK315 scene_ms=",Time.get_ticks_msec()-loading)
		game.camera_rig.setup(game.blue_players.back(),game.ball)
		gm.match_time_left = 7200
		# A cold shader compile may outlast a wall-clock timer in a single frame.
		while not gm.is_match_active or game._countdown_active or game._restart_taker != null:
			await tree.process_frame
		print("SK315 playable_ms=",Time.get_ticks_msec()-loading)
		for warmup in 30:
			await tree.process_frame
		if OS.get_name() == "Windows" and "--snapshot" in OS.get_cmdline_user_args():
			await RenderingServer.frame_post_draw
			tree.root.get_texture().get_image().save_png("user://lite%d.png" % size)
		game.probe_enabled = true
		var samples: Array[float] = []
		var start := Time.get_ticks_usec()
		var prev := start
		var ticks := Engine.get_physics_frames()
		var physics := 0.0
		while prev-start < 60000000:
			await tree.process_frame
			var now := Time.get_ticks_usec()
			samples.append((now-prev)/1000.0)
			prev = now
			physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		samples.sort()
		var costs: PackedInt64Array = game.probe_us
		var divisor := 1000.0*maxi(1,costs[3])
		print("SK315 avg_ms_per_tick decisions=%.3f steering=%.3f contact=%.3f memory_MB=%.1f" % [costs[0]/divisor,costs[1]/divisor,costs[2]/divisor,Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0])
		print("SK315 size=%d level=%s fps=%.2f p95_ms=%.2f p99_ms=%.2f physics_ms=%.2f ticks_s=%.1f draws=%d" % [size,gm.graphics_label(),1e6*samples.size()/(prev-start),samples[int(0.95*samples.size())],samples[int(0.99*samples.size())],physics*1000/samples.size(),1e6*(Engine.get_physics_frames()-ticks)/(prev-start),Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	print("SK315 done")
	tree.quit()
