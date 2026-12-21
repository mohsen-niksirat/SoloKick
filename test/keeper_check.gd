extends SceneTree

var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func verify(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", title)

func run() -> void:
	await process_frame
	root.get_node("AudioManager").set_sfx_enabled(false)
	var world := Node3D.new()
	root.add_child(world)
	var ball: Variant = load("res://entities/ball/Ball.tscn").instantiate()
	world.add_child(ball)
	ball.set_physics_process(false)
	var keeper: Variant = load("res://entities/player/Player.tscn").instantiate()
	keeper.role = "GK"
	keeper.ball_ref = ball
	world.add_child(keeper)
	keeper.set_physics_process(false)
	var camera := Camera3D.new()
	world.add_child(camera)
	var light := DirectionalLight3D.new()
	world.add_child(light)
	light.rotation_degrees = Vector3(-50,30,0)
	var fill := OmniLight3D.new()
	camera.add_child(fill)
	fill.omni_range = 10
	fill.light_energy = 4
	var tactics: Variant = load("res://ai/TeamTacticalBrain.gd").new()
	var ai: Variant = load("res://ai/PlayerAIBrain.gd").new()
	world.add_child(tactics)
	world.add_child(ai)
	tactics.set_physics_process(false)
	var step := 1.0/60
	var empty := PlayerCommand.new()
	var mate := CharacterBody3D.new()
	var other: Variant = load("res://entities/player/Player.tscn").instantiate()
	var rival := CharacterBody3D.new()
	for node in [mate,other,rival]:
		world.add_child(node)
	for team in [0,1]:
		keeper.team = team
		other.team = team
		var skin := "king_football_player" if team==0 else "skins/atlas_fc"
		keeper.apply_appearance({"custom_model_id":"res://assets/models/"+skin+".glb"})
		await process_frame
		root.get_node("AudioManager").set_sfx_enabled(false)
		tactics.setup(team,[keeper,mate,other],[rival],ball)
		ai.setup(keeper,ball,tactics)
		var attack: float = tactics.get_attack_dir_z()
		var home := Vector3(0,0,tactics.get_own_goal_z()+attack*1.35)
		camera.position = home+Vector3(0,1.2,attack*4.0)
		camera.look_at(home+Vector3.UP)
		for side in [-1.0,1.0]:
			keeper.position = home
			keeper.reset_for_kickoff()
			ball.reset_to_center()
			ball.position = home+Vector3(5*side,0.13,attack*2)
			ball.owner_player = mate
			ai._decide_gk(false,ball.position,home)
			verify(ai._move_mode=="GK_HOLD" and ai._desired_target.x*side>2.2,"protect post")
			other.team = 1-team
			ball.owner_player = other
			ball.position = home+Vector3(side*2,0.13,attack*6)
			other.position = ball.position
			ai._decide_gk(false,ball.position,home)
			verify(ai._move_mode=="GK_HOLD" and (ai._desired_target.z-home.z)*attack>0.8 and ai._desired_target.x*side>0.8,"close unmarked attacker")
			other.team = team
			other.position = Vector3.ZERO
			ball.owner_player = null
			ball.position = home+Vector3(side*1.6,1.2,attack*4)
			ball.kick(Vector3(0,0,-attack*22))
			ai._decide_gk(false,ball.position,home)
			verify(keeper._gk_dive_timer>0,"dive")
			for frame in 12:
				await physics_frame
				keeper.apply_command(empty,step)
				keeper._physics_process(step)
				ball._physics_process(step)
				if ball.last_kicker==keeper:
					break
			verify(ball.last_kicker==keeper and ball.velocity.z*attack>0 and ball.velocity.x*side>0,"wide parry")
			verify(keeper.keeper_recovery>0,"recovery")
			verify(keeper._boot.keeper and keeper._boot.arms.size()==2,"glove pose active")
			if DisplayServer.get_name()!="headless" and side>0:
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(OS.get_environment("TEMP")+"/SoloKick250/save"+str(team)+".png")
			for frame in 20:
				keeper.apply_command(empty,step)
				ball._physics_process(step)
			ball.position = keeper.position + Vector3(0,0.7,attack*0.25)
			ball.kick(Vector3(0,0,-attack*10))
			keeper.apply_command(empty,step)
			verify(keeper.is_gk_holding and ball.owner_player==keeper,"second save")
			mate.position = home+Vector3(0,0,attack*10)
			other.position = home+Vector3(7,0,attack*9)
			rival.position = home+Vector3(0,0,attack*5)
			verify(ai._keeper_outlet()==other,"avoid marked outlet")
			keeper.gk_hold_timer = 1.2
			ai.reset_steering()
			for tick in 8:
				keeper.apply_command(ai.compute_command(step),step)
				ball._physics_process(step)
			verify(ball.intended_receiver==other and ball.velocity.z*attack>0,"directed distribution")
		keeper.position = home
		keeper.reset_for_kickoff()
		ball.reset_to_center()
		ball.position = home+Vector3(1.2,2.6,0)
		ball.kick(Vector3(-5,0,0))
		ai._decide_gk(false,ball.position,home)
		verify(keeper._high_reach>0,"anticipate high cross")
		for frame in 18:
			keeper.apply_command(empty,step)
			ball._physics_process(step)
		verify(keeper.is_gk_holding,"catch high cross")
		keeper.reset_for_kickoff()
		verify(keeper.keeper_recovery==0 and keeper._high_reach==0 and not keeper.is_gk_holding,"restart")
	print("Keeper checks ",checks," failures ",failures)
	world.queue_free()
	await process_frame
	quit(1 if failures else 0)
