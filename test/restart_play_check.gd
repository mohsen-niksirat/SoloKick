extends SceneTree

var checks := 0
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok, label):
	checks+=1
	if not ok:
		failures+=1
		print("FAIL ",label)

func run():
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm = root.get_node("GameManager")
	var pm = root.get_node("ProfileManager")
	root.get_node("AudioManager").set_sfx_enabled(false)
	check(pm._normalize_settings({}).game_speed==85,"default speed")
	pm.update_settings({"game_speed":85})
	for size in [5,7,11]:
		gm.team_size = size
		change_scene_to_file("res://levels/MainMatch.tscn")
		await scene_changed
		var game = current_scene
		var ball = game.ball
		game._countdown_active = false
		root.get_node("AudioManager").set_sfx_enabled(false)
		check(is_equal_approx(Engine.time_scale,0.85),"pace")
		game.match_hud._p_speed_btn.pressed.emit()
		check(is_equal_approx(Engine.time_scale,0.90) and pm.settings.game_speed==90,"change speed")
		pm.update_settings({"game_speed":85})
		game.apply_game_speed()
		var w = gm.get_pitch_width()*0.5
		var l = gm.get_pitch_length()*0.5
		for half in [1,2]:
			gm.current_half = half
			for team in [0,1]:
				var attack = gm.get_attack_dir_z(team)
				for kind in ["GOAL_KICK","CORNER","FREE_KICK"]:
					var spot = Vector3(0,0.11,-attack*(l-3.5)) if kind=="GOAL_KICK" else Vector3(w-0.6,0.11,attack*(l-0.6)) if kind=="CORNER" else Vector3(3,0.11,attack*4)
					for p in game.all_players:
						if p.role!="GK":
							p.position = spot
					game._pending_set_piece = {"type":kind,"team":team,"spot":spot}
					game._execute_pending_set_piece()
					var taker = game._restart_taker
					check(taker!=null and taker.team==team and ball.owner_player==taker and ball.restart_frozen,[size,kind,team])
					check(game._restart_option!=null and game._restart_option.team==team,"option")
					if kind=="GOAL_KICK":
						check(taker.role=="GK","keeper takes kick")
						for p in game.all_players:
							if p.team!=team:
								check(p.position.distance_to(spot)>minf(9.1,w*0.5),"clear box")
					if kind=="CORNER":
						check(taker.role!="GK" and absf(game._restart_option.position.x)<3,"cross target")
					game._play_restart(7.0)
					check(ball.last_kicker==taker and ball.velocity.length()>1 and not ball.restart_frozen and gm.is_match_active,"kick released")
					if kind=="CORNER":
						check(ball.velocity.y>5 and ball.velocity.x<0,"inward cross")
				for side in [-1,1]:
					ball.reset_to_center()
					ball.last_touch_player = game.red_players[1] if team==0 else game.blue_players[1]
					ball.position = Vector3(side*(w+0.05),0.11,2)
					check(not ball._check_throw_in(Vector3.ZERO),"partial")
					ball.position.x = side*(w+0.14)
					ball.velocity = Vector3.RIGHT*side*10
					var out = ball._check_throw_in(Vector3(side*(w-0.1),0.11,2))
					check(out==(size>7),"open sides")
					if size<=7:
						ball._apply_cage_wall_bounce()
						check(ball.velocity.x*side<0,"cage")
					else:
						check(game._pending_set_piece.team==team and game._pending_set_piece.type=="THROW_IN","throw awarded")
						game._set_piece_timer = 0
						game._execute_pending_set_piece()
						check(game._restart_taker.role!="GK" and ball.position.y>1.7,"throw pose")
						game._play_restart(7.0)
						check(ball.velocity.x*side<0 and ball.velocity.y>0 and absf(ball.position.x)<w,"throw infield")
		for half in [1,2]:
			gm.current_half=half
			var dir_z=gm.get_attack_dir_z(0)
			var free_spot=Vector3(0,0.11,dir_z*(l-0.65*l))
			game._pending_set_piece={"type":"FREE_KICK","team":0,"spot":free_spot}
			game._execute_pending_set_piece()
			check(game.wall_players.size()=={5:2,7:3,11:4}[size],"wall size")
			for member in game.wall_players:
				check(member.team==1 and member.role!="GK" and member.position.distance_to(free_spot)>=minf(9.15,w*0.52),"wall distance")
			var opponents=game.red_players
			for defender in opponents:
				defender.position=Vector3(0,0,dir_z*(l-0.4))
			check(not game._free_kick_aim(game._restart_taker).is_zero_approx(),"open lane")
			opponents[1].position=Vector3(-1.2,0,dir_z*(l-0.325*l))
			opponents[2].position=Vector3(1.2,0,dir_z*(l-0.325*l))
			check(game._free_kick_aim(game._restart_taker).is_zero_approx(),"screened shot")
			game._clear_restart()
			for side in [-1,1]:
				for choice in 4:
					game.sheet["corner"]=choice
					var corner=Vector3(side*(w-0.6),0.11,dir_z*(l-0.6))
					game._pending_set_piece={"type":"CORNER","team":0,"spot":corner}
					game._execute_pending_set_piece()
					var target=game._restart_option.position
					check(game.corner_support.size()>0 and game.wall_players.is_empty(),"support")
					check(target.distance_to(corner)<6 if choice==1 else target.x*side<0 if choice==3 else target.x*side>0,"corner side")
					for mate in game.corner_support:
						check(mate.position.distance_to(target)>1.25,"distinct routes")
					game._play_restart(7.0)
					check(ball.velocity.y<4 if choice==1 else ball.velocity.y>5,"corner delivery")
			var slow:=0.0
			for axis in [-1.0,0.0,1.0]:
				var spot=Vector3(0,0.11,dir_z*(l-float(preload("res://core/MatchRules.gd").markings(2*l).spot)))
				game._pending_set_piece={"type":"PENALTY","team":0,"spot":spot}
				game._execute_pending_set_piece()
				var cmd:=PlayerCommand.new()
				cmd.move_dir=Vector2(axis,-0.1)
				game._aim_penalty(cmd,0)
				game.touch_controls._update_guide(0.016)
				check(game.touch_controls._penalty_guide,"reticle")
				var route=game.touch_controls._route
				check(absf(route.x-axis*2.65)<0.01,"aim across goal")
				game.touch_controls._queued_shoot=true
				game.touch_controls._queued_shoot_power=1.5+axis*0.45
				game._play_restart(0.016)
				check(ball.velocity.z*dir_z>0 and absf(ball.velocity.x/ball.velocity.z-route.x/route.z)<0.01,"penalty trajectory")
				check(ball.velocity.length()>slow,"charge")
				slow=ball.velocity.length()
		ball.velocity = Vector3.RIGHT*10
		game._on_match_ended(1,0)
		var positions = game.all_players.map(func(p):return p.position)
		var point = ball.position
		for i in 12:
			await physics_frame
		check(ball.position==point and game.all_players.map(func(p):return p.position)==positions,"full time")
		check(game._finished and not ball.can_process() and game.match_hud.can_process(),"result controls")
	# Let the mixer release queued whistle playbacks before the headless tree exits.
	for stream in root.get_node("AudioManager").get_children():
		if stream is AudioStreamPlayer:
			stream.stop()
	current_scene.queue_free()
	await create_timer(0.25).timeout
	await process_frame
	await process_frame
	print("Restart checks ",checks," failures ",failures)
	quit(int(failures>0))
