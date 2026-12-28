extends Node

const DEFAULT_PORT: int = 7777
const MAX_PEERS: int = 10
const MAX_SLOTS: int = 10 # Online Multiplayer is fixed 5v5 (slots 0..4 Blue, 5..9 Red)

var is_online_mode: bool = false
var is_dedicated_server: bool = false
var peer_to_slot: Dictionary = {}   # peer_id (int) -> slot_index (0..9)
signal celebration_received(slot: int, style: String)
var slot_profiles: Dictionary = {}  # slot_index (int) -> profile Dictionary
var pending_inputs: Dictionary = {} # peer_id (int) -> PlayerCommand Dictionary


var _lobby_refresh_pending := false


func _ready() -> void:
	# Inputs and snapshots always go through the authority.
	if multiplayer is SceneMultiplayer:
		multiplayer.server_relay = false
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	if OS.is_debug_build() and OS.has_feature("delivery_probe"):
		call_deferred("_start_delivery_probe")
		return
	if OS.is_debug_build() and (OS.has_feature("performance_probe") or ("--sk-perf" in OS.get_cmdline_user_args() and "sk29-" in OS.get_user_data_dir())):
		call_deferred("_start_performance_probe")
		return
	if OS.has_feature("thermal_probe") and OS.is_debug_build():
		call_deferred("_start_thermal_probe")
		return
	var args: PackedStringArray = OS.get_cmdline_user_args() + OS.get_cmdline_args()
	if "--server" in args:
		is_dedicated_server = true
		var err: Error = host_match(DEFAULT_PORT)
		if err == OK:
			print("[NetworkManager] Dedicated server listening on UDP port %d (5v5)" % DEFAULT_PORT)
			call_deferred("_start_dedicated_server_match")
		else:
			push_error("[NetworkManager] Failed to start dedicated server: %s" % error_string(err))


func _start_delivery_probe() -> void:
	await preload("res://core/DeliveryProbe.gd").run(get_tree())

func _start_performance_probe() -> void:
	await preload("res://core/PerformanceProbe.gd").run(get_tree())


func _start_thermal_probe() -> void:
	DisplayServer.screen_set_keep_on(true)
	GameManager.team_size = 11
	get_tree().change_scene_to_file("res://levels/MainMatch.tscn")
	await get_tree().scene_changed
	var game := get_tree().current_scene
	GameManager.match_time_left = 7200.0
	var start := Time.get_ticks_msec()
	var frames := Engine.get_frames_drawn()
	var previous := start
	print("SK_THERMAL start players=", game.all_players.size())
	while Time.get_ticks_msec() - start < 1800000:
		await get_tree().create_timer(15, true, false, true).timeout
		if not is_instance_valid(game):
			break
		var now := Time.get_ticks_msec()
		var fps := 1000.0 * (Engine.get_frames_drawn() - frames) / maxi(1, now - previous)
		print("SK_THERMAL seconds=%d fps=%.2f score=%d-%d" % [(now - start) / 1000, fps, GameManager.score_blue, GameManager.score_red])
		frames = Engine.get_frames_drawn()
		previous = now
	print("SK_THERMAL done")
	get_tree().quit()


func _start_dedicated_server_match() -> void:
	if GameManager != null:
		GameManager.team_size = 5
		GameManager.is_practice_mode = false
		GameManager.is_boss_duel = false
	get_tree().change_scene_to_file("res://levels/MainMatch.tscn")


func host_match(port: int = DEFAULT_PORT) -> Error:
	disconnect_match()
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, MAX_PEERS)
	if err != OK:
		return err

	multiplayer.multiplayer_peer = peer
	is_online_mode = true
	peer_to_slot.clear()
	slot_profiles.clear()
	pending_inputs.clear()

	if not is_dedicated_server:
		var host_profile := lobby_profile()
		_assign_slot_for_peer(1, host_profile)
		sync_lobby_state.rpc(peer_to_slot, slot_profiles)

	EventBus.net_connected.emit()
	return OK


func join_match(ip: String, port: int = DEFAULT_PORT) -> Error:
	disconnect_match()
	var clean_ip: String = ip.strip_edges()
	if clean_ip.is_empty():
		clean_ip = "127.0.0.1"

	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(clean_ip, port)
	if err != OK:
		return err

	multiplayer.multiplayer_peer = peer
	is_online_mode = true
	peer_to_slot.clear()
	slot_profiles.clear()
	pending_inputs.clear()
	return OK


func disconnect_match() -> void:
	var was_online: bool = is_online_mode
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_online_mode = false
	peer_to_slot.clear()
	slot_profiles.clear()
	pending_inputs.clear()
	if was_online:
		EventBus.net_disconnected.emit()


func is_online() -> bool:
	return is_online_mode and multiplayer.multiplayer_peer != null


func is_server_authority() -> bool:
	if not is_online():
		return true
	return multiplayer.is_server()


func get_local_slot() -> int:
	if not is_online():
		return 0
	var local_id: int = multiplayer.get_unique_id()
	return int(peer_to_slot.get(local_id, -1))


func _find_first_free_slot() -> int:
	for idx in range(MAX_SLOTS):
		if not slot_profiles.has(idx):
			return idx
	return -1


const KitBaker = preload("res://core/KitBaker.gd")

func lobby_profile() -> Dictionary:
	var profile := EconomyGateway.match_profile().duplicate(true)
	for field in ["face_id", "face_fit", "pre_scan_studio", "pre_scan_tone", "pre_scan_model"]:
		profile.appearance.erase(field)
	profile.kit = EconomyGateway.match_kit()
	profile.celebration = ProfileManager.inventory.get("celebration", "SiuJump")
	return profile


func team_kit(first_slot: int, fallback: Dictionary) -> Dictionary:
	for slot in range(first_slot, first_slot + 5):
		if slot_profiles.has(slot) and slot_profiles[slot].get("kit") is Dictionary:
			return KitBaker.normalize(slot_profiles[slot].kit)
	return fallback


func _assign_slot_for_peer(peer_id: int, profile_dict: Dictionary) -> int:
	if peer_to_slot.has(peer_id):
		var existing_slot: int = int(peer_to_slot[peer_id])
		slot_profiles[existing_slot] = profile_dict
		return existing_slot

	var free_slot: int = _find_first_free_slot()
	if free_slot == -1:
		return -1

	peer_to_slot[peer_id] = free_slot
	slot_profiles[free_slot] = profile_dict
	return free_slot


func _on_peer_connected(_id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	if not is_server_authority():
		return
	pending_inputs.erase(id)
	if peer_to_slot.has(id):
		var freed_slot: int = int(peer_to_slot[id])
		peer_to_slot.erase(id)
		slot_profiles.erase(freed_slot)
		EventBus.peer_bot_backfill.emit(freed_slot)
		# ENet may deliver several disconnects in one poll. Broadcast after all
		# of those peers have been removed from the transport.
		if not _lobby_refresh_pending:
			_lobby_refresh_pending = true
			_refresh_after_disconnect.call_deferred()


func _refresh_after_disconnect() -> void:
	_lobby_refresh_pending = false
	if is_online() and multiplayer.is_server():
		sync_lobby_state.rpc(peer_to_slot, slot_profiles)


func _on_connected_to_server() -> void:
	var local_profile := lobby_profile()
	register_player_profile.rpc_id(1, local_profile)
	EventBus.net_connected.emit()


func _on_connection_failed() -> void:
	disconnect_match()


func _on_server_disconnected() -> void:
	disconnect_match()


@rpc("any_peer", "reliable")
func register_player_profile(profile_dict: Dictionary) -> void:
	if not is_server_authority():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	if profile_dict.has("kit"):
		profile_dict.kit = KitBaker.normalize(profile_dict.kit)
	_assign_slot_for_peer(sender_id, profile_dict)
	sync_lobby_state.rpc(peer_to_slot, slot_profiles)


@rpc("authority", "call_local", "reliable")
func sync_lobby_state(p_to_s: Dictionary, s_profiles: Dictionary) -> void:
	peer_to_slot = p_to_s.duplicate(true)
	slot_profiles = s_profiles.duplicate(true)
	EventBus.lobby_updated.emit({
		"peer_to_slot": peer_to_slot,
		"slot_profiles": slot_profiles,
	})


@rpc("authority", "call_local", "reliable")
func start_online_match() -> void:
	get_tree().change_scene_to_file("res://levels/MainMatch.tscn")


@rpc("any_peer", "unreliable_ordered")
func submit_client_input(cmd_dict: Dictionary) -> void:
	if not is_server_authority():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id > 0:
		pending_inputs[sender_id] = cmd_dict


@rpc("authority", "call_local", "reliable")
func receive_celebration(slot: int, style: String) -> void:
	celebration_received.emit(slot, style)


@rpc("authority", "unreliable_ordered")
func receive_world_snapshot(snapshot: Dictionary) -> void:
	EventBus.world_snapshot_received.emit(snapshot)
