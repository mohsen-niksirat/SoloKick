extends SceneTree
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, title: String) -> void:
	print("PASS " if ok else "FAIL ", title)
	failed = failed or not ok

func run() -> void:
	# A fixed-step test may finish before the audio thread drains its kick sample.
	root.get_node("AudioManager").set_sfx_enabled(false)
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(2.3,1.1,0.8)
	camera.look_at(Vector3(0,0.87,-0.1))
	camera.fov = 48
	var light := DirectionalLight3D.new()
	world.add_child(light)
	light.rotation_degrees = Vector3(-55,50,0)
	var ball: Variant = load("res://entities/ball/Ball.tscn").instantiate()
	world.add_child(ball)
	ball.set_physics_process(false)
	var player: Variant = load("res://entities/player/Player.tscn").instantiate()
	player.is_human = true
	player.ball_ref = ball
	world.add_child(player)
	player.set_physics_process(false)
	player.apply_appearance({"custom_model_id":""})
	check(player._is_striker(), "default striker")
	for skin in ["king_football_player","skins/atlas_fc","skins/striker_001","skins/pro_001","skins/studio_001"]:
		player.apply_appearance({"custom_model_id":"res://assets/models/"+skin+".glb"})
		player.reset_for_kickoff()
		ball.reset_to_center()
		await process_frame
		await process_frame
		if skin.ends_with("pro_001") or skin.ends_with("studio_001"):
			check(player._anim_run == "Anim_Running_Forward" and player._anim_kick == "Anim_Shot", "pro motion")
			for key in ["foot_l","foot_r"]:
				var rig: Skeleton3D = player._skeleton
				var foot: Vector3 = rig.global_transform * rig.get_bone_global_pose(rig.find_bone(key)).origin
				check(absf(foot.y) < 0.2, "pro ankle near ground")
		if skin.ends_with("striker_001"):
			var rig: Skeleton3D = player._skeleton
			check(player._anim_run == "Sprint" and player._anim_walk == "Jog", "striker locomotion")
			for key in ["Foot_L","Foot_R"]:
				var foot: Vector3 = rig.global_transform * rig.get_bone_global_pose(rig.find_bone(key)).origin
				check(absf(foot.y) < 0.2, "striker ankle near ground")
		check(player._boot != null and player._boot.chains.size() == 2,skin + " both legs found")
		ball.position.z = -0.93
		var cmd := PlayerCommand.new()
		cmd.kick_shoot = true
		cmd.aim_dir = Vector3.FORWARD
		player.apply_command(cmd,1.0/60)
		cmd.kick_shoot = false
		for i in 22:
			player.apply_command(cmd,1.0/60)
		check(ball.velocity.is_zero_approx() and ball.owner_player == null, "no remote strike")
		ball.position = Vector3(0.10,ball.BALL_RADIUS,-0.40)
		cmd.kick_shoot = true
		player.apply_command(cmd,1.0/60)
		check(ball.owner_player == player and ball.velocity.is_zero_approx(), "trap")
		cmd.kick_shoot = false
		for i in 5:
			player.apply_command(cmd,1.0/60)
		check(ball.velocity.z < -15 and ball.owner_player == null, "impact")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_environment("TEMP")+"/SoloKick250/"+skin.get_file()+".png")
		ball.reset_to_center()
		ball.position.z = -0.42
		player.reset_for_kickoff()
		cmd.move_dir = Vector2(0,-1)
		var count: int = player.touches
		var held := 0
		for i in 90:
			await physics_frame
			player._physics_process(1.0/60)
			player.apply_command(cmd,1.0/60)
			ball._physics_process(1.0/60)
			if ball.owner_player == player:
				held += 1
		print("dribble ",skin," contacts ",player.touches-count," held ",held," gap ",ball.position.distance_to(player.position))
		check(held >= 65 and player.touches-count < 45 and player.touches-count > 3,"discrete dribble")
		cmd.move_dir = Vector2.ZERO
		for i in 25:
			await physics_frame
			player._physics_process(1.0/60)
			player.apply_command(cmd,1.0/60)
			ball._physics_process(1.0/60)
		print("stop ",ball.velocity.length()," gap ",ball.position.distance_to(player.position))
		check(ball.owner_player == player and ball.velocity.length() < 0.1, "cushioned stop")
		for i in 35:
			await physics_frame
			cmd.move_dir = Vector2(0,-1).rotated(i*0.025)
			player.apply_command(cmd,1.0/60)
			ball._physics_process(1.0/60)
		check(ball.owner_player == player, "curved carry")
		check(player._boot.arms.size()==2,"both arms mapped")
		if player._boot.arms.size()==2:
			var rig: Skeleton3D = player._skeleton
			var hand: int = player._boot.arms[0][2]
			player._boot.stride = 1.0
			player._boot.phase = PI*0.5
			player._boot._balance(rig)
			var forward := rig.to_global(rig.get_bone_global_pose(hand).origin)
			player._boot.phase += PI
			player._boot._balance(rig)
			var back := rig.to_global(rig.get_bone_global_pose(hand).origin)
			check(forward.distance_to(back)>0.15,"hand swings over 15 cm")
		cmd.move_dir = -cmd.move_dir
		for i in 40:
			await physics_frame
			player._physics_process(1.0/60)
			player.apply_command(cmd,1.0/60)
			ball._physics_process(1.0/60)
		check(ball.owner_player == player,"reverse carry")
		cmd.aim_dir = Vector3(0.3,0,1).normalized()
		cmd.kick_shoot = true
		for i in 9:
			await physics_frame
			player._physics_process(1.0/60)
			player.apply_command(cmd,1.0/60)
			cmd.kick_shoot = false
			ball._physics_process(1.0/60)
		check(ball.velocity.length() > 15 and ball.last_kicker == player, "running shot")
		check(Vector3(ball.velocity.x,0,ball.velocity.z).normalized().dot(cmd.aim_dir)>0.9999,"manual backward shot")
		player.position = Vector3.ZERO
	var mate: Variant = load("res://entities/player/Player.tscn").instantiate()
	var defender: Variant = load("res://entities/player/Player.tscn").instantiate()
	for p in [mate,defender]:
		p.ball_ref = ball
		world.add_child(p)
		p.set_physics_process(false)
		p.apply_appearance({"custom_model_id":"res://assets/models/skins/atlas_fc.glb"})
		p.rotation.y = PI
	mate.team = player.team
	defender.team = 1-player.team
	player.all_players_ref = [player,mate,defender]
	await process_frame
	await process_frame
	mate.position = Vector3(5,0,4)
	for side in [-1.0,1.0]:
		player.position = Vector3.ZERO
		player.reset_for_kickoff()
		player.current_stamina = 100
		defender.position = Vector3(side*1.05,0,0)
		ball.reset_to_center()
		ball.position = Vector3(0,ball.BALL_RADIUS,-0.35)
		ball.claim(player)
		var carry := PlayerCommand.new()
		for tick in 30:
			await physics_frame
			player.apply_command(carry,1.0/60)
			player._physics_process(1.0/60)
			ball._physics_process(1.0/60)
		check(ball.owner_player==player and ball.position.x*side < -0.06,"move ball to protected foot")
		check(player._boot.brace*side>0.5,"balance against shoulder pressure")
		if DisplayServer.get_name()!="headless":
			camera.position = Vector3(1.3,1.3,-3.0)
			camera.look_at(Vector3(0,0.87,0))
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_environment("TEMP")+"/SoloKick250/shield"+str(int(side))+".png")
		check(player.blocks_tackle_from(Vector3(0,0,0.5)),"carrier blocks rear tackle")
		check(not player.blocks_tackle_from(Vector3(0,0,-0.5)),"ball exposed from front")
		carry.move_dir = Vector2.UP
		carry.skill_dash = true
		for tick in 18:
			await physics_frame
			player.apply_command(carry,1.0/60)
			carry.skill_dash = false
			ball._physics_process(1.0/60)
		check(player.position.x*side < -0.2 and ball.owner_player==player,"skill cuts away in possession")
		check(ball.steal_immunity<=0,"skill grants no immunity")
	player.position = Vector3.ZERO
	defender.position = Vector3(0.5,0,0)
	player.velocity = Vector3(5,0,-3)
	player._apply_player_separation(1.0/60)
	check(player.velocity.x<0 and is_equal_approx(player.velocity.z,-3.0),"contact stops penetration and preserves slide")
	for blocked in [false,true]:
		player.reset_for_kickoff()
		ball.reset_to_center()
		ball.position = Vector3(0,ball.BALL_RADIUS,-0.35)
		mate.position = Vector3(0,0,-10)
		defender.position = Vector3(0 if blocked else 4,0,-5)
		ball.claim(player)
		player._perform_pass(Vector3(0.15,0,-1).normalized())
		check(ball.intended_receiver == mate and absf(ball.velocity.x)<0.01,"assisted ground pass")
		for tick in 100:
			await physics_frame
			ball._physics_process(1.0/60)
			for p in [defender,mate]:
				p.apply_command(PlayerCommand.new(),1.0/60)
			if ball.owner_player != null:
				break
		check(ball.owner_player == (defender if blocked else mate),"intercept" if blocked else "open reception")
	ball.reset_to_center()
	var gm: Variant = root.get_node("GameManager")
	var own_end: float = -gm.get_attack_dir_z(player.team)
	ball.position = Vector3(0,ball.BALL_RADIUS,own_end*(gm.get_pitch_length()*0.5-3))
	var goals := []
	root.get_node("EventBus").goal_scored.connect(func(team: int): goals.append(team))
	player._perform_shoot(Vector3(0,0,own_end))
	for tick in 30:
		ball._physics_process(1.0/60)
		if ball.goal_locked:
			break
	check(goals == [defender.team],"own goal credited to opposite side")
	world.queue_free()
	await process_frame
	quit(1 if failed else 0)
