extends SceneTree
## Single-process test with independent SceneMultiplayer peers on loopback.
var clients: Array[Node] = []
var snapshots := 0
var commands := 0
var failures := 0
var api_roots: Array[Node] = []


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label)


func snapshot(data: Dictionary) -> void:
	if data.get("p", []).size() == 10:
		snapshots += 1


var moves := 0


func received_move(slot: int, style: String) -> void:
	if slot == 3 and style == "HeartHands":
		moves += 1


func send_inputs() -> void:
	for client in clients:
		if client.is_online() and client.multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			client.submit_client_input.rpc_id(1, {"mx": sin(commands * 0.04), "my": 0.45, "sp": true, "kp": commands % 71 == 0})
			commands += 1


func run() -> void:
	Engine.max_fps = 100
	var host: Variant = root.get_node("NetworkManager")
	host.is_dedicated_server = true
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("127.0.0.1")
	if peer.create_server(0, 10) != OK:
		quit(1)
		return
	host.multiplayer.multiplayer_peer = peer
	host.is_online_mode = true
	var port := peer.host.get_local_port()
	root.get_node("EventBus").world_snapshot_received.connect(snapshot)
	for i in 10:
		var branch := Node.new()
		branch.name = "LocalPeer%d" % i
		root.add_child(branch)
		api_roots.append(branch)
		set_multiplayer(MultiplayerAPI.create_default_interface(), branch.get_path())
		var client: Node = load("res://autoload/NetworkManager.gd").new()
		client.name = "NetworkManager"
		branch.add_child(client)
		clients.append(client)
		client.connect("celebration_received", received_move)
		check(client.join_match("127.0.0.1", port) == OK, "join %d" % i)
	for frame in 800:
		await process_frame
		if host.peer_to_slot.size() == 10:
			break
	check(host.peer_to_slot.size() == 10, "all ten registered")
	if failures:
		quit(1)
		return
	var gm: Variant = root.get_node("GameManager")
	gm.team_size = 11
	gm.team_mentality = 2
	gm.ai_difficulty = 2
	change_scene_to_file("res://levels/MainMatch.tscn")
	await scene_changed
	var match_scene: Variant = current_scene
	check(gm.team_size == 5 and match_scene.get_node("Pitch5v5")._pitch_l == 40.0, "online pitch independent of offline size")
	match_scene.blue_tactics._update_presser()
	check(gm.ai_difficulty == 1 and match_scene.blue_tactics.mentality == 0, "neutral host bot settings")
	host.receive_celebration.rpc(3, "HeartHands")
	var disconnected: Array[int] = []
	var owners: Array[int] = []
	for i in 3:
		var id := clients[i].multiplayer.get_unique_id()
		owners.append(id)
		disconnected.append(host.peer_to_slot[id])
	for step in 360:
		send_inputs()
		if step == 150:
			check(moves == 10, "celebration delivered to all peers")
			check(host.pending_inputs.size() == 10, "all clients streaming")
			for i in 3:
				clients[i].disconnect_match()
		await create_timer(1.0 / 30).timeout
	check(host.peer_to_slot.size() == 7, "seven clients remain")
	for i in range(3, 10):
		check(clients[i].peer_to_slot.size() == 7, "client %d roster synchronized" % i)
	for i in 3:
		var player: Variant = match_scene.all_players[disconnected[i]]
		check(player.peer_owner_id == 0 and not player.is_human and not host.pending_inputs.has(owners[i]) and match_scene.slot_to_brain.has(disconnected[i]), "bot backfilled slot %d" % disconnected[i])
	check(snapshots > 600 and commands >= 2800, "snapshots=%d inputs=%d" % [snapshots, commands])
	for client in clients:
		client.disconnect_match()
	host.disconnect_match()
	unload_current_scene()
	check(gm.team_size == 11 and gm.ai_difficulty == 2, "offline settings restored")
	for branch in api_roots:
		set_multiplayer(null, branch.get_path())
		branch.queue_free()
	await process_frame
	quit(1 if failures else 0)
