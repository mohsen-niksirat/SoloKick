extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		print("FAIL ",label)
		failures += 1

func run() -> void:
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm: Variant = root.get_node("GameManager")
	gm.is_practice_mode = true
	gm.drill = 1
	change_scene_to_file("res://levels/MainMatch.tscn")
	await scene_changed
	var game: Variant = current_scene
	var pitch: Variant = game.get_node("Pitch5v5")
	var ball: Variant = game.ball
	var audio: Variant = root.get_node("AudioManager")
	audio.set_sfx_enabled(true)
	var line: float = gm.get_pitch_length()/2
	var width := MatchRules.GOAL_WIDTH/2
	for side in [-1,1]:
		for x in [-width,width,0]:
			ball.position = Vector3(x,MatchRules.GOAL_HEIGHT if x==0 else 0.11,side*(line-0.27))
			ball.velocity = Vector3(0,0,side*35)
			ball._move_past_frame(1.0/60.0)
			check(ball.velocity.z*side<0 and absf(ball.position.z)<line,"fast frame impact")
		ball.position = Vector3(width-0.16,1,side*(line-0.26))
		ball.velocity = Vector3(0,0,side*23)
		ball._move_past_frame(1.0/60.0)
		check(ball.velocity.x<0 and ball.velocity.length()<23,"glancing inside post")
		ball.position = Vector3(0,1,side*(line-0.1))
		ball.velocity = Vector3(0,0,side*20)
		ball._move_past_frame(1.0/60.0)
		check(side*ball.position.z>line and side*ball.velocity.z>0,"open goal")
		ball.position.z = side*(line+2.1)
		ball._apply_cage_wall_bounce()
		check(pitch.net_age==0 and ball.velocity.z*side<0,"net reaction")
		pitch._process(1.1)
		check(pitch.net_age==1,"net settles")
	if ResourceLoader.exists("res://assets/local_training/sounds/post1.wav"):
		for key in audio.CLIP_COUNTS:
			check(audio.clips.get(key,[]).size()==audio.CLIP_COUNTS[key],"bank "+key)
	for kind in ["post","glove","net"]:
		audio.play_contact(kind,22)
		check(audio._players[(audio._pool_index+7)%8].stream.get_length()>0,"sound "+kind)
	if ResourceLoader.exists("res://assets/local_training/Cone.res"):
		check(game.drill.gate.has_node("ConeLeft"),"training cone")
		check(pitch.has_node("VenueTrim/BenchHome"),"bench")
	if DisplayServer.get_name()!="headless":
		var cam: Camera3D = game.camera_rig.camera
		game.camera_rig.set_physics_process(false)
		game.match_hud.hide()
		game.touch_controls.hide()
		ball.reset_to_center()
		game.drill.gate.position = Vector3(0,0,-5)
		cam.look_at_from_position(Vector3(2,1.3,-1.7),Vector3(0,0.45,-5),Vector3.UP)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("TEMP")+"/skfbx/cones.png")
	audio.set_sfx_enabled(false)
	print("Frame tests ",checks," failures ",failures)
	quit(1 if failures else 0)
