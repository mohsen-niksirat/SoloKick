extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm: Variant = root.get_node("GameManager")
	gm.team_size = 11
	change_scene_to_file("res://levels/MainMatch.tscn")
	await scene_changed
	var game: Variant = current_scene
	var data: Variant = game.metrics
	var player: Variant = game.blue_players.back()
	gm.is_match_active = true
	game.ball.owner_player = player
	data.sample(game, gm, 12)
	game.ball.owner_player = game.red_players.back()
	data.sample(game, gm, 13)
	game.ball.owner_player = null
	player.shot_attempts += 1
	game.red_players[1].position = game.ball.position+Vector3.FORWARD
	game.ball.kick(Vector3.FORWARD*15,player,false,0,true)
	game.red_players[1].position = Vector3(9,0,9)
	game.ball.claim(game.red_players[1])
	if data.contacts.size()!=1 or data.contacts[0].pressure<0.25 or data.contacts[0].outcome!="block":
		quit(1)
		return
	data.sample(game, gm, 14)
	data.sample(game, gm, 15)
	gm.is_match_active = false
	if data.maps.size()!=22 or data.turnovers.size()!=1 or data.shots.size()!=1 or data.xg[0]<=0 or data.xg[1]!=0:
		quit(1)
		return
	var ball = game.ball
	var passer = game.blue_players[1]
	var slot: int = player.net_slot_id
	for attempt in 4:
		ball.reset_to_center()
		ball.kick(Vector3.FORWARD*8,passer)
		ball.intended_receiver = player
		if attempt == 0:
			ball.claim(game.red_players[1])
		elif attempt == 1:
			ball.record_trap(player,false)
			ball.record_trap(player,true)
			ball.claim(player)
		elif attempt == 2:
			ball.record_trap(player,true)
			ball.claim(player)
		else:
			ball.reset_to_center()
	var row: Dictionary = data.receptions[slot]
	if row.targeted!=4 or row.cut!=1 or row.reached!=2 or row.first!=1 or row.controlled!=2:
		print("FAIL reception accounting ",row)
		quit(1)
		return
	game.match_hud._on_match_ended(1,0)
	var button: Button = game.match_hud._report_button
	if button == null:
		quit(1)
		return
	button.pressed.emit()
	await process_frame
	var pop: PopupPanel = game.match_hud.get_child(-1)
	var picker: OptionButton = pop.get_child(0).get_child(0)
	picker.item_selected.emit(11)
	await process_frame
	picker.item_selected.emit(12)
	await process_frame
	if picker.item_count!=14 or pop.get_child(0).get_child(2).selected != -2:
		quit(1)
		return
	picker.item_selected.emit(13)
	await process_frame
	if pop.get_child(0).get_child(2).selected != -3:
		quit(1)
		return
	pop.hide()
	await process_frame
	print("Match map OK")
	quit(0)
