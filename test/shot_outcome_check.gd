extends SceneTree

var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	if not ok:
		failures+=1
		print("FAIL ",label)

func run():
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm = root.get_node("GameManager")
	var ball = load("res://entities/ball/Ball.tscn").instantiate()
	var records := []
	ball.shot_released.connect(func(_player, contact): records.append(contact))
	var shooter = load("res://entities/player/Player.tscn").instantiate()
	var keeper = load("res://entities/player/Player.tscn").instantiate()
	keeper.role = "GK"
	for n in [ball,shooter,keeper]:
		root.add_child(n)
		n.set_physics_process(false)
	await process_frame
	root.get_node("AudioManager").set_sfx_enabled(false)
	for size in [5,7,11]:
		gm.team_size = size
		for half in [1,2]:
			gm.current_half = half
			for team in [0,1]:
				shooter.team = team
				keeper.team = 1-team
				var dir = Vector3.BACK*gm.get_attack_dir_z(team)
				var goal = dir*gm.get_pitch_length()*0.5
				keeper.position = goal-dir
				records.clear()
				ball.reset_shot_totals()
				for kind in ["catch","parry","wide","high","block","pass","shootout","goal"]:
					ball.reset_to_center()
					ball.position = keeper.position+Vector3.UP
					gm.is_penalty_shootout = kind=="shootout"
					var speed = dir*20
					if kind=="wide":
						ball.position.x = 2.6
						speed.x = 14
					if kind=="high":
						ball.position.y = 2.2
						speed.y = 9
					ball.kick(speed,shooter,false,0,kind!="pass")
					if kind=="goal":
						ball._move_past_frame(0.07)
						ball._check_goal_scored()
						ball._check_goal_scored()
					elif kind=="parry":
						ball.kick(-dir*12,keeper)
					else:
						keeper.role = "DEF" if kind=="block" else "GK"
						check(ball.claim(keeper),"touch "+kind)
						ball.kick(-dir*10,keeper)
				check(records.map(func(c): return c.outcome)==["save","save","touch","touch","block","goal"],"per-shot result and exclusions")
				check(ball.shot_totals.saves[1-team]==2,"saves")
				check(ball.shot_totals.on_target[team]==3,"target")
				check(ball.shot_totals.blocks[1-team]==1,"block")
				check(ball.shot_totals.on_target[1-team]==0,"attribution")
	print("Shot outcomes 96 scenarios, failures ",failures)
	for n in [ball,shooter,keeper]:
		n.free()
	quit(int(failures>0))
