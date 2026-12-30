extends SceneTree

func _initialize() -> void:
	run.call_deferred()

var ended := false

func run() -> void:
	# Full-time results update the active profile. Require a disposable data path.
	if not "sk29-" in OS.get_user_data_dir():
		print("Use a temporary APPDATA directory named sk29-<id>")
		quit(2)
		return
	var gm: Variant = root.get_node("GameManager")
	# Match results may reapply settings. Mute the disposable profile for both halves.
	root.get_node("ProfileManager").update_settings({"sfx_enabled": false})
	if OS.has_environment("SK_HALF_SECONDS"):
		gm.offline_half_seconds = clampi(int(OS.get_environment("SK_HALF_SECONDS")),30,2700)
	print("Half seconds ",gm.offline_half_seconds)
	gm.team_size = int(OS.get_environment("SK_SIZE")) if OS.has_environment("SK_SIZE") else 5
	root.get_node("EventBus").match_ended.connect(func(_a,_b): ended=true)
	var batch := OS.get_environment("SK_BATCH")=="1"
	var trial := OS.get_environment("SK_VARIANT")
	var regulation_only := batch or trial != ""
	print("Variant ",trial," batch ",batch)
	for side in 2:
		ended = false
		var match_seed := int(OS.get_environment("SK_SEED")) if OS.has_environment("SK_SEED") else 290
		seed(match_seed)
		print("Seed ", match_seed)
		change_scene_to_file("res://levels/MainMatch.tscn")
		await scene_changed
		var game: Variant = current_scene
		var human: Variant = game.human_player
		human.is_human = false
		game.ai_brains.append(game.slot_to_brain[human.net_slot_id])
		game.ai_brains.sort_custom(func(a,b): return a.slot_index<b.slot_index)
		human.apply_appearance({"height_scale":1.0,"build_scale":1.0})
		game.human_player = null
		if trial == "order":
			# Reverse which team acts first, retaining role order within each team.
			game.ai_brains.sort_custom(func(a,b): return (a.slot_index+gm.team_size)%(2*gm.team_size)<(b.slot_index+gm.team_size)%(2*gm.team_size))
		if trial == "kits":
			for actor in game.all_players:
				actor.kit_materials = game.team_materials[1-actor.team]
				actor._apply_team_color_to_model()
		game.red_tactics.rival_style = 0
		for p in game.all_players:
			p.stats = PlayerStats.new()
			if batch:
				# CPU trials keep command execution, boot checks and 60 Hz ball physics.
				p.set_physics_process(false)
				p._visuals.process_mode = Node.PROCESS_MODE_DISABLED
		await physics_frame
		game._opening_team = side
		game._kickoff_team = side
		game._reset_positions_for_kickoff()
		# Cosmetic randomness alone can reproduce the same match. Vary the
		# initial decision phase equally for corresponding slots on both teams.
		if match_seed != 290:
			var rng := RandomNumberGenerator.new()
			rng.seed = match_seed
			for slot in gm.team_size:
				var phase := rng.randf_range(0.0, game.ai_brains[0].DECISION_INTERVAL)
				game.slot_to_brain[slot]._decision_timer = phase
				game.slot_to_brain[slot + gm.team_size]._decision_timer = phase
		var metrics: Variant = game.metrics
		var control := [0,0]
		var entries := [0,0]
		var danger := [0,0]
		var last_zone := [0,0]
		var previous := 1
		var half_seen := false
		var last_owner: Node3D
		var previous_owner: Node3D
		var received_at := 0
		var returns := [0,0]
		var triangles := [0,0]
		for tick in 48000:
			await physics_frame
			if regulation_only and gm.current_half>2:
				ended = true
			if ended:
				break
			if previous!=gm.current_half and gm.current_half==2:
				previous = gm.current_half
				half_seen = true
				if game._kickoff_team != 1-side:
					print("FAIL second half kickoff")
					quit(1)
					return
				print("Half ",side," ",gm.score_blue,"-",gm.score_red)
			if gm.is_match_active and game.ball.owner_player!=null:
				var side_id: int = game.ball.owner_player.team
				control[side_id]+=1
				var holder: Node3D = game.ball.owner_player
				if holder!=last_owner:
					if last_owner and holder.team==last_owner.team and game.ball.last_kicker==last_owner:
						if previous_owner and tick-received_at<=110:
							if previous_owner==holder:
								returns[side_id]+=1
							else:
								triangles[side_id]+=1
						previous_owner=last_owner
					else:
						previous_owner=null
					last_owner=holder
					received_at=tick
				var left: float = gm.get_pitch_length()*0.5-game.ball.position.z*gm.get_attack_dir_z(side_id)
				var zone := 2 if left<13 and absf(game.ball.position.x)<7 else (1 if left<gm.get_pitch_length()/3.0 else 0)
				if zone>=1 and last_zone[side_id]==0:
					entries[side_id]+=1
				if zone==2 and last_zone[side_id]<2:
					danger[side_id]+=1
				last_zone[side_id]=zone
				last_zone[1-side_id]=0
		print("LINKS returns ",returns," third ",triangles)
		print("ZONES ",entries," danger ",danger)
		var shots := [0,0]
		var passes := [0,0]
		for p in game.all_players:
			shots[p.team]+=p.shot_attempts
			passes[p.team]+=p.passes_played
		print("OUTCOMES ",JSON.stringify(game.ball.shot_totals))
		print("METRICS ",JSON.stringify(metrics.report()))
		print("MATCH ",gm.team_size," start ",side," goals ",gm.score_blue,"-",gm.score_red," shots ",shots," passes ",passes," control ",control)
		print("FINAL half ",gm.current_half," penalties ",gm.penalties_blue,"-",gm.penalties_red," ended ",ended)
		if metrics.shots.size() != shots[0]+shots[1]:
			print("FAIL incomplete shot report")
			quit(1)
			return
		if not ended or not half_seen or control.min()<=0 or (not regulation_only and shots[0]+shots[1]==0):
			quit(1)
			return
	current_scene.queue_free()
	await process_frame
	await create_timer(1.2).timeout
	quit(0)
