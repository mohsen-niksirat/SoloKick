extends SceneTree
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok:
		errors += 1

func capture(label: String) -> void:
	await process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("TEMP")+"/SoloKick250/"+label+".png")

func run() -> void:
	if not "season-qa-" in OS.get_user_data_dir():
		quit(2)
		return
	var pm: Variant = root.get_node("ProfileManager")
	var gm: Variant = root.get_node("GameManager")
	var net: Variant = root.get_node("NetworkManager")
	check(not net.is_online(),"offline")
	if OS.get_environment("CHECK_READ")=="1":
		check(pm.league.season==2 and pm.league.matchday==1,"new season")
		check(pm.career.seasons.size()==1 and pm.career.seasons[0].points==12 and pm.career.seasons[0].rank==2 and not pm.career.seasons[0].champion,"12 points behind unbeaten Solar Athletic")
		check(pm.career.rivals.size()==5 and pm.career.rivals[pm.rival_name()].W==1,"rival records")
		check(pm.career.drills.finish==3 and pm.career.drills.gates>0,"drill records")
		check(pm.saved_replays.size()==2 and pm.saved_replays.back().samples.size()>6,"saved trajectory")
		change_scene_to_file("res://ui/MainMenu.tscn")
		await scene_changed
		var hub: Variant = load("res://ui/SeasonHub.gd").new()
		hub.open(current_scene,false)
		await capture("season280")
		check(pm.career.recent.size()==5 and pm.career.recent[4].result=="L","match history reload")
		hub._history()
		await capture("history300")
		hub._history(4)
		await process_frame
		hub._clips()
		await capture("clip280")
		hub.scrub.value = 3
		check(hub.cursor==3,"seek")
		hub._select(1)
		check(not hub.playing,"legacy data")
		hub._training()
		await capture("drill280")
		current_scene._close_top_modal()
		await process_frame
		check(not current_scene.has_node("SeasonHub"),"back")
	else:
		change_scene_to_file("res://levels/MainMatch.tscn")
		await scene_changed
		var game: Variant = current_scene
		pm.save_goal_replay({"speed_kmh":57,"frames":20})
		for i in 15:
			game.ball.position = Vector3(0,0.13,-i)
			game._record_replay_frame()
		game._start_goal_replay(0)
		game.match_hud._replay_bar.save.pressed.emit()
		game._stop_goal_replay()
		for i in 5:
			if i > 0:
				game.human_player.current_stamina = 1.0
				game.used_reserves.append(-1)
				game.match_hud.play_again_btn.pressed.emit()
				await scene_changed
				game = current_scene
				check(game.used_reserves.is_empty() and game.human_player.current_stamina > 95,"fresh lineup")
			check(game._opening_team==i%2,"alternate kickoff")
			check(game.red_tactics.rival_style==pm.STYLES[i],"rival "+str(i))
			gm.current_half = 2
			gm.score_blue = 2 if i<4 else 0
			gm.score_red = 1
			gm.is_match_active = true
			gm.match_time_left = 0.01
			gm._process(0.02)
			await process_frame
		check(pm.league.season==2 and not net.is_online(),"offline season finished")
		for mode in [1,2]:
			gm.is_practice_mode = true
			gm.drill = mode
			change_scene_to_file("res://levels/MainMatch.tscn")
			await scene_changed
			game = current_scene
			var d: Variant = game.drill
			for i in 5:
				if mode==1:
					game.ball.owner_player = game.human_player
					game.ball.position = d.gate.position
					game.human_player.velocity = Vector3.FORWARD
					d.tick(0.8)
				else:
					game.human_player._perform_shoot(Vector3.FORWARD)
					d.tick(0.016)
					check(d.attempt and game.ball.owner_player==null,"shot released")
					if i<3:
						game.ball.position = Vector3(0,0.4,-gm.get_pitch_length()/2-0.2)
						game.ball._check_goal_scored()
					else:
						game.ball.claim(game.red_players[0])
						d.tick(0.016)
					if i<4:
						await physics_frame
						game._physics_process(1.5)
						check(game.ball.owner_player==game.human_player,"next ball")
				if mode==2 and i==4:
					check(d.hits==3,"3 goals and 2 saves")
			check(d.done and d.stages==5,"drill "+str(mode))
	quit(1 if errors else 0)
