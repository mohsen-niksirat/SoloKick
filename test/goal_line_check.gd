extends SceneTree

var goals = []
var outs = 0

func _initialize():
	run.call_deferred()

func run():
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	root.get_node("AudioManager").set_sfx_enabled(false)
	var gm = root.get_node("GameManager")
	var bus = root.get_node("EventBus")
	bus.goal_scored.connect(func(team): goals.append(team))
	bus.set_piece_triggered.connect(func(_kind,_team,_spot): outs+=1)
	var ball = load("res://entities/ball/Ball.tscn").instantiate()
	root.add_child(ball)
	ball.set_physics_process(false)
	var failures = 0
	var checks = 0
	for size in [5,7,11]:
		gm.team_size = size
		var line = gm.get_pitch_length()*0.5
		for half in [1,2]:
			gm.current_half = half
			for side in [-1,1]:
				for wing in [-1,1]:
					for sample in [[2.61,2.22,0.28,0.23,1],[2.61,0.11,0.28,0,1],[3.21,1,-0.35,0,-1],[0,2.83,0,-0.36,-1],[2.9,1,0,0,0],[0,2.5,0,0,0],[2.69,2.29,0,0,1]]:
						for steps in [1,4,12]:
							ball.reset_to_center()
							goals.clear()
							outs = 0
							var on_frame = sample[4]==0
							ball.position = Vector3(wing*sample[0],sample[1],side*(line-(0.28 if on_frame else 0.05)))
							ball.velocity = Vector3(wing*sample[2],sample[3],side*0.46)*60
							for j in steps:
								ball._move_past_frame(1.0/(60*steps))
								ball._check_goal_scored()
								ball._check_goal_scored()
								ball._apply_cage_wall_bounce()
								if not on_frame and (j+1)*0.46/steps < 0.16 and ball.goal_locked:
									failures+=1
							var expected = [gm.get_scoring_team_for_goal_z(side)] if sample[4]==1 else []
							if goals!=expected or outs!=int(sample[4]==-1) or (on_frame and ball.velocity.z*side>=0):
								if failures<5:
									print("FAIL ",size,half,side,wing,sample,steps,goals,outs,ball.position)
								failures+=1
							checks+=1
	print("Goal matrix ",checks," failures ",failures)
	ball.free()
	quit(int(failures>0))
