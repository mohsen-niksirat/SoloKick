extends SceneTree
var failures := 0
var count := 0
func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		failures += 1
		print("FAIL ",label)

func picture(label: String) -> void:
	await process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("TEMP")+"/SoloKick250/"+label+".png")

func run() -> void:
	if not "sheet-" in OS.get_user_data_dir():
		print("Run with a disposable APPDATA under sheet-<id>")
		quit(2)
		return
	change_scene_to_file("res://ui/MainMenu.tscn")
	await scene_changed
	await process_frame
	var menu: Variant = current_scene
	var gm: Variant = root.get_node("GameManager")
	var profile: Variant = root.get_node("ProfileManager")
	var original: Dictionary = profile.settings.duplicate(true)
	var slots: Array = profile.slots.duplicate(true)
	for n in [5,7,11]:
		gm.team_size = n
		menu.match_day.refresh()
		var editor: Variant = load("res://ui/TeamSheet.gd").new()
		editor.open(menu)
		await picture("sheet"+str(n))
		check(editor.slot_buttons.size()==n,"all slots")
		check(root.get_visible_rect().encloses(editor.board.get_global_rect().grow(-1)),"fits")
		editor.order.pressed.emit()
		editor.corner.pressed.emit()
		editor.free.pressed.emit()
		editor._save()
		await process_frame
	profile.load_profiles()
	check(profile.team_sheet(5).get("CB")==1,"persistent order")
	check(profile.team_sheet(11).get("LCB")==1,"separate formats")
	check(str(profile.slots)==str(slots),"club unchanged")
	gm.team_size = 5
	menu._on_play_pressed()
	await picture("setup270")
	menu._close_top_modal()
	menu.match_day._open_club()
	await picture("club270")
	change_scene_to_file("res://levels/MainMatch.tscn")
	await scene_changed
	await process_frame
	var game: Variant = current_scene
	var hud: Variant = game.match_hud
	hud._toggle_pause()
	var sheet: Variant = load("res://ui/TeamSheet.gd").new()
	sheet.open(hud,game)
	var original_board = sheet.board
	sheet._show_stats()
	check(not original_board.visible and sheet.board.visible,"stats overlay")
	sheet.close()
	check(sheet.board==original_board and original_board.visible,"return to draft")
	game.metrics.shots.append([1,1,1,0.0,10.0,1,100,0.45])
	sheet._show_stats()
	await process_frame
	sheet.close()
	game.metrics.shots.pop_back()
	await picture("bench270")
	check(game.reserves_for("ST").is_empty(),"human protected")
	check(game.reserves_for("GK").is_empty(),"keeper protected")
	var cb: Variant = game.player_in_role("CB")
	var tactics: Variant = game.blue_tactics
	tactics.attacking = true
	game.ball.position = Vector3(0,0,-12)
	var targets := []
	for instruction in [0,1,2,3]:
		cb.set_meta("instruction",instruction)
		targets.append(tactics.get_formation_anchor(cb))
	check(targets[1].z>targets[0].z and targets[2].z<targets[0].z,"depth changes")
	check(absf(targets[3].x)>6,"wide instruction")
	game.apply_sheet()
	check(cb.get_meta("instruction")==1,"order applied")
	cb.current_stamina = 13
	sheet._swap()
	check(cb.current_stamina==100 and cb.stats.speed==85 and game.used_reserves.size()==1,"substitution")
	check(not game.substitute("RM",-1),"bench cannot be reused")
	check(game.substitute("RM",-2) and game.substitute("LM",-3),"complete bench")
	check(game.used_reserves.size()==3 and game.reserves_for("CB").is_empty(),"sub limit")
	hud._handle_back()
	await process_frame
	check(paused and not hud.has_node("TeamSheet"),"back to pause")
	hud._toggle_pause()
	game.ball.steal_immunity = 1
	for kind in ["CORNER","FREE_KICK"]:
		game._pending_set_piece = {"type":kind,"team":0,"spot":Vector3(10,0,-18)}
		game._execute_pending_set_piece()
		check(game.ball.owner_player==game.human_player,kind+" taker")
		check(game.blue_players.filter(func(p): return p.has_meta("restart_target")).size()==1,kind+" routine")
	for routine in [2,3]:
		game.sheet.corner = routine
		game._stage_restart("CORNER",Vector3(10,0,-18),game.human_player)
		var option: Variant = game.blue_players.filter(func(p): return p.has_meta("restart_target"))[0]
		check(signf(option.position.x)==(1 if routine==2 else -1),"post run")
	game._clear_restart()
	check(game.restart_left==0,"restart cleared")
	game.queue_free()
	await process_frame
	await process_frame
	profile.settings = original
	profile.save_profiles()
	print("Team sheet checks ",count," failures ",failures)
	quit(1 if failures else 0)
