extends Control

const SLOT_ROLES: Array[String] = ["GK", "DEF", "MID", "MID", "FWD", "GK", "DEF", "MID", "MID", "FWD"]

@onready var status_label: Label = $Margin/RootVBox/Header/StatusLabel
@onready var host_btn: Button = $Margin/RootVBox/ConnectBar/HostBtn
@onready var ip_input: LineEdit = $Margin/RootVBox/ConnectBar/IpInput
@onready var port_spin: SpinBox = $Margin/RootVBox/ConnectBar/PortSpin
@onready var join_btn: Button = $Margin/RootVBox/ConnectBar/JoinBtn
@onready var blue_list: VBoxContainer = $Margin/RootVBox/RosterHBox/BluePanel/BlueVBox/BlueList
@onready var red_list: VBoxContainer = $Margin/RootVBox/RosterHBox/RedPanel/RedVBox/RedList
@onready var start_btn: Button = $Margin/RootVBox/Footer/StartBtn
@onready var back_btn: Button = $Margin/RootVBox/Footer/BackBtn

const DISCOVERY := 47778
const QUERY := "SK321_FIND"
const OFFER := "SK321_DUEL"
var socket := PacketPeerUDP.new()
var searching := false
var hosting := false
var timeout := 0.0
var scan_left := 0.0
var addresses := ""

const PITCH := "res://levels/MainMatch.tscn"
var warming := false
var pitch_cache: PackedScene
var mode := Button.new()
var paste := Button.new()
var qr := TextureRect.new()

func _mode_changed(coop:bool) -> void:
	mode.text="CO-OP" if coop else "VERSUS"
	$Margin/RootVBox/RosterHBox/RedPanel/RedVBox/RedTitle.text="RED   /   BOTS" if coop else "RED   /   GUEST"
	_refresh_roster(NetworkManager.slot_profiles)

func _paste_ip() -> void:
	var ip := DisplayServer.clipboard_get().strip_edges()
	if _local_ip(ip):
		ip_input.text=ip
	else:
		status_label.text="Copy the host IP first"

func _ready() -> void:
	layout_direction=Control.LAYOUT_DIRECTION_LTR
	$Margin/RootVBox/Header/TitleLabel.text="LOCAL PLAY"
	$Margin/RootVBox/RosterHBox/BluePanel/BlueVBox/BlueTitle.text="BLUE   /   HOST"
	$Margin/RootVBox/RosterHBox/RedPanel/RedVBox/RedTitle.text="RED   /   GUEST"
	$Margin/RootVBox/RosterHBox/BluePanel/BlueVBox/BlueTitle.modulate=Color("73ceff")
	$Margin/RootVBox/RosterHBox/RedPanel/RedVBox/RedTitle.modulate=Color("ff8989")
	port_spin.hide()
	var bar := $Margin/RootVBox/ConnectBar
	bar.add_child(mode)
	bar.move_child(mode,0)
	mode.toggle_mode=true
	mode.custom_minimum_size.x=132
	mode.toggled.connect(_mode_changed)
	paste.text="Paste IP"
	paste.custom_minimum_size.x=110
	bar.add_child(paste)
	paste.pressed.connect(_paste_ip)
	qr.stretch_mode=TextureRect.STRETCH_KEEP_CENTERED
	qr.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	$Margin/RootVBox/RosterHBox.add_child(qr)
	$Margin/RootVBox/RosterHBox.move_child(qr,1)
	ip_input.text=NetworkManager.last_lan_ip
	ip_input.placeholder_text="Host IP or wait for auto-detect"
	ip_input.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_DEFAULT
	ip_input.max_length=15
	ip_input.text_submitted.connect(func(_address: String): _on_join_pressed())
	host_btn.text="HOST"
	join_btn.text="JOIN"
	host_btn.pressed.connect(_on_host_pressed)
	join_btn.pressed.connect(_on_join_pressed)
	back_btn.pressed.connect(_on_back_pressed)
	start_btn.pressed.connect(_on_start_pressed)
	EventBus.lobby_updated.connect(_on_lobby_updated)
	EventBus.net_disconnected.connect(_on_net_disconnected)
	EventBus.net_connected.connect(_on_net_connected)
	for btn in [mode,paste,host_btn,join_btn,start_btn,back_btn]:
		for state in ["normal","hover","pressed","disabled"]:
			var style := StyleBoxFlat.new()
			style.set_corner_radius_all(10)
			style.bg_color=Color("203547") if state=="disabled" else (Color("c5fc50") if state=="normal" else Color("92d746"))
			btn.add_theme_stylebox_override(state,style)
			btn.add_theme_color_override("font_"+("" if state=="normal" else state+"_")+"color",Color("9db2c2") if state=="disabled" else Color("0a141e"))
	var note := Label.new()
	note.text="Trusted Wi-Fi or hotspot   /   Host selects VERSUS or CO-OP   /   Scan host QR with camera, copy IP and paste"
	note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	note.modulate=Color("acc5d9")
	$Margin/RootVBox.add_child(note)
	$Margin/RootVBox.move_child(note,2)
	_reset_lobby()
	if OS.has_feature("pc"):
		warming=ResourceLoader.load_threaded_request(PITCH)==OK
		if warming:
			host_btn.disabled=true
			join_btn.disabled=true
			status_label.text="Loading pitch..."

func _reset_lobby() -> void:
	timeout=0
	hosting=false
	mode.disabled=false
	paste.disabled=false
	qr.hide()
	_mode_changed(mode.button_pressed)
	host_btn.disabled=false
	join_btn.disabled=false
	start_btn.disabled=true
	ip_input.editable=true
	status_label.text=NetworkManager.lan_notice if NetworkManager.lan_notice!="" else "Host on one device, then join on the other"
	NetworkManager.lan_notice=""
	_refresh_roster({})
	socket.close()
	socket=PacketPeerUDP.new()
	searching=socket.bind(0,"0.0.0.0")==OK
	if searching:
		socket.set_broadcast_enabled(true)
		socket.set_dest_address("255.255.255.255",DISCOVERY)
	scan_left=0

func _process(delta: float) -> void:
	if warming:
		if ResourceLoader.load_threaded_get_status(PITCH)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		pitch_cache=ResourceLoader.load_threaded_get(PITCH) as PackedScene
		warming=false
		host_btn.disabled=false
		join_btn.disabled=false
		status_label.text="Choose HOST or JOIN" if pitch_cache else "Pitch preload failed"
	if timeout>0:
		timeout-=delta
		if timeout<=0:
			NetworkManager.disconnect_match()
			status_label.text="No response. Check IP or try hosting on the phone."
	if not socket.is_bound():
		return
	if searching and not NetworkManager.is_online() and ip_input.text.is_empty():
		scan_left-=delta
		if scan_left<=0:
			socket.put_packet(QUERY.to_ascii_buffer())
			scan_left=1.5
	for i in mini(8,socket.get_available_packet_count()):
		var message := socket.get_packet().get_string_from_ascii()
		var address := socket.get_packet_ip()
		if hosting and message==QUERY and NetworkManager.peer_to_slot.size()==1:
			var port := socket.get_packet_port()
			socket.set_dest_address(address,port)
			socket.put_packet(OFFER.to_ascii_buffer())
		elif searching and message==OFFER and ip_input.text.is_empty() and not ip_input.has_focus() and _local_ip(address):
			ip_input.text=address
			status_label.text="Host found   /   Tap JOIN"

func _local_ip(ip: String) -> bool:
	if not ip.is_valid_ip_address() or ":" in ip:
		return false
	return ip.begins_with("192.168.") or ip.begins_with("10.") or (ip.begins_with("172.") and int(ip.get_slice(".",1)) in range(16,32))

func _close_keyboard() -> void:
	ip_input.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()

func _on_host_pressed() -> void:
	_close_keyboard()
	if warming or NetworkManager.is_online():
		return
	var local: Array[String]=[]
	for ip in IP.get_local_addresses():
		if _local_ip(ip):
			if ip.begins_with("192.168."):
				local.push_front(ip)
			else:
				local.append(ip)
	addresses="  /  ".join(local.slice(0,3))
	if addresses.is_empty():
		addresses="Check Wi-Fi or hotspot"
	hosting=true
	if NetworkManager.host_match(7777,true,mode.button_pressed)!=OK:
		hosting=false
		status_label.text="Port 7777 busy. Try again."
		return
	searching=false
	socket.close()
	socket=PacketPeerUDP.new()
	socket.bind(DISCOVERY,"0.0.0.0")
	mode.disabled=true
	paste.disabled=true
	host_btn.disabled=true
	join_btn.disabled=true
	ip_input.editable=false
	ip_input.text=local[0] if not local.is_empty() else ""
	if not local.is_empty():
		qr.texture=ImageTexture.create_from_image(preload("res://ui/LanAddressQR.gd").render(local[0]))
		qr.show()
	status_label.text="Waiting   /   "+addresses

func _on_join_pressed() -> void:
	_close_keyboard()
	if warming:
		return
	var address := ip_input.text.strip_edges()
	if not _local_ip(address) and address!="127.0.0.1":
		status_label.text="Enter the local IPv4 shown on the host"
		return
	if NetworkManager.is_online():
		return
	if NetworkManager.join_match(address,7777,true)!=OK:
		status_label.text="Could not connect"
		return
	socket.close()
	searching=false
	timeout=10.0
	status_label.text="Connecting to "+address
	mode.disabled=true
	paste.disabled=true
	host_btn.disabled=true
	join_btn.disabled=true
	ip_input.editable=false

func _on_net_connected() -> void:
	if not hosting:
		status_label.text="Connected   /   Waiting for roster"

func _on_net_disconnected() -> void:
	_reset_lobby()
	if status_label.text.begins_with("Host on"):
		status_label.text="Disconnected. Check Wi-Fi and try again."

func _on_lobby_updated(_roster: Dictionary) -> void:
	var profiles := NetworkManager.slot_profiles
	_refresh_roster(profiles)
	var ready_pair := profiles.has(4) and profiles.has(NetworkManager.guest_slot)
	start_btn.disabled=not (hosting and ready_pair)
	if ready_pair:
		mode.button_pressed=NetworkManager.lan_coop
		timeout=0
		status_label.text="Both ready   /   Start match" if hosting else ("BLUE MID" if NetworkManager.lan_coop else "RED FWD")+"   /   Waiting for host"
	elif hosting:
		status_label.text="Waiting   /   "+addresses

func _refresh_roster(profiles: Dictionary) -> void:
	for list in [blue_list,red_list]:
		for row in list.get_children():
			row.queue_free()
	for slot in 10:
		var label := Label.new()
		label.custom_minimum_size.y=34
		label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		var title := "BOT" if slot!=4 and slot!=(3 if mode.button_pressed else 9) else "Waiting..."
		if profiles.has(slot):
			title=str(profiles[slot].get("name","Player"))+"  #"+str(profiles[slot].get("jersey_number",10))
			label.modulate=Color("c5fc50")
		label.text="     "+SLOT_ROLES[slot]+"      "+title
		var list := blue_list if slot<5 else red_list
		list.add_child(label)

func _on_start_pressed() -> void:
	if hosting and NetworkManager.is_online() and NetworkManager.peer_to_slot.size()==2:
		start_btn.disabled=true
		NetworkManager.start_online_match.rpc()

func _exit_tree() -> void:
	socket.close()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_pressed()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode in [KEY_BACK,KEY_ESCAPE]:
			_on_back_pressed()

func _on_back_pressed() -> void:
	_close_keyboard()
	if NetworkManager != null and NetworkManager.has_method("disconnect_match"):
		NetworkManager.disconnect_match()
	get_tree().change_scene_to_file("res://ui/MainMenu.tscn")
