extends SceneTree
func _initialize():
	run.call_deferred()

func run():
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var pm=root.get_node("ProfileManager")
	var gm=root.get_node("GameManager")
	pm.update_settings({"game_speed":95})
	pm.settings.erase("pace_revision")
	pm.save_profiles()
	pm.load_profiles()
	assert(pm.settings.game_speed==85)
	pm.update_settings({"game_speed":95})
	pm.load_profiles()
	assert(pm.settings.game_speed==95)
	pm.update_settings({"game_speed":110})
	pm.cycle_game_speed()
	assert(pm.settings.game_speed==70)
	pm.update_settings({"game_speed":85})
	for n in [5,7,11]:
		gm.team_size=n
		change_scene_to_file("res://levels/MainMatch.tscn")
		await scene_changed
		var game=current_scene
		game.set_physics_process(false)
		game._clear_restart()
		game.ball.reset_to_center()
		game.ball.position=Vector3(8,0.11,8)
		gm.is_match_active=true
		var left:float=gm.match_time_left
		gm._process(0.85)
		assert(absf(left-gm.match_time_left-1.0)<0.001)
		var cmd:=PlayerCommand.new()
		cmd.move_dir=Vector2.UP
		for player in [game.blue_players[1],game.red_players[1],game.human_player]:
			player.position=Vector3.ZERO
			player.velocity=Vector3.ZERO
			player.close_players.clear()
			for i in 24:
				player.apply_command(cmd,1.0/60,true,true)
			var base:float=player.stats.get_max_speed()
			if not player.is_human:
				base*=gm.get_ai_difficulty_speed_mult()
			var ratio:float=player.velocity.length()/base
			print(n," human ",player.is_human," relative ",ratio)
			assert(absf(ratio-(1.0 if player.is_human else {5:0.87,7:0.89,11:0.92}[n]))<0.001)
	print("Pace checks passed")
	quit()
