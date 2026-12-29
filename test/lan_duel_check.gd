extends SceneTree

var slot := 3 if OS.get_environment("SK_COOP")=="1" else 9
var resumed := false
var packets := 0
var first := Vector3.ZERO
var moved := 0.0
var active := 0
var tick := 0

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	print("LAN FAIL ",reason)
	quit(1)

func seen(frame: Dictionary) -> void:
	if frame.get("p",[]).size()!=10:
		return
	packets+=1
	if frame.act:
		var point: Vector3=frame.p[slot].p
		if active==0:
			first=point
		active+=1
		moved=maxf(moved,first.distance_to(point))

func run() -> void:
	if not "sk29-" in OS.get_user_data_dir():
		fail("use disposable APPDATA")
		return
	var host := OS.get_environment("SK_DUEL")=="host"
	var net = root.get_node("NetworkManager")
	root.get_node("AudioManager").set_sfx_enabled(false)
	root.get_node("EventBus").world_snapshot_received.connect(seen)
	change_scene_to_file("res://ui/OnlineLobby.tscn")
	await scene_changed
	var lobby = current_scene
	while lobby.warming:
		await process_frame
	if not lobby.has_method("_on_host_pressed"):
		fail("lobby")
		return
	if host:
		lobby.mode.button_pressed=slot==3
		net.lan_rejoined.connect(func(_slot:int,_id:int): resumed=true)
		lobby.host_btn.pressed.emit()
		print("LAN HOST ",lobby.status_label.text)
	else:
		var ip := OS.get_environment("SK_DUEL")
		if ip!="127.0.0.1":
			for frame in 200:
				await process_frame
				if lobby.ip_input.text==ip:
					print("LAN automatic discovery ",ip)
					break
		lobby.ip_input.text=ip
		lobby.join_btn.pressed.emit()
	var deadline := Time.get_ticks_msec()+180000
	while net.peer_to_slot.size()!=2 and Time.get_ticks_msec()<deadline:
		await process_frame
		if not net.is_online():
			fail(lobby.status_label.text)
			return
	if net.get_local_slot()!=(4 if host else slot) or net.slot_profiles.size()!=2:
		fail("slots")
		return
	print("LAN READY ",net.get_local_slot())
	if host:
		lobby.start_btn.pressed.emit()
	while current_scene==lobby or current_scene==null:
		await process_frame
		if Time.get_ticks_msec()>deadline:
			fail("match start timeout")
			return
	var game = current_scene
	if game.human_player.net_slot_id!=(4 if host else slot) or game.all_players.size()!=10:
		fail("wrong team")
		return
	print("LAN PITCH ",game.human_player.team)
	deadline=Time.get_ticks_msec()+90000
	while Time.get_ticks_msec()<deadline:
		await physics_frame
		if not net.is_online():
			print("LAN dropped ticks ",tick)
			for i in 5:
				await process_frame
			if host and resumed and tick>0 and current_scene and current_scene.has_method("_on_host_pressed") and net.slot_profiles.is_empty():
				print("LAN HOST PASS guest input and exit")
				quit()
			else:
				fail("lost connection")
			return
		if host:
			if net.input_time>0 and game.all_players[slot].velocity.length()>0.4:
				tick+=1
		else:
			game.touch_controls._touch_move_dir=Vector2(0.55 if active<50 else -0.55,-0.6)
			if active==25:
				game.touch_controls._queued_pass=true
			if active>=110:
				print("LAN packets ",packets," active ",active," guest movement ",moved)
				if moved<0.6:
					fail("guest not moving")
					return
				print("PING ",net.lan_ping())
				if not resumed:
					net.disconnect_match()
					await scene_changed
					await create_timer(1.5).timeout
					current_scene.join_btn.pressed.emit()
					await scene_changed
					game=current_scene
					if game.human_player.net_slot_id!=slot:
						fail("resume slot")
						return
					resumed=true
					active=0
					moved=0
					print("LAN RESUMED")
					continue
				print("LAN GUEST PASS")
				net.disconnect_match()
				for i in 5:
					await process_frame
				quit()
				return
	fail("gameplay timeout")
