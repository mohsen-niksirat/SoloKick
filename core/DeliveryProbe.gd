extends RefCounted

static func run(tree: SceneTree) -> int:
	var gm = tree.root.get_node("GameManager")
	tree.root.get_node("AudioManager").set_sfx_enabled(false)
	var failures := 0
	var human_passes := 0
	for size in [5,7,11]:
		gm.team_size = size
		tree.change_scene_to_file("res://levels/MainMatch.tscn")
		await tree.scene_changed
		var game = tree.current_scene
		var ball = game.ball
		game._countdown_active = false
		game.set_physics_process(false)
		ball.set_physics_process(false)
		var hud = game.touch_controls
		hud.visible = true
		hud.set_has_ball(true)
		for action in ["pass","through","chip","curve"]:
			hud.reset_input()
			hud.set_has_ball(true)
			var button = hud.pass_btn if action in ["pass","through"] else hud.shoot_btn
			var down := InputEventScreenTouch.new()
			down.index = 2
			down.pressed = true
			down.position = button.get_global_rect().get_center()
			hud._input(down)
			var up := InputEventScreenTouch.new()
			up.index = 2
			up.position = down.position + {"pass":Vector2.ZERO,"through":Vector2.UP*75,"chip":Vector2.UP*75,"curve":Vector2.RIGHT*90}[action]
			hud._input(up)
			var input = hud.build_player_command(game.camera_rig)
			var ok = input.kick_pass and input.through_pass==(action=="through") if action in ["pass","through"] else input.kick_shoot and (input.chip_shot if action=="chip" else input.curve_input>0.9)
			if not ok:
				print("SK310 FAIL gesture ",action)
				failures+=1
		hud.reset_input()
		var w = gm.get_pitch_width()*0.5
		var l = gm.get_pitch_length()*0.5
		for team in [0,1]:
			var attack = gm.get_attack_dir_z(team)
			for kind in ["KICKOFF","CORNER","THROW_IN"]:
				for side in [-1,1]:
					game._last_kickoff_frame = -1
					game._kickoff_half = gm.current_half
					game._kickoff_team = team
					game._reset_positions_for_kickoff()
					if kind=="KICKOFF":
						game._prepare_center_pass()
					else:
						var spot = Vector3(side*(w-0.6),0.11,attack*(l-0.6)) if kind=="CORNER" else Vector3(side*w,0.11,2)
						game._pending_set_piece={"type":kind,"team":team,"spot":spot}
						game._execute_pending_set_piece()
					var mate = game._restart_option
					if kind=="KICKOFF" and side==1 and game._restart_taker.is_human:
						var cmd := PlayerCommand.new()
						cmd.move_dir = Vector2(0,-attack)
						cmd.aim_dir = Vector3(0,0,-attack)
						var rear = game._restart_receiver(game._restart_taker,cmd)
						if rear==mate or not rear:
							failures+=1
							print("SK310 FAIL rear ",size,team)
						else:
							mate = rear
							var rig = game.camera_rig
							var right = rig.project_input_to_world_xz(Vector2.RIGHT)
							var down = rig.project_input_to_world_xz(Vector2.DOWN)
							hud._touch_move_dir = Vector2(right.dot(cmd.move_dir),down.dot(cmd.move_dir))
					if kind=="KICKOFF" and game._restart_taker.is_human:
						game._play_restart(0.016)
						var tap := InputEventScreenTouch.new()
						tap.index = 1
						tap.pressed = true
						tap.position = hud.pass_btn.get_global_rect().get_center()
						hud._input(tap)
						game._play_restart(0.016)
						tap.pressed = false
						hud._input(tap)
						hud.reset_input()
						if ball.intended_receiver==mate:
							human_passes+=1
					else:
						game._play_restart(7.0)
					var planned = ball.intended_receiver==mate
					var dt = game.get_physics_process_delta_time()
					for tick in 180:
						mate.apply_command(PlayerCommand.new(),dt)
						ball._physics_process(dt)
						if ball.owner_player:
							break
					if not planned or ball.owner_player!=mate:
						failures+=1
						print("SK310 FAIL ",[size,team,kind,side,planned,ball.position,mate.position,dt])
		failures+=_crowded_feeds(game)
		print("SK310 size ",size," cumulative failures ",failures)
	print("SK310 kickoff touch passes ",human_passes)
	if human_passes!=6:
		failures+=1
	print("SK310 FINISHED ",failures)
	if OS.has_feature("delivery_probe"):
		tree.quit()
		return failures
	tree.current_scene.queue_free()
	await tree.process_frame
	await tree.create_timer(0.6).timeout
	return failures

# Replay the same feeds with mirrored pressure and different entry speeds.
static func _step(actor: Variant, cmd: PlayerCommand, dt: float) -> void:
	# Use the match integrator for these midfield fixtures. move_and_slide
	# would read the scene-loading frame duration on every simulated tick.
	actor.apply_command(cmd,dt,true)
	actor.commit_motion(dt,Vector2(10,16))
	actor.commit_contact(dt)

static func _crowded_feeds(game: Variant) -> int:
	var p = game.human_player
	var ball = game.ball
	var passer = game.blue_players[1] if game.blue_players[1]!=p else game.blue_players[2]
	var left = game.red_players[1]
	var right = game.red_players[2]
	var received := 0
	var held := 0
	var cuts := 0
	var intercepted := 0
	var dt := 1.0/60
	for side in [-1,1]:
		for pace in [7.0,10.0,13.0]:
			game._clear_restart()
			ball.reset_to_center()
			for actor in game.all_players:
				actor.reset_for_kickoff()
				actor.position = Vector3(8,0,8)
			p.position = Vector3.ZERO
			p.rotation.y = 0
			p._facing_dir = Vector3.FORWARD
			p.current_stamina = 100
			left.position = Vector3(-0.95,0,0.27)
			right.position = Vector3(0.95,0,0.27)
			ball.position = Vector3(side*0.21,ball.BALL_RADIUS,-3.4)
			ball.kick(Vector3.BACK*pace,passer)
			ball.intended_receiver = p
			ball.pass_window = 1.25
			for tick in 65:
				_step(p,PlayerCommand.new(),dt)
				ball._physics_process(dt)
				if ball.owner_player:
					break
			if ball.owner_player!=p:
				continue
			received+=1
			for tick in 84:
				var cmd := PlayerCommand.new()
				cmd.move_dir = Vector2.UP*0.34
				cmd.aim_dir = Vector3.FORWARD
				left.position = p.position+Vector3(-0.90,0,0.40)
				right.position = p.position+Vector3(0.90,0,0.40)
				if tick==72:
					cmd.skill_dash = true
					cmd.move_dir = Vector2(side,-1).normalized()
					cmd.aim_dir = Vector3(side,0,-1).normalized()
				_step(p,cmd,dt)
				ball._physics_process(dt)
				if tick==72 and p._cut.x*side>0.5:
					cuts+=1
				if ball.owner_player!=p:
					break
			if ball.owner_player!=p:
				print("SK311 lost at ",p.position," ball ",ball.position," delta ",p.get_process_delta_time())
			if ball.owner_player==p and p.position.z < -0.6 and ball.steal_immunity<=0 and p.blocks_tackle_from(p.position+p.global_basis.z) and not p.blocks_tackle_from(ball.position):
				held+=1
			# A marker in the lane must still be able to intercept a targeted pass.
			ball.reset_to_center()
			left.reset_for_kickoff()
			left.position = Vector3.ZERO
			left.rotation.y = 0
			left._facing_dir = Vector3.FORWARD
			p.position = Vector3(0,0,2)
			right.position = Vector3(4,0,4)
			ball.position = Vector3(0.12*side,ball.BALL_RADIUS,-2.0)
			ball.kick(Vector3.BACK*pace,passer)
			ball.intended_receiver = p
			ball.pass_window = 1.0
			for tick in 36:
				_step(left,PlayerCommand.new(),dt)
				ball._physics_process(dt)
				if ball.owner_player:
					break
			if ball.owner_player==left:
				intercepted+=1
	print("SK311 received ",received," held ",held," cuts ",cuts," intercepted ",intercepted)
	return 0 if received==6 and held==6 and cuts==6 and intercepted==6 else 1
