extends SceneTree
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	if not ok:
		print("FAIL ",label)
		failures += 1

func run():
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm = root.get_node("GameManager")
	gm.team_size = 11
	root.get_node("AudioManager").set_sfx_enabled(false)
	var reference := []
	for variant in ["normal","decision","movement"]:
		seed(311)
		change_scene_to_file("res://levels/MainMatch.tscn")
		await scene_changed
		var game = current_scene
		game.set_physics_process(false)
		game.ball.set_physics_process(false)
		await physics_frame
		var a = game.blue_players.back()
		var b = game.red_players.back()
		a.is_human = false
		game.human_player = null
		var bots = [game.slot_to_brain[a.net_slot_id],game.slot_to_brain[b.net_slot_id]]
		for actor in [a,b]:
			actor.stats = PlayerStats.new()
			actor.apply_appearance({"height_scale":1.0,"build_scale":1.0})
		for near_side in 2:
			game.ball.reset_to_center()
			for brain in bots:
				var p = brain.player_ref
				p.reset_for_kickoff()
				p.position = Vector3(0,0,(0.28 if p.team==near_side else 0.43)*(1 if p.team==0 else -1))
				brain.reset_steering()
				brain.tactical_brain.presser_player = p
			var cmds := {}
			for i in 2:
				var ai = bots[1-i if variant=="decision" else i]
				var cmd = ai.compute_command(1.0/60)
				cmds[ai.player_ref] = cmd
			var intent := [cmds[a].move_dir,cmds[b].move_dir,cmds[a].tackle,cmds[b].tackle]
			# Hold both players still so only reach and collision response decide the duel.
			for p in [a,b]:
				cmds[p] = PlayerCommand.new()
			var order := [b,a] if variant=="movement" else [a,b]
			for p in order:
				p.apply_command(cmds[p],1.0/60,true)
			game._commit_players(order,1.0/60)
			var winner = game.ball.owner_player.team if game.ball.owner_player else -1
			var state := [intent,a.position,b.position,winner]
			print(variant," near ",near_side," winner ",winner," pos ",a.position,b.position)
			if variant=="normal":
				reference.append(state)
			else:
				check(reference[near_side]==state,variant+" order")
			check(winner==near_side,"closest eligible boot")
		var ties := []
		for tick in 2:
			game.ball.reset_to_center()
			for p in [a,b]:
				p.reset_for_kickoff()
				p.position = Vector3(0,0,0.35 if p==a else -0.35)
				p.apply_command(PlayerCommand.new(),1.0/60,true)
			game._commit_players([b,a],1.0/60)
			ties.append(game.ball.owner_player.team if game.ball.owner_player else -1)
		check(ties.has(0) and ties.has(1),"equal distance rotates priority")
		game.ball.reset_to_center()
		for p in [a,b]:
			p.reset_for_kickoff()
			p.position = Vector3(0,0,0.30 if p==a else -0.42)
			if p==a:
				p.rotation.y = PI
				p._facing_dir = Vector3.BACK
			p.apply_command(PlayerCommand.new(),1.0/60,true)
		game._commit_players([a,b],1.0/60)
		check(game.ball.owner_player==b,"wrong-facing nearer player cannot claim")
		var group = game.blue_tactics
		var pivot = game.blue_players[5]
		for opponent in game.red_players:
			opponent.position = Vector3(12,0,15)
			opponent.velocity = Vector3.ZERO
		var marker = game.red_players[1]
		var origin := Vector3.ZERO
		var target := Vector3(0,0,-12)
		check(group._pivot_lane_open(origin,target),"unmarked pivot")
		marker.position = Vector3(1.3,0,-9)
		check(not group._pivot_lane_open(origin,target),"late interception")
		marker.position.z = -1
		check(group._pivot_lane_open(origin,target),"pass beats early marker")
		marker.position = Vector3(2.45,0,-9)
		marker.velocity = Vector3.LEFT*4
		check(not group._pivot_lane_open(origin,target),"inward run")
		marker.velocity = Vector3.RIGHT*4
		check(group._pivot_lane_open(origin,target),"retreating defender")
		bots.clear()
		for near in [a,b]:
			near.reset_for_kickoff()
		game.ball.reset_to_center()
		game.ball.owner_player = a
		a.position = origin
		pivot.position = target
		pivot.velocity = Vector3.ZERO
		group.teammates = [a,pivot]
		check(group.get_best_pass_target(a)==pivot,"safe pivot pass")
		marker.velocity = Vector3.LEFT*4
		check(group.get_best_pass_target(a)==null,"carrier rejects closing lane")
	print("Contact order failures ",failures)
	quit(int(failures>0))
