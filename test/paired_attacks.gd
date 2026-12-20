extends SceneTree
## Fixed-duration mirrored attacks. Use a fresh user data directory.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var gm: Variant = root.get_node("GameManager")
	root.get_node("AudioManager").set_sfx_enabled(false)
	gm.team_size = int(OS.get_environment("SK_SIZE")) if OS.has_environment("SK_SIZE") else 5
	var pairs := int(OS.get_environment("SK_PAIRS")) if OS.has_environment("SK_PAIRS") else 30
	var ticks := int(OS.get_environment("SK_TICKS")) if OS.has_environment("SK_TICKS") else 900
	var totals := [0,0]
	var offset := int(OS.get_environment("SK_FIRST_TRIAL"))
	for trial in range(offset,offset+pairs):
		for side in 2:
			seed(26100 + trial)
			change_scene_to_file("res://levels/MainMatch.tscn")
			await scene_changed
			var game: Variant = current_scene
			var human: Variant = game.human_player
			human.is_human = false
			game.ai_brains.append(game.slot_to_brain[human.net_slot_id])
			game.ai_brains.sort_custom(func(a,b): return a.slot_index<b.slot_index)
			human.apply_appearance({"height_scale":1.0,"build_scale":1.0})
			game.red_tactics.rival_style = 0
			game.human_player = null
			# Always align the first possession with the side being evaluated.
			await physics_frame
			game._kickoff_team = side
			game._reset_positions_for_kickoff()
			var teams := [game.blue_players,game.red_players]
			var dir: float = gm.get_attack_dir_z(side)
			var rng := RandomNumberGenerator.new()
			rng.seed = 1049 + trial
			for squad in 2:
				for p in teams[side ^ squad]:
					p.current_stamina = 100
					p.position = game.kickoff_positions[p]
					p.position.x += rng.randf_range(-0.8,0.8)*dir
					p.position.z += rng.randf_range(-0.65,0.65)*dir
					p.stats = PlayerStats.new()
					p.stats.speed = rng.randi_range(45,55)
					p.stats.shot = rng.randi_range(45,55)
			var start: Variant = teams[side][[1,gm.team_size-3,gm.team_size-2,gm.team_size-1][trial%4]]
			start.position.z = dir * rng.randf_range(-6.5,1.0)
			start.position.x = dir * rng.randf_range(-6,6)
			game.ball.position = start.position + Vector3(0.10*dir,game.ball.BALL_RADIUS,0.40*dir)
			game.ball.claim(start)
			game._countdown_active = false
			gm.is_match_active = true
			gm.match_time_left = 600
			var last: Variant = start
			var completed := [0,0]
			var giveaways := [0,0]
			var line := [0.0,0.0]
			var entries := [0,0]
			var previous := [false,false]
			var heat := [[0,0,0],[0,0,0]]
			var controlled := [0,0]
			var chances := [0,0]
			var dangerous := [false,false]
			var steps := 0
			var impact := [0,0]
			var finishes: Array = []
			var grid := [PackedInt32Array(),PackedInt32Array()]
			for bins in grid:
				bins.resize(48)
			var trace: Array = []
			for tick in ticks:
				await physics_frame
				if gm.score_blue + gm.score_red > 0:
					break
				if not gm.is_match_active:
					continue
				steps += 1
				for t in 2:
					line[t] += teams[t][1].position.z * gm.get_attack_dir_z(t)
				if OS.has_environment("SK_TRACE") and tick%6==0:
					var frame: Array = []
					for player in game.all_players:
						frame.append([snappedf(player.position.x,0.1),snappedf(player.position.z,0.1)])
					frame.append([snappedf(game.ball.position.x,0.1),snappedf(game.ball.position.z,0.1)])
					trace.append(frame)
				var shooter: Variant = game.ball.last_kicker
				if is_instance_valid(shooter):
					var count := 0
					for member in teams[shooter.team]:
						count += member.shot_attempts
					if count > impact[shooter.team]:
						impact[shooter.team] = count
						var aim := Vector3(0,0,gm.get_attack_dir_z(shooter.team)*gm.get_pitch_length()*0.5)
						var closest := INF
						for defender in teams[1-shooter.team]:
							closest = minf(closest,shooter.position.distance_to(defender.position))
						finishes.append([shooter.team,tick,snappedf(shooter.position.distance_to(aim),0.1),snappedf(closest,0.1)])
				var owner: Variant = game.ball.owner_player
				if owner == null:
					continue
				var t: int = owner.team
				var depth: float = owner.position.z * gm.get_attack_dir_z(t)
				var zone := clampi(floori(1.5 + 3.0 * depth / gm.get_pitch_length()),0,2)
				var in_range: bool = depth > gm.get_pitch_length()*0.5 - 9.0 and absf(owner.position.x) < 5.5
				if in_range and not dangerous[t]:
					chances[t] += 1
				dangerous[t] = in_range
				dangerous[1-t] = false
				var col := clampi(floori(3.0 - owner.position.x * gm.get_attack_dir_z(t) * 6.0 / gm.get_pitch_width()),0,5)
				var row := clampi(floori(4.0 + depth*8.0/gm.get_pitch_length()),0,7)
				grid[t][row*6+col] += 1
				heat[t][zone] += 1
				controlled[t] += 1
				if zone == 2 and not previous[t]:
					entries[t] += 1
				previous[t] = zone == 2
				if last != owner:
					if last.team == t:
						completed[t] += 1
					else:
						giveaways[last.team] += 1
						previous[last.team] = false
					last = owner
			var shots := [0,0]
			var passes := [0,0]
			for p in game.all_players:
				shots[p.team] += p.shot_attempts
				passes[p.team] += p.passes_played
			for t in 2:
				line[t] /= maxi(steps,1)
				totals[t] += shots[t]
			if not trace.is_empty():
				var folder := OS.get_environment("SK_TRACE")
				var file := FileAccess.open(folder.path_join("trace-%d-%d-%d.json" % [gm.team_size,trial,side]),FileAccess.WRITE)
				if not file:
					quit(2)
					return
				file.store_string(JSON.stringify({"size":gm.team_size,"width":gm.get_pitch_width(),"length":gm.get_pitch_length(),"frames":trace,"shots":finishes,"grid":grid}))
				file.close()
			print("PAIR ",JSON.stringify({"trial":trial,"start":side,"size":gm.team_size,"steps":steps,"goal":[gm.score_blue,gm.score_red],"shots":shots,"finishes":finishes,"grid":grid,"passes":passes,"links":completed,"lost":giveaways,"line":line,"chances":chances,"entries":entries,"zones":heat,"control":controlled}))
			Engine.time_scale = 1.0
	print("TOTAL ",totals)
	quit(0 if pairs < 10 or totals.min() > 0 else 1)
