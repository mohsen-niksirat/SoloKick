extends Control

const SLOT_ROLES: Array[String] = ["GK", "DEF", "DEF", "MID", "FWD", "GK", "DEF", "DEF", "MID", "FWD"]

@onready var status_label: Label = $Margin/RootVBox/Header/StatusLabel
@onready var host_btn: Button = $Margin/RootVBox/ConnectBar/HostBtn
@onready var ip_input: LineEdit = $Margin/RootVBox/ConnectBar/IpInput
@onready var port_spin: SpinBox = $Margin/RootVBox/ConnectBar/PortSpin
@onready var join_btn: Button = $Margin/RootVBox/ConnectBar/JoinBtn
@onready var blue_list: VBoxContainer = $Margin/RootVBox/RosterHBox/BluePanel/BlueVBox/BlueList
@onready var red_list: VBoxContainer = $Margin/RootVBox/RosterHBox/RedPanel/RedVBox/RedList
@onready var start_btn: Button = $Margin/RootVBox/Footer/StartBtn
@onready var back_btn: Button = $Margin/RootVBox/Footer/BackBtn

func _ready() -> void:
	var title_lbl: Label = get_node_or_null("Margin/RootVBox/Header/TitleLabel") as Label
	if title_lbl != null:
		title_lbl.text = "ONLINE LOBBY (5v5)"
	if host_btn != null:
		host_btn.pressed.connect(_on_host_pressed)
	if join_btn != null:
		join_btn.pressed.connect(_on_join_pressed)
	if start_btn != null:
		start_btn.pressed.connect(_on_start_pressed)
		start_btn.disabled = true
	if back_btn != null:
		back_btn.pressed.connect(_on_back_pressed)

	if EventBus.has_signal("lobby_updated"):
		EventBus.lobby_updated.connect(_on_lobby_updated)
	if EventBus.has_signal("net_connected"):
		EventBus.net_connected.connect(_on_net_connected)
	if EventBus.has_signal("net_disconnected"):
		EventBus.net_disconnected.connect(_on_net_disconnected)

	_refresh_roster({})

func _on_host_pressed() -> void:
	if NetworkManager == null:
		return
	var port: int = int(port_spin.value) if port_spin != null else 7777
	var err: Error = NetworkManager.host_match(port)
	if err == OK:
		if status_label != null:
			status_label.text = "HOSTING 5v5 ON PORT %d (Waiting for players...)" % port
		if start_btn != null:
			start_btn.disabled = false
	else:
		if status_label != null:
			status_label.text = "HOST FAILED (Error %d)" % int(err)

func _on_join_pressed() -> void:
	if NetworkManager == null:
		return
	var ip: String = ip_input.text.strip_edges() if ip_input != null else "127.0.0.1"
	if ip.is_empty():
		ip = "127.0.0.1"
	var port: int = int(port_spin.value) if port_spin != null else 7777
	var err: Error = NetworkManager.join_match(ip, port)
	if err == OK:
		if status_label != null:
			status_label.text = "CONNECTING TO %s:%d..." % [ip, port]
		if start_btn != null:
			start_btn.disabled = true
	else:
		if status_label != null:
			status_label.text = "JOIN FAILED (Error %d)" % int(err)

func _on_net_connected() -> void:
	if status_label != null:
		status_label.text = "CONNECTED TO LOBBY!"
	if ProfileManager != null and NetworkManager != null and NetworkManager.has_method("register_player_profile"):
		NetworkManager.register_player_profile.rpc_id(1, ProfileManager.get_active_profile())

func _on_net_disconnected() -> void:
	if status_label != null:
		status_label.text = "DISCONNECTED"
	if start_btn != null:
		start_btn.disabled = true
	_refresh_roster({})

func _on_lobby_updated(_roster: Dictionary) -> void:
	var profiles: Dictionary = NetworkManager.slot_profiles if NetworkManager != null else {}
	_refresh_roster(profiles)
	if start_btn != null and NetworkManager != null:
		start_btn.disabled = not NetworkManager.is_server_authority()

func _refresh_roster(slot_profiles: Dictionary) -> void:
	if blue_list == null or red_list == null:
		return
	for c in blue_list.get_children():
		c.queue_free()
	for c in red_list.get_children():
		c.queue_free()

	for slot_idx in range(10):
		var lbl: Label = Label.new()
		lbl.custom_minimum_size = Vector2(0, 36)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var role_str: String = SLOT_ROLES[slot_idx]
		if slot_profiles.has(slot_idx) and slot_profiles[slot_idx] is Dictionary:
			var prof: Dictionary = slot_profiles[slot_idx]
			lbl.text = "Slot %d [%s] — %s #%d (LV %d)" % [
				(slot_idx % 5) + 1,
				role_str,
				str(prof.get("name", "Player")),
				int(prof.get("jersey_number", 10)),
				int(prof.get("level", 1))
			]
		else:
			lbl.text = "Slot %d [%s] — [AI BOT]" % [(slot_idx % 5) + 1, role_str]

		if slot_idx < 5:
			blue_list.add_child(lbl)
		else:
			red_list.add_child(lbl)

func _on_start_pressed() -> void:
	if NetworkManager != null and NetworkManager.is_server_authority():
		NetworkManager.start_online_match.rpc()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_pressed()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_BACK:
			_on_back_pressed()

func _on_back_pressed() -> void:
	if NetworkManager != null and NetworkManager.has_method("disconnect_match"):
		NetworkManager.disconnect_match()
	get_tree().change_scene_to_file("res://ui/MainMenu.tscn")
