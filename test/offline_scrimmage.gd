extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var gm: Variant = root.get_node("GameManager")
	root.get_node("AudioManager").set_sfx_enabled(false)
	var failed := false
	for size in [5,7,11]:
		for trial in [11,47]:
			seed(trial)
			gm.team_size = size
			change_scene_to_file("res://levels/MainMatch.tscn")
			await scene_changed
			var scene: Variant = current_scene
			var human: Variant = scene.human_player
			human.is_human = false
			scene.ai_brains.append(scene.slot_to_brain[human.net_slot_id])
			scene.human_player = null
			await physics_frame
			scene._kickoff_team = 1 if trial == 11 else 0
			scene._reset_positions_for_kickoff()
			gm.match_time_left = 600
			var passes := [0,0]
			var shots := [0,0]
			var touches := [0,0]
			var active := 0
			var stuck := 0
			var longest := 0
			var previous: Vector3 = scene.ball.position
			for tick in int(OS.get_environment("SK_TICKS") if OS.has_environment("SK_TICKS") else "4200"):
				await physics_frame
				if not gm.is_match_active or scene._countdown_active:
					continue
				active += 1
				if scene.ball.position.distance_to(previous) < 0.45:
					stuck += 1
					longest = maxi(longest, stuck)
				else:
					previous = scene.ball.position
					stuck = 0
			for p in scene.all_players:
				touches[p.team] += p.touches
				shots[p.team] += p.shot_attempts
				passes[p.team] += p.passes_played
			print("SCRIM ",size," seed ",trial," active ",active," score ",gm.score_blue,"-",gm.score_red," passes ", passes," shots ",shots," contacts ",touches," stationary ticks ",longest)
			if active < 600 or longest > 360 or touches.min() < 1:
				failed = true
	quit(1 if failed else 0)
