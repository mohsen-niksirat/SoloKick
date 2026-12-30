extends SceneTree

var failures := 0

func _initialize():
	run.call_deferred()

func check(ok, label):
	if not ok:
		print("FAIL ",label)
		failures += 1

func run():
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm = root.get_node("GameManager")
	for size in [5,7,11]:
		gm.team_size = size
		change_scene_to_file("res://levels/MainMatch.tscn")
		await scene_changed
		var game = current_scene
		var p = game.human_player
		var b = game.ball
		var dt := 1.0/60
		game.set_physics_process(false)
		b.set_physics_process(false)
		await physics_frame
		game._kickoff_team = p.team
		game._last_kickoff_frame = -1
		game._reset_positions_for_kickoff()
		root.get_node("AudioManager").set_sfx_enabled(false)
		print(size," role ",p.role," taker ",game._center_player == p)
		game.touch_controls._queued_pass = true
		game._countdown_timer = dt
		game._physics_process(dt)
		check(b.restart_frozen and b.owner_player == game._center_player,"protected center")
		game._physics_process(dt)
		check(not b.restart_frozen and b.intended_receiver != null and b.velocity.length()>1,"queued pass")
		game._last_kickoff_frame = -1
		game._reset_positions_for_kickoff()
		game._countdown_timer = dt
		game._physics_process(dt)
		for i in 90:
			game._physics_process(dt)
		check(b.restart_frozen and b.owner_player == p,"idle player protected")
		game.restart_left = dt
		game._physics_process(dt)
		check(b.intended_receiver != null and not b.restart_frozen,"idle support pass")
		game._kickoff_team = 1-p.team
		game._last_kickoff_frame = -1
		game._reset_positions_for_kickoff()
		game._countdown_timer = dt
		game._physics_process(dt)
		check(b.owner_player != null and b.owner_player.team != p.team,"opponent start")
		for i in 29:
			game._physics_process(dt)
		check(not b.restart_frozen and b.last_kicker.team != p.team,"bot release")
		for mate in game.all_players:
			if mate != p:
				mate.position = Vector3(7,0,7)
		var teammate
		for ai in game.ai_brains:
			if ai.player_ref.team == p.team and ai.player_ref.role != "GK":
				teammate = ai
				break
		var passer = teammate.player_ref
		var tactic = teammate.tactical_brain
		var marker = tactic.opponents[1]
		p.position = Vector3(0,0,6)
		p.reset_for_kickoff()
		passer.position = Vector3.ZERO
		passer.reset_for_kickoff()
		b.reset_to_center()
		b.position.z = -0.35
		b.claim(passer)
		marker.position = Vector3(0,0,3)
		var call_cmd := PlayerCommand.new()
		call_cmd.kick_pass = true
		game._apply_human_context(call_cmd,p)
		p.apply_command(call_cmd,dt)
		check(tactic.pass_request_target == p,"touch request registered")
		teammate._make_decision()
		check(teammate._move_mode == "OPEN_PASS" and not teammate._want_pass,"sidestep blocked lane")
		marker.position = Vector3(7,0,7)
		teammate._make_decision()
		check(teammate._want_pass and passer.pass_receiver==p,"prioritize open backward request")
		check(tactic.pass_request_target==p,"keep request through windup")
		for tick in 12:
			var delivery = teammate.compute_command(dt)
			passer.apply_command(delivery,dt)
			if b.owner_player != passer:
				break
		tactic._physics_process(dt)
		check(tactic.pass_request_target==null and b.intended_receiver==p,"consume on kick")
		for tick in 78:
			p.apply_command(PlayerCommand.new(),dt)
			b._physics_process(dt)
			if b.owner_player == p:
				break
		check(b.owner_player==p,"receive requested pass without stick")
		b.reset_to_center()
		p.reset_for_kickoff()
		p.position = Vector3.ZERO
		passer.position = Vector3(7,0,7)
		b.position += Vector3.FORWARD*0.40
		b.kick(Vector3.BACK*1.0,passer)
		b.intended_receiver = p
		b.pass_window = 1
		var late_call := PlayerCommand.new()
		late_call.kick_pass = true
		game._apply_human_context(late_call,p)
		check(not late_call.kick_pass and late_call.call_pass,"call does not kick incoming pass")
		p.apply_command(late_call,dt)
		marker.position = Vector3(1.15,0,0)
		tactic.opponents[2].position = Vector3(-1.15,0,0)
		var mids := 0
		for mate in tactic.teammates:
			if mate.role=="MID":
				mate.position = Vector3(-5 if mids==0 else 5,0,3)
				mids += 1
		tactic._assign_unit(b.position)
		if size==7:
			check(tactic.outlets.size()==2,"two supporting midfielders")
			if tactic.outlets.size()==2:
				var spots = tactic.outlets.values()
				check(spots[0].x*spots[1].x<0,"support on both sides")
		var carry := PlayerCommand.new()
		carry.move_dir = Vector2.UP*0.38
		var held_crowd := 0
		for tick in 36:
			p.apply_command(carry,dt)
			b._physics_process(dt)
			if b.owner_player==p:
				held_crowd+=1
		check(held_crowd==36 and p.position.z < -0.3,str("crowd carry ",held_crowd))
		check(p.crowd_pressure>0.5 and absf(p.pressure_side)<0.1,"balanced double press")
		for mate in game.all_players:
			if mate != p:
				mate.position = Vector3(7,0,7)
		tactic._assign_unit(b.position)
		check(tactic.outlets.is_empty(),"restore formation")
		if size == 7:
			var partners = tactic.teammates.filter(func(m): return m.role == "MID")
			partners[0].position = p.position+Vector3.FORWARD*6
			partners[1].position = p.position+Vector3(3,0,-5)
			marker.position = p.position+Vector3.FORWARD*3
			check(p.find_best_pass_target(Vector3.FORWARD)==partners[1],"prefer clear outlet in aim cone")
			marker.position = Vector3(7,0,7)
			check(p.find_best_pass_target(Vector3.FORWARD)==partners[0],"use direct pass when clear")
			for partner in partners:
				partner.position = Vector3(7,0,7)
		passer.position = Vector3(7,0,7)
		for direction in [Vector3.RIGHT,Vector3.BACK,Vector3.FORWARD]:
			b.reset_to_center()
			p.position = Vector3.ZERO
			p.reset_for_kickoff()
			b.position += direction*2.1 + Vector3(0.24,0,0.12)
			b.kick(-direction*8,passer)
			b.intended_receiver = p
			b.pass_window = 1
			var initial := 0.0
			for i in 55:
				p.apply_command(PlayerCommand.new(),dt)
				initial = maxf(initial,b.steal_immunity)
				b._physics_process(dt)
			check(is_equal_approx(initial,1.15 if size==5 else (1.0 if size==7 else 0.8)),"reception time")
			check(b.owner_player == p,str(size," trap ",direction," ",b.position," ",p.position))
		for other in game.all_players:
			if other!=p:
				other.position=Vector3(7,0,7)
		p.position=Vector3.ZERO
		p.reset_for_kickoff()
		b.reset_to_center()
		b.position=p.position-p.global_basis.z*0.32+Vector3.UP*b.BALL_RADIUS
		b.claim(p)
		var back := PlayerCommand.new()
		var start: Vector3=p.position
		var reverse: Vector3=p.global_basis.z
		back.move_dir=Vector2(reverse.x,reverse.z)
		back.skill_dash=true
		p.current_stamina=100
		for tick in 20:
			p.apply_command(back,dt)
			back.skill_dash=false
			b._physics_process(dt)
			check(b.owner_player==p,"drag possession")
		check((p.position-start).dot(reverse)>0.55 and p.global_basis.z.dot(reverse)>0.9,"drag displacement")
		for tick in 80:
			p.apply_command(PlayerCommand.new(),dt)
			b._physics_process(dt)
		check(p._skill_dash_cooldown<=0,"skill available")
		var right: Vector3=p.global_basis.x
		start=p.position
		back.move_dir=Vector2(right.x,right.z)
		back.skill_dash=true
		for tick in 24:
			p.apply_command(back,dt)
			back.skill_dash=false
			b._physics_process(dt)
		print("exit ",p.position-start," axis ",right," owner ",b.owner_player==p)
		check(b.owner_player==p and (p.position-start).dot(right)>0.35,"side exit")
		check(not p._feint and p._drag_dir.is_zero_approx(),"skill reset")
		b.reset_to_center()
		p.position = Vector3.ZERO
		p.reset_for_kickoff()
		b.position.x = 1.4
		for i in 55:
			p.apply_command(PlayerCommand.new(),dt)
			b._physics_process(dt)
		check(b.owner_player == p,"loose pickup")
		check(p.blocks_tackle_from(p.position-Vector3.RIGHT),"rear shield")
		check(not p.blocks_tackle_from(p.position+Vector3.RIGHT),"exposed front")
		var move := PlayerCommand.new()
		move.move_dir = Vector2.LEFT
		for i in 60:
			p.apply_command(move,dt)
			b._physics_process(dt)
		check(b.owner_player == p and p.position.x < -0.4,str("carry after turn ",p.position,b.position))
		var tested := false
		for brain in game.ai_brains:
			var defender = brain.player_ref
			if defender.team == p.team or defender.role == "GK":
				continue
			defender.position = b.position + Vector3.RIGHT*1.3
			b.steal_immunity = 0.5
			brain._decision_timer = 1
			brain._move_mode = "PRESS"
			brain._want_sprint = true
			brain._want_tackle = true
			var press = brain.compute_command(dt)
			check(press.tackle == (size == 11),"pressure by format")
			check(size == 11 or not press.sprint,"controlled approach")
			tested = true
			break
		check(tested,"defender selected")
		b.reset_to_center()
		b.position.x = 1
		p.position = Vector3.ZERO
		check(p._receive_step(Vector3.LEFT)==Vector3.LEFT,"override")
		b.velocity = Vector3.LEFT*27
		check(p._receive_step(Vector3.ZERO)==Vector3.ZERO,"power shot")
	current_scene.queue_free()
	await process_frame
	await process_frame
	print("First touch failures ",failures)
	quit(int(failures>0))
