extends Node

const DEFAULT_PORT: int = 7777
const MAX_PEERS: int = 10
const MAX_SLOTS: int = 10 # Online Multiplayer is fixed 5v5 (slots 0..4 Blue, 5..9 Red)

signal lan_rejoined(slot:int, id:int)
var lan_coop := false
var last_lan_ip := ""
var resume_key := ""
var guest_key := ""
var expiry := 0
var guest_slot: int:
	get: return 3 if lan_coop else 9

func lan_ping() -> int:
	if not lan_duel or not is_online() or multiplayer.get_peers().is_empty():
		return -1
	var transport := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var remote := transport.get_peer(multiplayer.get_peers()[0])
	return int(remote.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if remote else -1

func _process(_delta:float) -> void:
	if expiry>0 and Time.get_ticks_msec()>=expiry:
		lan_notice="Guest did not reconnect"
		disconnect_match()

var lan_duel := false
var lan_playing := false
var guest_ready := false
var lan_notice := ""
var input_time := 0

func _duel_profile(profile: Dictionary) -> Dictionary:
	# LAN uses equal default stats. Never transmit account, scan or economy data.
	return {"name":str(profile.get("name","Player")).strip_edges().left(18),
		"jersey_number":clampi(int(str(profile.get("jersey_number",10))),1,99),
		"role":"FWD","protocol":"SK321"}

@rpc("any_peer","reliable")
func loaded_pitch() -> void:
	if lan_playing and multiplayer.is_server() and peer_to_slot.get(multiplayer.get_remote_sender_id())==guest_slot:
		guest_ready=true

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


func host_match(port: int = DEFAULT_PORT, duel := false, coop := false) -> Error:
	disconnect_match()
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, 1 if duel else MAX_PEERS)
	if err != OK:
		return err

	multiplayer.multiplayer_peer = peer
	lan_duel = duel
	lan_coop=duel and coop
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


func join_match(ip: String, port: int = DEFAULT_PORT, duel := false) -> Error:
	disconnect_match()
	var clean_ip: String = ip.strip_edges()
	if clean_ip.is_empty():
		clean_ip = "127.0.0.1"

	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(clean_ip, port)
	if err != OK:
		return err

	multiplayer.multiplayer_peer = peer
	lan_duel = duel
	if duel and (last_lan_ip!=ip or resume_key.is_empty()):
		last_lan_ip=ip
		resume_key=Crypto.new().generate_random_bytes(16).hex_encode()
	is_online_mode = true
	peer_to_slot.clear()
	slot_profiles.clear()
	pending_inputs.clear()
	return OK


func disconnect_match() -> void:
	var was_online: bool = is_online_mode
	lan_coop=false
	expiry=0
	guest_key=""
	lan_duel=false
	lan_playing=false
	guest_ready=false
	input_time=0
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
	if lan_duel:
		return 4 if not slot_profiles.has(4) else (guest_slot if not slot_profiles.has(guest_slot) else -1)
	for idx in range(MAX_SLOTS):
		if not slot_profiles.has(idx):
			return idx
	return -1


const KitBaker = preload("res://core/KitBaker.gd")

func lobby_profile() -> Dictionary:
	if lan_duel:
		return _duel_profile(ProfileManager.get_active_profile())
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
	if lan_playing and peer_to_slot.has(id):
		expiry=Time.get_ticks_msec()+30000
		input_time=0
		multiplayer.multiplayer_peer.refuse_new_connections=false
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
	if lan_duel:
		local_profile["resume"]=resume_key
	register_player_profile.rpc_id(1, local_profile)
	EventBus.net_connected.emit()


func _on_connection_failed() -> void:
	disconnect_match()


func _on_server_disconnected() -> void:
	if lan_duel:
		lan_notice="Host disconnected"
	disconnect_match()


@rpc("any_peer", "reliable")
func register_player_profile(profile_dict: Dictionary) -> void:
	if not is_server_authority():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = 1
	if lan_duel:
		var key = profile_dict.get("resume","")
		if peer_to_slot.has(sender_id) or not (key is String) or key.length()!=32 or (lan_playing and (expiry<=Time.get_ticks_msec() or key!=guest_key)) or profile_dict.get("protocol")!="SK321" or not (profile_dict.get("name") is String) or not (profile_dict.get("jersey_number") is int):
			multiplayer.multiplayer_peer.disconnect_peer(sender_id)
			return
		guest_key=key
		profile_dict=_duel_profile(profile_dict)
		if lan_coop:
			profile_dict.role="MID"
	if profile_dict.has("kit"):
		profile_dict.kit = KitBaker.normalize(profile_dict.kit)
	_assign_slot_for_peer(sender_id, profile_dict)
	sync_lobby_state.rpc(peer_to_slot, slot_profiles)
	if lan_playing:
		expiry=0
		multiplayer.multiplayer_peer.refuse_new_connections=true
		lan_rejoined.emit(guest_slot,sender_id)
		start_online_match.rpc_id(sender_id)


@rpc("authority", "call_local", "reliable")
func sync_lobby_state(p_to_s: Dictionary, s_profiles: Dictionary) -> void:
	if lan_duel and p_to_s.size()==2:
		lan_coop=s_profiles.has(3)
	peer_to_slot = p_to_s.duplicate(true)
	slot_profiles = s_profiles.duplicate(true)
	EventBus.lobby_updated.emit({
		"peer_to_slot": peer_to_slot,
		"slot_profiles": slot_profiles,
	})


@rpc("authority", "call_local", "reliable")
func start_online_match() -> void:
	if lan_duel:
		if lan_playing or not slot_profiles.has(4) or not slot_profiles.has(guest_slot):
			return
		lan_playing=true
		guest_ready=false
		GameManager.reset_match()
		GameManager.is_practice_mode=false
		GameManager.is_boss_duel=false
		if multiplayer.is_server():
			multiplayer.multiplayer_peer.refuse_new_connections=true
	get_tree().change_scene_to_file("res://levels/MainMatch.tscn")


@rpc("any_peer", "unreliable_ordered")
func submit_client_input(cmd_dict: Dictionary) -> void:
	if not is_server_authority():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id > 0 and peer_to_slot.has(sender_id):
		if lan_duel:
			if not lan_playing:
				return
			var previous: Dictionary = pending_inputs.get(sender_id,{})
			var clean := {}
			for key in ["mx","my","ax","az","spw"]:
				var value = cmd_dict.get(key,0.0)
				if not (value is float or value is int) or not is_finite(float(value)):
					return
				clean[key]=clampf(value,0.95,1.95) if key=="spw" else clampf(value,-1,1)
			for key in ["kp","kc","ks","tk","cp","sd"]:
				clean[key]=cmd_dict.get(key)==true or previous.get(key)==true
			clean.sp=cmd_dict.get("sp")==true
			cmd_dict=clean
			input_time=Time.get_ticks_msec()
		pending_inputs[sender_id] = cmd_dict


@rpc("authority", "call_local", "reliable")
func receive_celebration(slot: int, style: String) -> void:
	celebration_received.emit(slot, style)


@rpc("authority", "unreliable_ordered")
func receive_world_snapshot(snapshot: Dictionary) -> void:
	EventBus.world_snapshot_received.emit(snapshot)
