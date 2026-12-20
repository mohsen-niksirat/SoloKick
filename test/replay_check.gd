extends SceneTree

var failures := 0
var checks := 0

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
	change_scene_to_file("res://ui/MainMenu.tscn")
	await scene_changed
	var menu: Variant = current_scene
	menu._on_play_pressed()
	await process_frame
	for b in menu._match_setup_panel.find_children("*","Button",true,false):
		if b.text == "+5 s":
			b.pressed.emit()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("TEMP")+"/sk297/setup.png")
	check(gm.offline_half_seconds==125,"preview duration")
	gm.start_match()
	check(gm.match_time_left==125,"first half")
	gm._process(126)
	check(gm.current_half==2 and gm.match_time_left==125,"second half")
	gm.reset_match()
	gm.team_size = 11
	change_scene_to_file("res://levels/MainMatch.tscn")
	await scene_changed
	await physics_frame
	var game: Variant = current_scene
	var p: Variant = game.all_players[0]
	gm.start_match()
	game._countdown_active = false
	gm.is_match_active = true
	for i in 135:
		p.rotation.y = deg_to_rad(170.0+i)
		p.position.x = i*0.05
		game.ball.position = Vector3(0,0.2,-i*0.25)
		game._record_replay_frame()
	game.ball.last_touch_player = p
	game.ball.goal_locked = true
	root.get_node("EventBus").goal_scored.emit(0)
	var bar: Variant = game.match_hud._replay_bar
	var clip: Variant = game.replay
	if not gm.replay_active:
		quit(1)
		return
	check(gm.replay_active and clip.duration==6.0,"bounded clip")
	check(bar.players.item_count==22 and game.bookmark_frames()[0].size()==46,"roster and archive")
	bar.seek(0.0)
	check(absf(p.position.x-0.75)<0.001,"oldest retained frame")
	check(absf(angle_difference(p.rotation.y,deg_to_rad(185.0)))<0.001,"orientation")
	bar.seek(1.025)
	check(absf(p.position.x-1.775)<0.001,"fractional sample")
	bar.seek(0)
	gm._process(60)
	await process_frame
	check(gm.replay_active and clip.time==0 and not game._countdown_active,"pause holds kickoff")
	for i in 6:
		bar.views.item_selected.emit(i)
		check(clip.camera.global_transform.is_finite(),"camera")
	bar.players.item_selected.emit(21)
	check(clip.focus==21 and clip.view==3,"follow opponent")
	bar.views.item_selected.emit(4)
	bar.players.item_selected.emit(8)
	check(clip.focus==8 and clip.view==4,"first person")
	bar.zoom.value = 1.4
	bar.orbit.value = 1.2
	check(clip.view==5 and clip.camera.fov<50,"orbit and zoom")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("TEMP")+"/sk297/clip.png")
	var near_goal: Node3D = game.get_node("Pitch5v5/GoalRed/GoalFrame")
	var far_goal: Node3D = game.get_node("Pitch5v5/GoalBlue/GoalFrame")
	bar.seek(clip.duration)
	bar.views.item_selected.emit(5)
	clip.orbit = PI
	clip.update_camera(game)
	check(not near_goal.visible and far_goal.visible,"clear sight through near net")
	clip.orbit = 0
	clip.update_camera(game)
	check(near_goal.visible,"restore goal from field")
	bar.rate.item_selected.emit(0)
	bar.seek(5.95)
	clip.loop = true
	bar.play.pressed.emit()
	game._process(0.4)
	check(absf(clip.time-0.05)<0.001,"slow loop")
	bar.save.pressed.emit()
	check(bar.save.disabled,"save once")
	game.match_hud._last_back_ms = -500
	game.match_hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(near_goal.visible and far_goal.visible,"restore both frames")
	check(not gm.replay_active and p.is_physics_processing() and game.ball.is_physics_processing(),"restore physics")
	check(absf(p.position.x-6.7)<0.001,"restore end pose")
	gm._process(3)
	check(game._countdown_active and game._replay_buffer.is_empty(),"kickoff")
	var runner: Variant = game.human_player
	var ball: Variant = game.ball
	runner.position = Vector3.ZERO
	runner.rotation = Vector3.ZERO
	runner.velocity = Vector3.FORWARD*2
	runner._facing_dir = Vector3.RIGHT
	ball.owner_player = runner
	ball.position = Vector3(0,ball.BALL_RADIUS,-0.32)
	ball.velocity = Vector3.ZERO
	ball._next_touch = 0.0
	var touches: int = runner.touches
	ball._update_dribble(0.016)
	check(runner.touches==touches+1 and ball.velocity.x>0,"inside touch on turn")
	ball.position = Vector3(0,ball.BALL_RADIUS,-0.85)
	ball.velocity = Vector3.ZERO
	ball._update_dribble(0.016)
	check(ball.velocity.is_zero_approx() and runner.touches==touches+1,"no touch out of reach")
	print("Replay checks ",checks," failures ",failures)
	quit(1 if failures else 0)
