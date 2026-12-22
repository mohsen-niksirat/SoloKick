extends SceneTree
var failed := 0
var checks := 0
var finished := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL ",message)

func run() -> void:
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm: Variant = root.get_node("GameManager")
	root.get_node("AudioManager").set_sfx_enabled(false)
	root.get_node("EventBus").match_ended.connect(func(_a,_b): finished=true)
	for n in [5,7,11]:
		gm.team_size = n
		seed(291+n)
		change_scene_to_file("res://levels/MainMatch.tscn")
		await scene_changed
		var game: Variant = current_scene
		for side in 2:
			var squad: Array = game.blue_players if side==0 else game.red_players
			var defense: Array = game.red_players if side==0 else game.blue_players
			var brain: Variant = game.slot_to_brain[squad.back().net_slot_id]
			var goal := Vector3(0,0,gm.get_attack_dir_z(side)*gm.get_pitch_length()/2)
			var origin := goal - Vector3(0,0,gm.get_attack_dir_z(side)*8)
			for opp in defense:
				opp.position = Vector3.ZERO
			defense[0].position = goal
			defense[1].position = origin.lerp(goal,0.5)
			defense[1].velocity = Vector3.ZERO
			check(brain._screened_finish(origin,goal),"central shot screened")
			defense[1].position.x = 1.3
			check(not brain._screened_finish(origin,goal),"free shot lane")
			defense[1].velocity = Vector3.LEFT*6
			check(brain._screened_finish(origin,goal),"defender moving across shot")
			defense[1].velocity = Vector3.ZERO
			for x in [-1,1]:
				defense[1].position = origin.lerp(goal,0.6)+Vector3.RIGHT*x*1.35
				var aim: Vector3 = brain._finish_target(origin,goal)
				check(aim.x*x<0,"avoids blocked side")
			var group: Variant = brain.tactical_brain
			var saved: Array = group.teammates
			var from: Variant = squad.back()
			var receiver: Variant = squad[1]
			group.teammates = [from,receiver]
			from.position = origin
			receiver.position = origin+Vector3.RIGHT*side*0.1+Vector3.RIGHT*7
			receiver.velocity = Vector3.ZERO
			defense[1].position = origin+Vector3(4,0,1.6)
			defense[1].velocity = Vector3(0,0,-6)
			check(group.get_best_pass_target(from)==null,"predicts crossing defender")
			defense[1].velocity = Vector3(0,0,6)
			check(group.get_best_pass_target(from)==receiver,"accepts opening lane")
			group.teammates = saved
			if n >= 7:
				var old_ball: Vector3 = game.ball.position
				group.attacking = true
				group.runner = from
				group.support = null
				for wing in [-1,1]:
					game.ball.position = origin + Vector3.RIGHT * wing * 7
					var run_target: Vector3 = group.get_formation_anchor(from)
					check(run_target.x * wing > 0 and absf(run_target.x) < 2.0, "striker attacks near post")
					var away_slot := 4 if n == 7 else (9 if wing*gm.get_attack_dir_z(side)>0 else 8)
					var far_target: Vector3 = group.get_formation_anchor(squad[away_slot])
					check(far_target.x * wing < 0 and absf(far_target.x) < 3.5, "opposite channel from either wing")
					check(absf(goal.z - far_target.z) < (11.0 if n==7 else 8.0), "second runner enters finishing range")
					check(absf(goal.z - run_target.z) < 8.0, "runner enters finishing range")
				game.ball.position = old_ball
				group.runner = null
				group.attacking = false
		finished = false
		game.human_player.is_human = false
		game.human_player = null
		gm.current_half = 4
		gm.is_penalty_shootout = true
		var before: String = game.team_report()
		game._setup_penalty_round()
		var kicker := -1
		for tick in 6000:
			if finished:
				break
			if gm.penalty_kicker_team!=kicker:
				kicker = gm.penalty_kicker_team
				var goal_z: float = gm.get_attack_dir_z(kicker)*gm.get_pitch_length()/2
				var keeper: Variant = game.red_players[0] if kicker==0 else game.blue_players[0]
				check(absf(keeper.position.z-goal_z)<1 and absf(goal_z-game.ball.position.z)<=11.01,"spot and keeper placement")
			await physics_frame
		check(game.team_report() == before, "shootout excluded from match report")
		check(game.match_hud.reward_label.text.contains(before), "report displayed")
		check(finished and gm.penalties_blue!=gm.penalties_red,"decisive shootout")
		var pm: Variant = root.get_node("ProfileManager")
		var result: Dictionary = pm.career.recent.back()
		check(result.result == ("W" if gm.penalties_blue>gm.penalties_red else "L"),"league follows shootout winner")
		check(result["size"] == n and result.score.contains("("),"shootout archived")
		game.ball.kick(Vector3.FORWARD*25,game.blue_players.back(),true)
		check(game.ball._power_flash_timer>0,"power flash")
		game.ball._physics_process(0.5)
		check(game.ball._power_flash_timer==0,"flash clears")
		print(n,"v",n," shootout ",gm.penalties_blue,"-",gm.penalties_red," kicks ",gm.kicks_blue,"/",gm.kicks_red)
	print("Decision checks ",checks," failures ",failed)
	quit(1 if failed else 0)
