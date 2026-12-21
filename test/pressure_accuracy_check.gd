extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures<=5:
			print("FAIL ",label)

func run() -> void:
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm: Variant = root.get_node("GameManager")
	gm.team_size = 5
	change_scene_to_file("res://levels/MainMatch.tscn")
	await scene_changed
	var game: Variant = current_scene
	var ball: Variant = game.ball
	root.get_node("AudioManager").set_sfx_enabled(false)
	var totals := [0,0]
	var attempts := 0
	var offsets := []
	for side in 2:
		var squad: Array = game.blue_players if side==0 else game.red_players
		var defense: Array = game.red_players if side==0 else game.blue_players
		var shooter: Variant = squad.back()
		shooter.is_human = false
		shooter.stats.shot = 70
		var brain: Variant = game.slot_to_brain[shooter.net_slot_id]
		var direction: float = gm.get_attack_dir_z(side)
		var goal: Vector3 = Vector3.BACK*direction*gm.get_pitch_length()*0.5
		var front := Vector3.BACK*direction
		var right := Vector3.RIGHT*direction
		var origin := goal-front*9+Vector3.UP*0.11
		var target := goal+right*MatchRules.GOAL_WIDTH*0.39
		for p in defense:
			p.position = Vector3.ZERO
		defense[0].position = origin+front
		check(brain._pressured_target(origin,target)==target,"keeper alone")
		defense[1].position = origin+right
		shooter.is_human = true
		check(brain._pressured_target(origin,target)==target,"manual aim")
		shooter.is_human = false
		gm.is_penalty_shootout = true
		check(brain._pressured_target(origin,target)==target,"shootout")
		gm.is_penalty_shootout = false
		defense[1].position = goal-front*3+right
		check(brain._pressured_target(goal-front*3,target)==target,"close shot")
		defense[1].position = origin+right
		shooter.position = origin-front*0.35
		for i in 128:
			ball.strike_id = i*7+3
			shooter.shot_attempts = i
			var adjusted: Vector3 = brain._pressured_target(origin,target)
			check(adjusted==brain._pressured_target(origin,target),"stable during windup")
			if side==0:
				offsets.append(adjusted)
			else:
				check(adjusted.is_equal_approx(-offsets[i]),"paired aim")
			shooter.stats.shot = 99
			check(brain._pressured_target(origin,target).distance_to(target)<=adjusted.distance_to(target)+0.0001,"skill")
			shooter.stats.shot = 70
			for variant in 2:
				ball.reset_to_center()
				ball.position = origin
				var aim: Vector3 = ((adjusted if variant else target)-origin).slide(Vector3.UP)
				shooter._perform_shoot(aim.normalized(),1.26)
				if ball._headed_in():
					totals[variant]+=1
			attempts+=1
		for n in [7,11]:
			brain.tactical_brain.teammates = squad.duplicate()
			while brain.tactical_brain.teammates.size()<n:
				brain.tactical_brain.teammates.append(shooter)
			check(brain._pressured_target(origin,target)==target,"unchanged larger format")
			brain.tactical_brain.teammates = squad
	check(totals[0]==attempts and totals[1]<totals[0] and totals[1]>attempts*0.55,"pressure spread")
	print("Projected on target ",totals," attempts per variant ",attempts," failures ",failures)
	quit(int(failures>0))
