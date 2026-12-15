extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	# Full-time results update the active profile. Require a disposable data path.
	if not "sk29-" in OS.get_user_data_dir():
		print("Use a temporary APPDATA directory named sk29-<id>")
		quit(2)
		return
	var gm: Variant = root.get_node("GameManager")
	root.get_node("AudioManager").set_sfx_enabled(false)
	gm.team_size = int(OS.get_environment("SK_SIZE")) if OS.has_environment("SK_SIZE") else 5
	for side in 2:
		seed(290)
		change_scene_to_file("res://levels/MainMatch.tscn")
		await scene_changed
		var game: Variant = current_scene
		var human: Variant = game.human_player
		human.is_human = false
		game.ai_brains.append(game.slot_to_brain[human.net_slot_id])
		game.human_player = null
		game.red_tactics.rival_style = 0
		for p in game.all_players:
			p.stats = PlayerStats.new()
		await physics_frame
		game._opening_team = side
		game._kickoff_team = side
		game._reset_positions_for_kickoff()
		var control := [0,0]
		var previous := 1
		var half_seen := false
		for tick in 36000:
			await physics_frame
			if gm.current_half>2 or (gm.current_half==2 and gm.match_time_left<=0):
				break
			if previous!=gm.current_half:
				previous = gm.current_half
				half_seen = true
				if game._kickoff_team != 1-side:
					print("FAIL second half kickoff")
					quit(1)
					return
				print("Half ",side," ",gm.score_blue,"-",gm.score_red)
			if gm.is_match_active and game.ball.owner_player!=null:
				control[game.ball.owner_player.team]+=1
		var shots := [0,0]
		var passes := [0,0]
		for p in game.all_players:
			shots[p.team]+=p.shot_attempts
			passes[p.team]+=p.passes_played
		print("REGULATION ",gm.team_size," start ",side," goals ",gm.score_blue,"-",gm.score_red," shots ",shots," passes ",passes," control ",control)
		if not half_seen or (gm.current_half==2 and gm.match_time_left>0) or control.min()<=0:
			quit(1)
			return
	quit(0)
