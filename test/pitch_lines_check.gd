extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm: Variant = root.get_node("GameManager")
	for size in [5,7,11]:
		gm.team_size = size
		change_scene_to_file("res://levels/MainMatch.tscn")
		await scene_changed
		var game: Variant = current_scene
		var pitch: Node3D = game.get_node("Pitch5v5")
		var lines: MeshInstance3D = pitch.get_node("PitchMarkings")
		var length: float = gm.get_pitch_length()
		var width: float = gm.get_pitch_width()
		var m := MatchRules.markings(length)
		assert(lines.mesh.get_surface_count() == 1)
		assert(is_equal_approx(lines.mesh.get_aabb().size.x,width+m.stroke))
		assert(is_equal_approx(lines.mesh.get_aabb().size.z,length+m.stroke))
		assert(m.goal_area.x < m.box.x and m.goal_area.y < m.spot and m.spot < m.box.y)
		assert(m.spot+m.arc < length/2-m.circle)
		for half in [1,2]:
			gm.current_half = half
			for keeper in [game.blue_players[0],game.red_players[0]]:
				var initial: Vector3 = keeper.position
				var dir: float = gm.get_attack_dir_z(keeper.team)
				var corner := Vector3(m.box.x/2,0,dir*(m.box.y-length/2))
				keeper.position = corner
				assert(keeper._is_in_own_penalty_box())
				keeper.position.x += 0.1
				assert(not keeper._is_in_own_penalty_box())
				keeper.position = corner + Vector3(0,0,dir*0.1)
				assert(not keeper._is_in_own_penalty_box())
				keeper.position = initial
		gm.current_half = 1
		print("Pitch ",size," box ",m.box," spot ",m.spot)
		if DisplayServer.get_name() != "headless":
			var cam := Camera3D.new()
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = width+3
			cam.position = Vector3(0,60,0)
			pitch.add_child(cam)
			cam.look_at(Vector3.ZERO,Vector3.LEFT)
			cam.make_current()
			game.match_hud.hide()
			game.touch_controls.hide()
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("user://pitch%d.png" % size)
	print("Pitch checks passed")
	quit()
