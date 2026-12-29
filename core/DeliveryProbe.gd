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
		if size==5:
			failures+=_check_five_defence(game)
		failures+=_check_runs(game)
		if size>=7:
			failures+=_check_recovery(game)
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

static func _step(actor: Variant, cmd: PlayerCommand, dt: float) -> void:
	# Use the match integrator for these fixed-step fixtures. move_and_slide
	# would read the scene-loading frame duration on every simulated tick.
	actor.apply_command(cmd,dt,true)
	actor.commit_motion(dt,Vector2(11,19) if actor.role=="GK" else Vector2(10,16))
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

# Exercise the same two goal directions on Android and desktop.
static func _check_five_defence(game: Variant) -> int:
	var failed := 0
	var ball = game.ball
	game._clear_restart()
	for tactics in [game.blue_tactics,game.red_tactics]:
		var forward := Vector3.BACK*float(tactics.get_attack_dir_z())
		var goal := Vector3.BACK*float(tactics.get_own_goal_z())
		var keeper = tactics.teammates[0]
		var back = tactics.teammates[1]
		for mate in tactics.teammates:
			if mate.role=="GK":
				keeper=mate
			elif mate.role=="DEF":
				back=mate
		var rival = tactics.opponents[1]
		var ai = game.slot_to_brain[keeper.net_slot_id]
		var defender = game.slot_to_brain[back.net_slot_id]
		tactics.presser_player=null
		tactics.cover=back
		tactics.attacking=false
		tactics.marker=null
		tactics.runs.clear()
		back.reset_for_kickoff()
		back.current_stamina=100
		for side in [-1,1]:
			ball.reset_to_center()
			ball.position=goal+forward*9.0+Vector3.RIGHT*side*4.0
			rival.position=ball.position
			ball.owner_player=rival
			back.position=goal+forward*14.0
			defender._make_decision()
			var anchor: Vector3=defender._desired_target-goal
			if not defender._want_sprint or anchor.dot(forward)>=9 or absf(anchor.x*9-anchor.dot(forward)*side*4)>0.1:
				print("SK312 cover failed ",anchor)
				failed+=1
			keeper.reset_for_kickoff()
			keeper.position=goal+forward*1.3
			ball.position=goal+forward*7.0+Vector3.UP*0.2
			ball.kick(-forward*20.0+Vector3.UP*3.0,rival,false,side)
			ai._decide_gk(false,ball.position,keeper.position)
			if ai._desired_target.x*side*forward.z<=0:
				print("SK312 curve failed ",ai._desired_target)
				failed+=1
			ball.reset_to_center()
			ball.owner_player=rival
			ball.position=goal+forward*4.5
			rival.velocity=Vector3.ZERO
			ai._decide_gk(false,ball.position,keeper.position)
			if (ai._desired_target-goal).dot(forward)>2.56:
				print("SK312 keeper overcommitted")
				failed+=1
			# A real central strike must be stopped by glove or body contact.
			ball.reset_to_center()
			keeper.reset_for_kickoff()
			keeper.position=goal+forward*1.25
			keeper.velocity=Vector3.ZERO
			keeper._facing_dir=forward
			keeper.rotation.y=atan2(-forward.x,-forward.z)
			ai.reset_steering()
			ball.position=goal+forward*10.0+Vector3.UP*0.13+Vector3.RIGHT*side
			rival.position=ball.position
			ball.owner_player=rival
			var dt := 1.0/60.0
			for tick in 30:
				_step(keeper,ai.compute_command(dt),dt)
			var strike: Vector3=(goal-ball.position).slide(Vector3.UP).normalized()*21
			ball.kick(strike+Vector3.UP*3.8,rival)
			var caught := false
			for tick in 40:
				_step(keeper,ai.compute_command(dt),dt)
				ball._physics_process(dt)
				if ball.owner_player==keeper or ball.last_kicker==keeper:
					caught=true
					break
				if (ball.position-goal).dot(forward)<0.3:
					break
			if not caught:
				failed+=1
				print("SK312 missed central shot ",side," ",goal)
	print("SK312 defence checks 16 failures ",failed)
	return failed

static func _check_runs(game: Variant) -> int:
	var failed := 0
	var ball = game.ball
	game._clear_restart()
	for t in [game.blue_tactics,game.red_tactics]:
		var attackers: Array = []
		for actor in game.all_players:
			actor.reset_for_kickoff()
			actor.position=Vector3(0,0,-14*t.get_attack_dir_z())
			actor.velocity=Vector3.ZERO
			actor.current_stamina=100
			if actor.team==t.team and actor.role in ["MID","FWD"] and actor.get_meta("sub_role","")!="CDM":
				if actor.is_human:
					attackers.push_front(actor)
				else:
					attackers.append(actor)
		if attackers.size()<3:
			failed+=1
			continue
		var a=attackers[0]
		var b=attackers[1]
		var c=attackers[2]
		var blocker=t.opponents[1]
		var forward := Vector3.BACK*float(t.get_attack_dir_z())
		for side in [-1,1]:
			t._on_kickoff_reset()
			ball.reset_to_center()
			a.position=forward*2+Vector3.RIGHT*side*3
			b.position=forward*4
			c.position=forward*6-Vector3.RIGHT*side*4
			blocker.position=forward*9.2+Vector3.RIGHT*side*4
			ball.position=a.position
			ball.kick(a.position.direction_to(b.position)*10,a)
			ball.intended_receiver=b
			t._track_pass(0.016)
			if not t.runs.has(a) or not t.runs.has(c):
				failed+=1
				print("SK313 missing runner ",a.role,b.role,c.role)
				continue
			var spot: Vector3=t.runs[a]
			if spot.distance_to(blocker.position)<1.5 or spot.distance_to(t.runs[c])<3.99 or (spot-b.position).dot(forward)<=0:
				failed+=1
				print("SK313 spacing ",spot,t.runs[c])
			a.position=spot
			ball.owner_player=b
			ball.position=b.position
			ball.intended_receiver=null
			blocker.position=-forward*12
			if t.combination_score(b,a)<8:
				failed+=1
				print("SK313 missed open return")
			blocker.position=b.position.lerp(spot,0.5)
			if t.combination_score(b,a)>0:
				failed+=1
				print("SK313 forced return")
			ball.owner_player=blocker
			t._track_pass(0.016)
			if not t.runs.is_empty():
				failed+=1
				print("SK313 stale run")
	print("SK313 attack failures ",failed)
	return failed

static func _check_recovery(game: Variant) -> int:
	var failed := 0
	var ball = game.ball
	for t in [game.blue_tactics,game.red_tactics]:
		var forward := Vector3.BACK*float(t.get_attack_dir_z())
		var goal := Vector3.BACK*float(t.get_own_goal_z())
		var backs: Array = []
		var mids: Array = []
		var rivals: Array = []
		for p in t.teammates:
			if not p.is_human and p.role=="DEF":
				backs.append(p)
			if not p.is_human and p.role=="MID":
				mids.append(p)
		for p in t.opponents:
			if p.role!="GK":
				rivals.append(p)
		if backs.size()<2 or mids.size()<2:
			print("SK314 lineup ",backs.size(),mids.size())
			failed+=1
			continue
		for side in [-1,1]:
			t._on_kickoff_reset()
			ball.reset_to_center()
			for p in game.all_players:
				p.reset_for_kickoff()
				p.position=Vector3.ZERO
				p.current_stamina=100
				p.velocity=Vector3.ZERO
			var lateral: Vector3 = Vector3.RIGHT*side
			backs[0].position=goal+forward*12+lateral*6
			backs[1].position=goal+forward*10-lateral*3
			mids[0].position=goal+forward*14+lateral*2
			mids[1].position=goal+forward*13-lateral*4
			rivals[0].position=goal+forward*16+lateral*7
			rivals[1].position=goal+forward*10+lateral*2
			rivals[1].velocity=-forward*4
			rivals[2].position=goal+forward*10-lateral*4
			ball.position=rivals[0].position
			ball.owner_player=rivals[0]
			t.attacking=true
			t.presser_player=backs[0]
			t._assign_unit(ball.position)
			t._organise_defence(ball.position)
			var expected := 2 if t.teammates.size()==11 else 1
			if t.recovery_left<=0 or not t.organising or t.assignments.size()!=expected or not t.assignments.has(rivals[1]):
				print("SK314 assignment ",t.assignments.size()," need ",expected)
				failed+=1
			var taken: Array = []
			for rival in t.assignments:
				var marker=t.assignments[rival]
				var anchor: Vector3=t.get_formation_anchor(marker)
				if marker in taken or marker==t.cover or marker==t.presser_player or marker.is_human or (anchor-rival.position).dot(forward)>=0:
					print("SK314 invalid marker")
					failed+=1
				taken.append(marker)
			var free := 0
			for back in backs:
				if back in taken or back==t.presser_player:
					continue
				free+=1
				if (t.get_formation_anchor(back)-ball.position).dot(forward)>=0:
					failed+=1
			if free==0:
				failed+=1
			var original=t.assignments.get(rivals[1])
			rivals[1].position+=lateral*0.1
			t._organise_defence(ball.position)
			if original!=t.assignments.get(rivals[1]):
				failed+=1
			ball.owner_player=mids[0]
			t._assign_unit(ball.position)
			t._organise_defence(ball.position)
			if t.organising or not t.assignments.is_empty() or t.recovery_left>0:
				failed+=1
	print("SK314 transition failures ",failed)
	return failed
