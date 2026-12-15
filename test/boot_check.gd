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
	for skin in ["king_football_player","skins/atlas_fc"]:
		player.apply_appearance({"custom_model_id":"res://assets/models/"+skin+".glb"})
		player.reset_for_kickoff()
		ball.reset_to_center()
		await process_frame
		await process_frame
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
		cmd.kick_shoot = true
		for i in 9:
			await physics_frame
			player._physics_process(1.0/60)
			player.apply_command(cmd,1.0/60)
			cmd.kick_shoot = false
			ball._physics_process(1.0/60)
		check(ball.velocity.length() > 15 and ball.last_kicker == player, "running shot")
		player.position = Vector3.ZERO
	world.queue_free()
	await process_frame
	quit(1 if failed else 0)
