extends SceneTree

var checks := 0
var failures := 0

func verify(ok, label):
	checks += 1
	if not ok:
		print("FAIL ",label)
		failures += 1

func _initialize():
	run.call_deferred()

func run():
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm = root.get_node("GameManager")
	root.get_node("AudioManager").set_sfx_enabled(false)
	var ball = load("res://entities/ball/Ball.tscn").instantiate()
	var keeper = load("res://entities/player/Player.tscn").instantiate()
	var rival = load("res://entities/player/Player.tscn").instantiate()
	var cover = CharacterBody3D.new()
	var tactics = load("res://ai/TeamTacticalBrain.gd").new()
	var ai = load("res://ai/PlayerAIBrain.gd").new()
	keeper.role = "GK"
	keeper.ball_ref = ball
	for n in [ball,keeper,rival,cover,tactics,ai]:
		root.add_child(n)
		n.set_physics_process(false)
		n.set_process(false)
	await physics_frame
	await process_frame
	root.get_node("AudioManager").set_sfx_enabled(false)
	var dt = 1.0/Engine.physics_ticks_per_second
	for size in [5,7,11]:
		gm.team_size = size
		for half in [1,2]:
			gm.current_half = half
			for team in [0,1]:
				keeper.team = team
				rival.team = 1-team
				tactics.setup(team,[keeper,cover],[rival],ball)
				ai.setup(keeper,ball,tactics)
				var forward = Vector3.BACK*tactics.get_attack_dir_z()
				var goal = Vector3.BACK*tactics.get_own_goal_z()
				keeper.reset_for_kickoff()
				keeper.position = goal+forward*1.25
				ball.reset_to_center()
				ball.owner_player = rival
				cover.position = Vector3.ZERO
				for side in [-1,1]:
					rival.position = goal+forward*14+Vector3.RIGHT*side*8
					ball.position = rival.position+Vector3.UP*0.11
					for tick in Engine.physics_ticks_per_second:
						keeper.apply_command(ai.compute_command(dt),dt)
					verify(keeper.position.x*side>0.55,["switch",size,half,team,side,keeper.position])
					verify((keeper.position-goal).dot(forward)>0.4,"stay in front")
				rival.position = goal+forward*7
				ball.position = rival.position+Vector3.UP*0.11
				ai._decide_gk(false,ball.position,keeper.position)
				var open = (ai._desired_target-goal).dot(forward)
				cover.position = goal+forward*5
				ai._decide_gk(false,ball.position,keeper.position)
				verify(open>(ai._desired_target-goal).dot(forward)+0.8,"screen")
				ball.owner_player = null
				ball.position = goal+forward*4+Vector3.UP*0.11
				ball.velocity = Vector3.RIGHT*2
				rival.position = goal+forward*11
				ai._decide_gk(false,ball.position,keeper.position)
				verify(ai._desired_target.x>0.15,"lead loose ball")
				rival.position = ball.position
				ai._decide_gk(false,ball.position,keeper.position)
				verify((ai._desired_target-goal).dot(forward)<2,"avoid losing race")
				keeper.position = goal+forward*1.4
				ball.position = keeper.position+forward*5+Vector3.UP*0.8+Vector3.RIGHT*2.4
				ball.velocity = -forward*20-Vector3.RIGHT*3
				ai._decide_gk(false,ball.position,keeper.position)
				verify(keeper._gk_dive_timer>0 and absf(ai._desired_target.x-1.65)<0.05,"diagonal dive")
				keeper.reset_for_kickoff()
				ball.velocity = -forward*20+Vector3.RIGHT*8
				ai._decide_gk(false,ball.position,keeper.position)
				verify(keeper._gk_dive_timer==0,"ignore wide shot")
	# Simulate full flights through the same steering and collision code as play.
	var motions := {}
	var saves := 0
	var trials := 0
	gm.ai_difficulty = 1
	for size in [5,7,11]:
		gm.team_size = size
		for team in [0,1]:
			keeper.team = team
			rival.team = 1-team
			tactics.setup(team,[keeper,cover],[rival],ball)
			ai.setup(keeper,ball,tactics)
			var forward = Vector3.BACK*tactics.get_attack_dir_z()
			var goal = Vector3.BACK*tactics.get_own_goal_z()
			for side in [-1,1]:
				for spec in [Vector2(11,21),Vector2(7,29),Vector2(14,26)]:
					for aim in [0.0,1.5,2.45]:
						keeper.reset_for_kickoff()
						keeper.position = goal+forward*1.35
						keeper.velocity = Vector3.ZERO
						ball.reset_to_center()
						ball.position = goal+forward*spec.x+Vector3.UP*0.13+Vector3.RIGHT*side*3
						ai.reset_steering()
						rival.position = ball.position
						cover.position = Vector3.ZERO
						ball.owner_player = rival
						for warmup in 35:
							keeper.apply_command(ai.compute_command(dt),dt)
						ball.owner_player = null
						var target = goal-Vector3.RIGHT*side*aim
						var shot = (target-ball.position).slide(Vector3.UP).normalized()*spec.y
						ball.kick(shot+Vector3.UP*3.8,rival)
						var saved = false
						for tick in 60:
							keeper.apply_command(ai.compute_command(dt),dt)
							keeper._update_procedural_anim(dt,keeper.velocity.length())
							if keeper._football_left>0:
								motions[keeper._football_clip] = true
							ball._physics_process(dt)
							if ball.owner_player==keeper or ball.last_kicker==keeper:
								saved = true
								break
							if ball.goal_locked:
								break
						if aim==0 and spec.x==11:
							verify(saved,["central shot",size,team,side])
						saves+=int(saved)
						trials+=1
	print("Live actions ",motions.keys())
	if keeper._has_keeper_motion():
		verify(motions.has("GK/SaveL") and motions.has("GK/SaveR"),"mirrored saves")
	print("Stopped ",saves," of ",trials)
	print("Keeper tracking ",checks," failures ",failures)
	for n in [ai,tactics,ball,keeper,rival,cover]:
		n.queue_free()
	await create_timer(1.2).timeout
	quit(int(failures>0))
