extends Control

const PLAYER_PREVIEW_SCENE: PackedScene = preload("res://entities/player/Player.tscn")
const STAT_KEYS: Array[String] = ["speed", "shot", "pass", "dribble", "stamina", "tackling"]
const STAT_LABELS: Dictionary = {
	"speed": "SPEED",
	"shot": "SHOT",
	"pass": "PASS",
	"dribble": "DRIBBLE",
	"stamina": "STAMINA",
	"tackling": "TACKLING"
}
const ROLES: Array[String] = ["FWD", "MID", "DEF", "GK"]
const HAIR_STYLES: Array[String] = ["short_fade", "spiky", "long_flow", "afro", "mohawk", "bald"]
const BEARD_STYLES: Array[String] = ["none", "stubble", "full_beard"]
const SKIN_SWATCHES: Array[String] = ["#F5CBA7", "#E0AC69", "#C68642", "#8D5524", "#5C3317"]
const HAIR_SWATCHES: Array[String] = ["#1E1E1E", "#4A2E1B", "#D4AF37", "#B83B28", "#E8E8E8"]
const BOOT_SWATCHES: Array[String] = ["#FF3B30", "#007AFF", "#34C759", "#FFCC00", "#FFFFFF"]
const KitBaker = preload("res://core/KitBaker.gd")
const KIT_PATTERNS = KitBaker.PATTERNS
const KIT_PRIMARY_SWATCHES: Array[String] = ["#1E88E5", "#E53935", "#00C853", "#FFD600", "#1A1A24"]
const KIT_SECONDARY_SWATCHES: Array[String] = ["#FFFFFF", "#111827", "#FFD600", "#00E5FF", "#E53935"]

@onready var active_info_label: Label = $Margin/RootVBox/Header/ActiveInfoLabel
@onready var credits_label: Label = $Margin/RootVBox/Header/CreditsLabel
@onready var slots_list: VBoxContainer = $Margin/RootVBox/BodyHBox/RosterPanel/RosterVBox/SlotsList
@onready var preview_stage: Node3D = $Margin/RootVBox/BodyHBox/PreviewPanel/PreviewViewportContainer/PreviewViewport/PreviewStage
@onready var upgrade_tab_btn: Button = $Margin/RootVBox/BodyHBox/UpgradePanel/UpgradeVBox/TabRow/UpgradeTabBtn
@onready var customize_tab_btn: Button = $Margin/RootVBox/BodyHBox/UpgradePanel/UpgradeVBox/TabRow/CustomizeTabBtn
@onready var stats_list: VBoxContainer = $Margin/RootVBox/BodyHBox/UpgradePanel/UpgradeVBox/StatsList
@onready var customize_box: VBoxContainer = $Margin/RootVBox/BodyHBox/UpgradePanel/UpgradeVBox/CustomizeScroll/CustomizeBox
@onready var play_btn: Button = $Margin/RootVBox/Footer/PlayBtn
@onready var play_online_btn: Button = $Margin/RootVBox/Footer/PlayOnlineBtn

@onready var create_modal: PanelContainer = $CreateModal
@onready var name_input: LineEdit = $CreateModal/ModalVBox/NameInput
@onready var role_option: OptionButton = $CreateModal/ModalVBox/RoleOption
@onready var jersey_spin: SpinBox = $CreateModal/ModalVBox/JerseyRow/JerseySpin
@onready var confirm_create_btn: Button = $CreateModal/ModalVBox/ModalBtns/ConfirmBtn
@onready var cancel_create_btn: Button = $CreateModal/ModalVBox/ModalBtns/CancelBtn

var _pending_create_slot: int = -1
var _active_right_tab: int = 0 # 0=Upgrade, 1=Customize, 2=Shop, 3=Quests, 4=Market
var _shop_tab_btn: Button = null
var _shop_scroll: ScrollContainer = null
var _shop_box: VBoxContainer = null
var _quests_tab_btn: Button = null
var _quests_scroll: ScrollContainer = null
var _quests_box: VBoxContainer = null
var _market_tab_btn: Button = null
var _market_scroll: ScrollContainer = null
var _market_box: VBoxContainer = null
var _market_status_text: String = ""
var _mystery_result_text: String = ""
var _mystery_result_color: Color = Color(1.0, 0.88, 0.35, 1.0)
var _preview_turntable: Node3D = null
var _preview_player: Node3D = null
var _preview_ball: BallController
var _kit_cache: Node
var _preview_kit: Dictionary = {}
var _preview_materials: Dictionary = {}
var _is_dragging_preview: bool = false
var _user_rotated_preview: bool = false
var _radar_chart: RadarChart = null
var _difficulty_btn: Button = null
var _time_btn: Button = null
var _practice_btn: Button = null
var _boss_btn: Button = null
var _settings_btn: Button = null
var _settings_panel: PanelContainer = null
var _sfx_btn: Button = null
var _haptics_btn: Button = null
var _perf_btn: Button = null
var _cam_btn: Button = null
var _speed_btn: Button
var _weather_btn: Button = null
var _division_badge: Label = null
var _league_label: Label = null
var _match_setup_panel: PanelContainer = null
var _ms_preview_card: PanelContainer = null
var _ms_preview_label: Label = null
var _ms_view: SubViewport
var _ms_pitch: Node3D
var _ms_camera: Camera3D
var _ms_key := ""
var _ms_format_btn: Button
var _ms_angle := 0
var _ms_caption: Label
var _ms_shade: ColorRect

var _ms_stadium_btn: Button = null
var _ms_pos_btn: Button = null
var _ms_diff_btn: Button = null
var _ms_time_btn: Button = null
var _ms_wx_btn: Button = null

var match_day := preload("res://ui/MatchDay.gd").new()

func _ready() -> void:
	EconomyGateway.market.changed.connect(_refresh_ui)
	if create_modal != null:
		create_modal.visible = false

	if role_option != null:
		role_option.clear()
		for r in ROLES:
			role_option.add_item(r)

	if upgrade_tab_btn != null:
		upgrade_tab_btn.pressed.connect(func():
			_active_right_tab = 0
			_update_right_panel_tabs()
		)
	if customize_tab_btn != null:
		customize_tab_btn.pressed.connect(func():
			_active_right_tab = 1
			_update_right_panel_tabs()
		)

	_setup_shop_tab()

	if play_btn != null:
		play_btn.pressed.connect(_on_play_pressed)
	if play_online_btn != null:
		play_online_btn.pressed.connect(_on_play_online_pressed)
	if confirm_create_btn != null:
		confirm_create_btn.pressed.connect(_on_confirm_create)
	if cancel_create_btn != null:
		cancel_create_btn.pressed.connect(func(): create_modal.visible = false)

	_apply_modern_theme()
	_setup_radar_chart()
	_setup_league_and_difficulty_ui()
	_setup_settings_modal()
	_setup_match_setup_modal()
	_setup_face_scan_modal()
	_refresh_ui()
	call_deferred("_setup_locker_room_preview")
	add_child(match_day)
	move_child(match_day, $Margin.get_index()+1)
	match_day.setup(self)
	var home := Button.new()
	home.text = "‹ HOME"
	home.custom_minimum_size = Vector2(98,44)
	_style_cta_button(home,Color("203b50"),Color("30546a"))
	home.pressed.connect(_show_home)
	$Margin/RootVBox/Header.add_child(home)
	$Margin/RootVBox/Header.move_child(home, 0)
	_match_setup_panel.visibility_changed.connect(match_day.refresh)
	_show_home()

func _show_home() -> void:
	$Margin.hide()
	match_day.show()
	match_day.refresh()

var _last_back_ms := -500
var _exit_prompt: ConfirmationDialog

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_close_top_modal()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode in [KEY_BACK, KEY_ESCAPE]:
			get_viewport().set_input_as_handled()
			_close_top_modal()

func _close_top_modal() -> void:
	var now := Time.get_ticks_msec()
	if not is_node_ready() or now - _last_back_ms < 180:
		return
	_last_back_ms = now
	if has_node("HudEditor"):
		get_node("HudEditor").queue_free()
		return
	if has_node("SeasonHub"):
		get_node("SeasonHub").queue_free()
		return
	if has_node("TeamSheet"):
		get_node("TeamSheet").close()
		return
	if _exit_prompt != null and _exit_prompt.visible:
		_exit_prompt.hide()
		return
	if _fs_file_dialog != null and _fs_file_dialog.visible:
		_fs_file_dialog.hide()
		return
	if _face_scan_panel != null and _face_scan_panel.visible:
		_face_scan_panel.visible = false
	elif _match_setup_panel != null and _match_setup_panel.visible:
		_match_setup_panel.visible = false
	elif _settings_panel != null and _settings_panel.visible:
		_settings_panel.visible = false
	elif create_modal != null and create_modal.visible:
		create_modal.visible = false
	elif not match_day.visible:
		_show_home()
	else:
		if _exit_prompt == null:
			_exit_prompt = ConfirmationDialog.new()
			_exit_prompt.title = "SoloKick"
			_exit_prompt.dialog_text = "Leave the game?"
			_exit_prompt.ok_button_text = "Exit"
			_exit_prompt.cancel_button_text = "Stay"
			add_child(_exit_prompt)
			_exit_prompt.confirmed.connect(func(): get_tree().quit())
		_exit_prompt.popup_centered(Vector2i(340,150))

var _face_scan_panel: PanelContainer = null
var _fs_front_path: String = ""
var _fs_side_path: String = ""
var _fs_front_lbl: Label = null
var _fs_side_lbl: Label = null
var _fs_status_lbl: Label = null
var _fs_file_dialog: FileDialog = null
var _fs_picking_side: bool = false
const FaceScan = preload("res://core/FaceScan.gd")
var _scan := FaceScan.new()
var _scan_button: Button

func _setup_face_scan_modal() -> void:
	add_child(_scan)
	_face_scan_panel = PanelContainer.new()
	_face_scan_panel.z_index = 20
	_face_scan_panel.name = "FaceScanPanel"
	_face_scan_panel.visible = false
	_face_scan_panel.set_anchors_preset(Control.PRESET_CENTER)
	_face_scan_panel.offset_left = -240.0
	_face_scan_panel.offset_top = -180.0
	_face_scan_panel.offset_right = 240.0
	_face_scan_panel.offset_bottom = 180.0
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.09, 0.14, 0.97)
	sb.border_color = Color(0.28, 0.85, 1.0, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	_face_scan_panel.add_theme_stylebox_override("panel", sb)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_face_scan_panel.add_child(vbox)

	var title: Label = Label.new()
	title.text = "STUDIO 001  /  FACE PHOTO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.28, 0.90, 1.0, 1.0))
	vbox.add_child(title)

	var front_row: HBoxContainer = HBoxContainer.new()
	front_row.add_theme_constant_override("separation", 8)
	var front_btn: Button = Button.new()
	front_btn.text = "FRONT PHOTO"
	front_btn.custom_minimum_size = Vector2(150, 38)
	front_btn.focus_mode = Control.FOCUS_NONE
	front_btn.pressed.connect(func():
		_fs_picking_side = false
		if _fs_file_dialog != null:
			_fs_file_dialog.popup_centered_ratio(0.75)
	)
	front_row.add_child(front_btn)
	_fs_front_lbl = Label.new()
	_fs_front_lbl.text = "No file selected"
	_fs_front_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fs_front_lbl.clip_text = true
	front_row.add_child(_fs_front_lbl)
	vbox.add_child(front_row)
	_studio_button(vbox,"USE FRONT PHOTO  /  OFFLINE",_use_front_photo)

	var side_row: HBoxContainer = HBoxContainer.new()
	side_row.add_theme_constant_override("separation", 8)
	var side_btn: Button = Button.new()
	side_btn.text = "SIDE PROFILE PHOTO"
	side_btn.custom_minimum_size = Vector2(150, 38)
	side_btn.focus_mode = Control.FOCUS_NONE
	side_btn.pressed.connect(func():
		_fs_picking_side = true
		if _fs_file_dialog != null:
			_fs_file_dialog.popup_centered_ratio(0.75)
	)
	side_row.add_child(side_btn)
	_fs_side_lbl = Label.new()
	_fs_side_lbl.text = "No file selected"
	_fs_side_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fs_side_lbl.clip_text = true
	side_row.add_child(_fs_side_lbl)
	vbox.add_child(side_row)

	_fs_status_lbl = Label.new()
	_fs_status_lbl.custom_minimum_size = Vector2(420, 44)
	_fs_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fs_status_lbl.text = "One photo stays on this device. For automatic fitting, select a second view at 35° and run the service on localhost:42841."
	_scan.progress.connect(func(message: String): _fs_status_lbl.text = message)
	_fs_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fs_status_lbl.add_theme_font_size_override("font_size", 13)
	_fs_status_lbl.add_theme_color_override("font_color", Color(0.80, 0.90, 0.96, 0.9))
	vbox.add_child(_fs_status_lbl)

	var gen_btn: Button = Button.new()
	_scan_button = gen_btn
	gen_btn.text = "FIT TWO PHOTOS  /  LOCAL SERVER"
	gen_btn.custom_minimum_size = Vector2(0, 42)
	gen_btn.focus_mode = Control.FOCUS_NONE
	_style_cta_button(gen_btn, Color(0.12, 0.68, 0.42, 1.0), Color(0.18, 0.82, 0.50, 1.0))
	gen_btn.pressed.connect(_on_generate_face_avatar)
	vbox.add_child(gen_btn)
	var clear := Button.new()
	clear.text = "REMOVE LOCAL FACE"
	clear.pressed.connect(_remove_scan)
	vbox.add_child(clear)

	var close_btn: Button = Button.new()
	close_btn.text = "CLOSE"
	close_btn.custom_minimum_size = Vector2(0, 36)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(func(): _face_scan_panel.visible = false)
	vbox.add_child(close_btn)

	add_child(_face_scan_panel)

	_fs_file_dialog = FileDialog.new()
	_fs_file_dialog.use_native_dialog = true
	_fs_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_fs_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_fs_file_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Image Files"])
	_fs_file_dialog.file_selected.connect(func(path: String):
		if _fs_picking_side:
			_fs_side_path = path
			if _fs_side_lbl != null:
				_fs_side_lbl.text = path.get_file()
		else:
			_fs_front_path = path
			if _fs_front_lbl != null:
				_fs_front_lbl.text = path.get_file()
	)
	add_child(_fs_file_dialog)

func _on_generate_face_avatar() -> void:
	if _scan.busy:
		return
	var slot := ProfileManager.active_slot_id
	var profile := ProfileManager.get_active_profile()
	_scan_button.disabled = true
	var result: Dictionary = await _scan.generate(_fs_front_path, _fs_side_path)
	_scan_button.disabled = false
	if not result.get("ok", false):
		_fs_status_lbl.text = result.get("reason", "Scan failed.")
		return
	if slot != ProfileManager.active_slot_id or not is_same(profile, ProfileManager.get_active_profile()) or not _face_scan_panel.visible:
		FaceScan.remove(result.face_id)
		_fs_status_lbl.text = "Scan cancelled."
		return
	_install_face(result)


func _use_front_photo() -> void:
	if _scan.busy:
		return
	var result := FaceScan.local_photo(_fs_front_path)
	if not result.get("ok",false):
		_fs_status_lbl.text = result.reason
		return
	_install_face(result)


func _install_face(result: Dictionary) -> void:
	var profile := ProfileManager.get_active_profile()
	var old: Dictionary = profile.appearance
	var previous_id: String = old.get("face_id", "")
	var before := Studio.normalize(old.get("pre_scan_studio",old.get("studio")))
	var look := Studio.normalize(old.get("studio"))
	for key in Studio.FACE:
		if result.get("shapes",{}).has(key):
			look[key] = result.shapes[key]
	var fit := FaceScan.fit({})
	if result.get("photo",false):
		fit.scale = 0.68
	if not EconomyGateway.buy_or_equip_skin("studio_001"):
		FaceScan.remove(result.face_id)
		_fs_status_lbl.text = "Switch to an offline player to use Studio."
		return
	ProfileManager.update_active_appearance({
		"face_id":result.face_id, "skin_tone":result.get("skin_tone",old.skin_tone),
		"face_fit":fit, "studio":look, "pre_scan_studio":before,
		"pre_scan_tone":old.get("pre_scan_tone",old.skin_tone),
		"pre_scan_model":old.custom_model_id if previous_id.is_empty() else old.get("pre_scan_model",""),
	})
	FaceScan.remove(previous_id)
	_clear_scan_paths()
	_face_scan_panel.hide()
	_active_right_tab = 1
	_studio_page = "Photo"
	_refresh_ui()
	customize_box.get_parent().set_deferred("scroll_vertical",0)


func _fit_value(value: float, key: String, dna: Dictionary) -> void:
	dna.face_fit[key] = value
	_save_appearance(dna)


func _align_eyes(dna: Dictionary) -> void:
	var photo := FaceScan.portrait(dna.face_id)
	if photo == null:
		return
	var popup := PopupPanel.new()
	add_child(popup)
	popup.popup_hide.connect(popup.queue_free)
	var column := VBoxContainer.new()
	popup.add_child(column)
	var hint := Label.new()
	hint.text = "Tap the eye on the left, then the right"
	column.add_child(hint)
	var view := TextureRect.new()
	view.texture = photo
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.custom_minimum_size = Vector2(460,440)
	view.mouse_filter = Control.MOUSE_FILTER_STOP
	column.add_child(view)
	var points: Array[Vector2] = []
	view.gui_input.connect(func(event: InputEvent):
		if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
			return
		var size_px := photo.get_size()
		var factor := minf(view.size.x/size_px.x,view.size.y/size_px.y)
		var pos: Vector2 = (event.position - (view.size-size_px*factor)*0.5)/factor
		if not Rect2(Vector2.ZERO,size_px).has_point(pos):
			return
		if points.is_empty():
			points.append(pos)
			hint.text = "Now tap the eye on the right"
			return
		if pos.x <= points[0].x + 4:
			points.clear()
			hint.text = "Try again from left to right"
			return
		dna.face_fit = FaceScan.from_eyes(points[0],pos,size_px)
		_save_appearance(dna)
		popup.hide()
		_studio_redraw()
	)
	popup.popup_centered()

func _photo_controls(dna: Dictionary) -> void:
	if str(dna.get("face_id","")).is_empty():
		return
	dna.face_fit = FaceScan.fit(dna.get("face_fit"))
	_studio_button(customize_box,"Align eyes on photo",_align_eyes.bind(dna))
	var mirror := CheckButton.new()
	mirror.text = "Mirror photo"
	mirror.button_pressed = dna.face_fit.mirror
	mirror.toggled.connect(func(enabled: bool):
		dna.face_fit.mirror = enabled
		_save_appearance(dna)
	)
	customize_box.add_child(mirror)
	for key in ["strength","scale","x","y"]:
		var title := str({"strength":"Blend","scale":"Crop size","x":"Horizontal","y":"Vertical"}[key])
		_add_slider_row(title,0.12 if key=="scale" else 0.0,1.6 if key=="scale" else 1.0,0.01,dna.face_fit[key],_fit_value.bind(key,dna))
	_studio_button(customize_box,"Reset alignment",func():
		dna.face_fit = FaceScan.fit({})
		_save_appearance(dna)
		_studio_redraw()
	)
	_studio_button(customize_box,"Remove local face",_remove_scan)


func _clear_scan_paths() -> void:
	_fs_front_path = ""
	_fs_side_path = ""
	_fs_front_lbl.text = "No file selected"
	_fs_side_lbl.text = "No file selected"


func _remove_scan() -> void:
	if _scan.busy:
		return
	var data: Dictionary = ProfileManager.get_active_profile().appearance
	var look := Studio.normalize(data.get("studio"))
	if data.has("pre_scan_studio"):
		for key in Studio.FACE:
			look[key] = data.pre_scan_studio.get(key,0.0)
	FaceScan.remove(data.get("face_id", ""))
	if not str(data.get("face_id", "")).is_empty():
		ProfileManager.update_active_appearance({
			"face_id": "", "studio":look, "skin_tone": data.get("pre_scan_tone", data.skin_tone),
			"custom_model_id": data.custom_model_id if data.custom_model_id != "" else data.get("pre_scan_model", ""),
			"pre_scan_tone": "", "pre_scan_model": "",
		})
		_refresh_ui()
	_clear_scan_paths()
	_fs_status_lbl.text = "Local face cleared."


func _setup_match_setup_modal() -> void:
	_match_setup_panel = PanelContainer.new()
	_match_setup_panel.name = "MatchSetupPanel"
	_match_setup_panel.visible = false
	_match_setup_panel.set_anchors_preset(Control.PRESET_CENTER)
	_match_setup_panel.offset_left = -552
	_match_setup_panel.offset_top = -251
	_match_setup_panel.offset_right = 552
	_match_setup_panel.offset_bottom = 251
	_ms_shade = ColorRect.new()
	_ms_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ms_shade.color = Color(0.01,0.03,0.05,0.91)
	_ms_shade.hide()
	add_child(_ms_shade)
	_match_setup_panel.visibility_changed.connect(_on_setup_visibility)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.09, 0.14, 0.97)
	sb.border_color = Color(0.22, 0.94, 0.68, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	_match_setup_panel.add_theme_stylebox_override("panel", sb)

	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 24)
	_match_setup_panel.add_child(layout)
	var visual := VBoxContainer.new()
	visual.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	visual.add_theme_constant_override("separation",10)
	layout.add_child(visual)
	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size.x = 368
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_child(vbox)
	var top := HBoxContainer.new()
	visual.add_child(top)
	_ms_caption = Label.new()
	_ms_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ms_caption.add_theme_font_size_override("font_size",22)
	_ms_caption.add_theme_color_override("font_color", Color("c5fc50"))
	top.add_child(_ms_caption)
	var angle := Button.new()
	angle.name = "ViewAngle"
	angle.text = "VIEW   /   WIDE"
	angle.custom_minimum_size = Vector2(166,42)
	angle.pressed.connect(func():
		_ms_angle = (_ms_angle+1)%3
		angle.text = ["VIEW   /   WIDE","VIEW   /   GOAL","VIEW   /   TOP"][_ms_angle]
		_frame_pitch()
	)
	top.add_child(angle)

	var title: Label = Label.new()
	title.text = "MATCH SETUP"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.32, 0.95, 0.62, 1.0))
	vbox.add_child(title)

	_ms_preview_card = PanelContainer.new()
	_ms_preview_card.custom_minimum_size = Vector2(620,352)
	_ms_preview_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	visual.add_child(_ms_preview_card)
	var vpc := SubViewportContainer.new()
	vpc.stretch = true
	_ms_view = SubViewport.new()
	_ms_view.own_world_3d = true
	if not bool(ProfileManager.settings.get("performance_mode",false)):
		_ms_view.msaa_3d = Viewport.MSAA_2X
	_ms_view.size = Vector2i(650,370)
	vpc.add_child(_ms_view)
	_ms_preview_card.add_child(vpc)
	_ms_camera = Camera3D.new()
	_ms_view.add_child(_ms_camera)
	_ms_camera.current = true
	_ms_preview_label = Label.new()
	_ms_preview_label.add_theme_font_size_override("font_size",16)
	_ms_preview_label.add_theme_color_override("font_color", Color("bdcede"))
	visual.add_child(_ms_preview_label)

	var duration := HBoxContainer.new()
	duration.layout_direction = Control.LAYOUT_DIRECTION_LTR
	duration.alignment = BoxContainer.ALIGNMENT_CENTER
	duration.add_theme_constant_override("separation", 10)
	visual.add_child(duration)
	var win_value := Label.new()
	win_value.custom_minimum_size.x = 103
	win_value.add_theme_color_override("font_color",Color("c5fc50"))
	win_value.add_theme_font_size_override("font_size",15)
	var clock := Label.new()
	clock.custom_minimum_size.x = 164
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock.add_theme_font_size_override("font_size", 20)
	var refresh := func():
		var seconds := GameManager.offline_half_seconds
		win_value.text = "WIN  +%d CR" % roundi(ProfileManager.BASE_WIN_CREDITS*ProfileManager.match_factor(seconds))
		clock.text = "PER HALF   %02d:%02d" % [seconds / 60, seconds % 60]
	for step in [-60,-5,0,5,60]:
		if step == 0:
			duration.add_child(clock)
			continue
		var adjust := Button.new()
		adjust.custom_minimum_size = Vector2(68,46)
		adjust.text = ["-1 min","-5 s","+5 s","+1 min"][[-60,-5,5,60].find(step)]
		_style_cta_button(adjust,Color("183345"),Color("26566a"))
		adjust.pressed.connect(func():
			GameManager.offline_half_seconds = clampi(GameManager.offline_half_seconds + step,30,2700)
			refresh.call()
		)
		duration.add_child(adjust)
	duration.add_child(win_value)
	refresh.call()

	_ms_format_btn = Button.new()
	_ms_format_btn.custom_minimum_size = Vector2(0, 48)
	_ms_format_btn.focus_mode = Control.FOCUS_NONE
	_ms_format_btn.pressed.connect(func():
		if GameManager != null:
			var cur_s: int = int(GameManager.get("team_size"))
			var next_s: int = 7 if cur_s == 5 else (11 if cur_s == 7 else 5)
			GameManager.set("team_size", next_s)
		_refresh_match_setup_ui()
	)
	vbox.add_child(_ms_format_btn)

	_ms_stadium_btn = Button.new()
	_ms_stadium_btn.custom_minimum_size = Vector2(0, 48)
	_ms_stadium_btn.focus_mode = Control.FOCUS_NONE
	_ms_stadium_btn.pressed.connect(func():
		if GameManager != null:
			var cur_st: int = int(GameManager.get("selected_stadium"))
			GameManager.set("selected_stadium", (cur_st + 1) % 3)
		_refresh_match_setup_ui()
	)
	vbox.add_child(_ms_stadium_btn)

	_ms_pos_btn = Button.new()
	_ms_pos_btn.custom_minimum_size = Vector2(0, 38)
	_ms_pos_btn.focus_mode = Control.FOCUS_NONE
	_ms_pos_btn.pressed.connect(func():
		if ProfileManager != null:
			var prof: Dictionary = ProfileManager.get_active_profile()
			var cur_r: String = str(prof.get("role", "FWD"))
			var idx: int = ROLES.find(cur_r)
			prof["role"] = ROLES[(idx + 1) % ROLES.size()]
			if ProfileManager.has_method("save_profiles"):
				ProfileManager.save_profiles()
			_refresh_ui()
		_refresh_match_setup_ui()
	)
	vbox.add_child(_ms_pos_btn)

	_ms_diff_btn = Button.new()
	_ms_diff_btn.custom_minimum_size = Vector2(0, 38)
	_ms_diff_btn.focus_mode = Control.FOCUS_NONE
	_ms_diff_btn.pressed.connect(func():
		_on_cycle_difficulty()
		_refresh_match_setup_ui()
	)
	vbox.add_child(_ms_diff_btn)

	var env_row: HBoxContainer = HBoxContainer.new()
	env_row.add_theme_constant_override("separation", 10)
	_ms_time_btn = Button.new()
	_ms_time_btn.custom_minimum_size = Vector2(0, 38)
	_ms_time_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ms_time_btn.focus_mode = Control.FOCUS_NONE
	_ms_time_btn.pressed.connect(func():
		_on_cycle_time()
		_refresh_match_setup_ui()
	)
	env_row.add_child(_ms_time_btn)

	_ms_wx_btn = Button.new()
	_ms_wx_btn.custom_minimum_size = Vector2(0, 38)
	_ms_wx_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ms_wx_btn.focus_mode = Control.FOCUS_NONE
	_ms_wx_btn.pressed.connect(func():
		if GameManager != null:
			var cur_w: int = int(GameManager.get("weather_mode"))
			GameManager.set("weather_mode", (cur_w + 1) % 3)
		_refresh_match_setup_ui()
	)
	env_row.add_child(_ms_wx_btn)
	vbox.add_child(env_row)

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	var cancel_b: Button = Button.new()
	cancel_b.custom_minimum_size = Vector2(120, 46)
	cancel_b.focus_mode = Control.FOCUS_NONE
	cancel_b.text = "CANCEL"
	cancel_b.pressed.connect(func(): _match_setup_panel.visible = false)
	btn_row.add_child(cancel_b)
	var tactics := Button.new()
	tactics.text = "TACTICS"
	tactics.custom_minimum_size = Vector2(100,46)
	tactics.pressed.connect(func(): preload("res://ui/TeamSheet.gd").new().open(self))
	btn_row.add_child(tactics)

	var kick_b: Button = Button.new()
	kick_b.custom_minimum_size = Vector2(0, 46)
	kick_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kick_b.focus_mode = Control.FOCUS_NONE
	kick_b.text = "KICK OFF!"
	_style_cta_button(kick_b, Color("c5fc50"), Color("dafd95"))
	kick_b.add_theme_color_override("font_color",Color("10202d"))
	kick_b.add_theme_color_override("font_hover_color",Color("10202d"))
	kick_b.add_theme_color_override("font_pressed_color",Color("10202d"))
	for choice in [_ms_format_btn,_ms_stadium_btn,_ms_pos_btn,_ms_diff_btn,_ms_time_btn,_ms_wx_btn,angle,cancel_b,tactics]:
		choice.custom_minimum_size.y = 48
		choice.add_theme_font_size_override("font_size",16)
		choice.add_theme_color_override("font_color",Color("edf6ff"))
		_style_cta_button(choice,Color("183345"),Color("26566a"))
	kick_b.pressed.connect(_launch_offline_match)
	btn_row.add_child(kick_b)
	vbox.add_child(btn_row)

	add_child(_match_setup_panel)
	_refresh_match_setup_ui()

func _refresh_match_setup_ui() -> void:
	if play_btn != null:
		play_btn.text = "PLAY %dv%d OFFLINE" % [GameManager.team_size,GameManager.team_size]
	if _ms_format_btn != null and GameManager != null:
		var ts: int = int(GameManager.get("team_size"))
		if ts != 5 and ts != 7 and ts != 11:
			ts = 5
		_ms_format_btn.text = "FORMAT    /    %dv%d    ›" % [ts, ts]
	if _ms_stadium_btn != null and GameManager != null:
		var st_name: String = GameManager.get_stadium_name() if GameManager.has_method("get_stadium_name") else "STREET CAGE"
		_ms_stadium_btn.text = "STADIUM    /    %s    ›" % st_name
	if _ms_pos_btn != null and ProfileManager != null:
		var prof: Dictionary = ProfileManager.get_active_profile()
		_ms_pos_btn.text = "YOUR POSITION: %s" % str(prof.get("role", "FWD"))
	if _ms_diff_btn != null and GameManager != null and GameManager.has_method("get_ai_difficulty_name"):
		_ms_diff_btn.text = "DIFFICULTY: %s" % GameManager.get_ai_difficulty_name()
	if _ms_time_btn != null and GameManager != null and GameManager.has_method("get_stadium_time_name"):
		_ms_time_btn.text = "TIME: %s" % GameManager.get_stadium_time_name()
	if _ms_wx_btn != null and GameManager != null and GameManager.has_method("get_weather_name"):
		_ms_wx_btn.text = "WX: %s" % GameManager.get_weather_name()

	if _ms_preview_card != null and _ms_preview_label != null and GameManager != null:
		_ms_caption.text = GameManager.get_stadium_name()
		_ms_preview_label.text = "%d × %d m    /    %s    /    %s    /    %s" % [
			GameManager.get_pitch_width(), GameManager.get_pitch_length(),
			GameManager.get_stadium_time_name(), GameManager.get_weather_name(),
			GameManager.get_team_mentality_name()]
		if _match_setup_panel.visible:
			_refresh_pitch()


func _on_setup_visibility() -> void:
	if _match_setup_panel.visible:
		_ms_shade.show()
		_refresh_pitch()
	else:
		_ms_shade.hide()
		_ms_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_clear_preview()


func _clear_preview() -> void:
	if is_instance_valid(_ms_pitch):
		_ms_view.remove_child(_ms_pitch)
		_ms_pitch.queue_free()
	_ms_pitch = null
	_ms_key = ""


func _refresh_pitch() -> void:
	var key := str([GameManager.selected_stadium,GameManager.team_size,GameManager.stadium_time_mode,GameManager.weather_mode])
	if key == _ms_key and is_instance_valid(_ms_pitch):
		return
	_clear_preview()
	_ms_key = key
	_ms_pitch = preload("res://levels/Pitch5v5.tscn").instantiate()
	_ms_pitch.set("preview",true)
	_ms_view.add_child(_ms_pitch)
	_ms_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_frame_pitch()


func _frame_pitch() -> void:
	var l: float = GameManager.get_pitch_length()
	var w: float = GameManager.get_pitch_width()
	_ms_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var eye := Vector3(1,0.87,0.29)
	_ms_camera.size = (w+14)*0.70 + (l+10)*0.20 + 7.0
	if GameManager.selected_stadium == 1:
		_ms_camera.size += 5.0
	if _ms_angle == 1:
		_ms_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		_ms_camera.fov = 54
		eye = Vector3(0,5.6,l*0.5+1.8)
		_ms_camera.look_at_from_position(eye,Vector3(0,0,-l*0.12),Vector3.UP)
		return
	if _ms_angle == 2:
		eye = Vector3(0.01,1.0,0)
		_ms_camera.size = maxf(w+7,(l+9)/1.60)
	var focus := Vector3(0,1,0)
	if GameManager.selected_stadium == 1 and _ms_angle == 0:
		focus.x -= w*0.13
	_ms_camera.look_at_from_position(focus + eye.normalized()*115.0,focus,Vector3.UP)


func _setup_settings_modal() -> void:
	var header: HBoxContainer = get_node_or_null("Margin/RootVBox/Header") as HBoxContainer
	if header != null:
		_division_badge = Label.new()
		_division_badge.name = "DivisionBadge"
		_division_badge.text = "★ BRONZE"
		_division_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_division_badge.add_theme_font_size_override("font_size", 16)
		if ResourceLoader.exists("res://assets/fonts/Sora-VF.subset.woff2"):
			_division_badge.add_theme_font_override("font", load("res://assets/fonts/Sora-VF.subset.woff2"))
		header.add_child(_division_badge)
		header.move_child(_division_badge, 1)

		_settings_btn = Button.new()
		_settings_btn.name = "SettingsBtn"
		_settings_btn.custom_minimum_size = Vector2(120, 40)
		_settings_btn.focus_mode = Control.FOCUS_NONE
		_settings_btn.text = "SETTINGS"
		_settings_btn.pressed.connect(func():
			_refresh_settings_ui()
			if _settings_panel != null:
				_settings_panel.visible = true
		)
		header.add_child(_settings_btn)

	_settings_panel = PanelContainer.new()
	_settings_panel.name = "SettingsPanel"
	_settings_panel.visible = false
	_settings_panel.set_anchors_preset(Control.PRESET_CENTER)
	_settings_panel.offset_left = -220.0
	_settings_panel.offset_top = -310.0
	_settings_panel.offset_right = 220.0
	_settings_panel.offset_bottom = 310.0
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.09, 0.14, 0.96)
	sb.border_color = Color(0.32, 0.95, 0.62, 0.7)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	_settings_panel.add_theme_stylebox_override("panel", sb)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_settings_panel.add_child(vbox)

	var title: Label = Label.new()
	title.text = "SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(title)

	_sfx_btn = Button.new()
	_sfx_btn.custom_minimum_size = Vector2(0, 42)
	_sfx_btn.focus_mode = Control.FOCUS_NONE
	_sfx_btn.pressed.connect(func():
		var cur: bool = bool(_get_setting("sfx_enabled", true))
		_patch_setting({"sfx_enabled": not cur})
	)
	vbox.add_child(_sfx_btn)

	_haptics_btn = Button.new()
	_haptics_btn.custom_minimum_size = Vector2(0, 42)
	_haptics_btn.focus_mode = Control.FOCUS_NONE
	_haptics_btn.pressed.connect(func():
		var cur: bool = bool(_get_setting("haptics_enabled", true))
		_patch_setting({"haptics_enabled": not cur})
	)
	vbox.add_child(_haptics_btn)

	_perf_btn = Button.new()
	_perf_btn.custom_minimum_size = Vector2(0, 42)
	_perf_btn.focus_mode = Control.FOCUS_NONE
	_perf_btn.pressed.connect(func():
		var cur: bool = bool(_get_setting("performance_mode", false))
		_patch_setting({"performance_mode": not cur})
	)
	vbox.add_child(_perf_btn)

	_cam_btn = Button.new()
	_cam_btn.custom_minimum_size = Vector2(0, 42)
	_cam_btn.focus_mode = Control.FOCUS_NONE
	_cam_btn.pressed.connect(func():
		var cur: int = int(_get_setting("default_camera", 0))
		_patch_setting({"default_camera": (cur + 1) % 4})
	)
	vbox.add_child(_cam_btn)

	_weather_btn = Button.new()
	_weather_btn.custom_minimum_size = Vector2(0, 40)
	_weather_btn.focus_mode = Control.FOCUS_NONE
	_weather_btn.pressed.connect(func():
		if GameManager != null:
			var cur_w: int = int(GameManager.get("weather_mode"))
			GameManager.set("weather_mode", (cur_w + 1) % 3)
		_refresh_settings_ui()
	)
	var pace_row := HBoxContainer.new()
	vbox.add_child(pace_row)
	_weather_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pace_row.add_child(_weather_btn)
	_speed_btn = Button.new()
	_speed_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speed_btn.pressed.connect(func():
		ProfileManager.cycle_game_speed()
		_refresh_settings_ui()
	)
	pace_row.add_child(_speed_btn)

	# Touch Controls Customizer (Button Size, Joystick Sensitivity, Reset)
	var btn_size_row: HBoxContainer = HBoxContainer.new()
	var bs_lbl: Label = Label.new()
	bs_lbl.text = "BTN SIZE"
	bs_lbl.custom_minimum_size = Vector2(96, 28)
	btn_size_row.add_child(bs_lbl)
	var bs_slider: HSlider = HSlider.new()
	bs_slider.min_value = 0.75
	bs_slider.max_value = 1.35
	bs_slider.step = 0.05
	bs_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tl_init: Dictionary = _get_setting("touch_layout", {}) if (_get_setting("touch_layout", {}) is Dictionary) else {}
	bs_slider.value = float(tl_init.get("button_scale", 1.0))
	bs_slider.value_changed.connect(func(v: float):
		var tl: Dictionary = _get_setting("touch_layout", {}).duplicate(true) if (_get_setting("touch_layout", {}) is Dictionary) else {}
		tl["button_scale"] = v
		_patch_setting({"touch_layout": tl})
	)
	btn_size_row.add_child(bs_slider)
	vbox.add_child(btn_size_row)

	var sens_row: HBoxContainer = HBoxContainer.new()
	var sn_lbl: Label = Label.new()
	sn_lbl.text = "JOY SENS"
	sn_lbl.custom_minimum_size = Vector2(96, 28)
	sens_row.add_child(sn_lbl)
	var sn_slider: HSlider = HSlider.new()
	sn_slider.min_value = 0.70
	sn_slider.max_value = 1.50
	sn_slider.step = 0.05
	sn_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sn_slider.value = float(tl_init.get("joystick_sensitivity", 1.0))
	sn_slider.value_changed.connect(func(v: float):
		var tl: Dictionary = _get_setting("touch_layout", {}).duplicate(true) if (_get_setting("touch_layout", {}) is Dictionary) else {}
		tl["joystick_sensitivity"] = v
		_patch_setting({"touch_layout": tl})
	)
	sens_row.add_child(sn_slider)
	vbox.add_child(sens_row)

	var edit_hud := Button.new()
	edit_hud.text = "EDIT HUD"
	edit_hud.custom_minimum_size.y = 42
	edit_hud.pressed.connect(func():
		if not has_node("HudEditor"):
			var editor := preload("res://ui/HudEditor.gd").new()
			editor.name = "HudEditor"
			add_child(editor)
	)
	vbox.add_child(edit_hud)
	var reset_tl_btn: Button = Button.new()
	reset_tl_btn.custom_minimum_size = Vector2(0, 36)
	reset_tl_btn.focus_mode = Control.FOCUS_NONE
	reset_tl_btn.text = "RESET TOUCH LAYOUT"
	reset_tl_btn.pressed.connect(func():
		_patch_setting({"touch_layout": {"button_scale": 1.0, "joystick_sensitivity": 1.0, "offsets": {}}})
		bs_slider.value = 1.0
		sn_slider.value = 1.0
	)
	vbox.add_child(reset_tl_btn)

	var close_btn: Button = Button.new()
	close_btn.custom_minimum_size = Vector2(0, 42)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.text = "CLOSE"
	close_btn.pressed.connect(func(): _settings_panel.visible = false)
	vbox.add_child(close_btn)

	add_child(_settings_panel)
	_refresh_settings_ui()

func _get_setting(key: String, default_val: Variant) -> Variant:
	if ProfileManager != null:
		var st: Variant = ProfileManager.get("settings")
		if st is Dictionary:
			return st.get(key, default_val)
	return default_val

func _patch_setting(patch: Dictionary) -> void:
	if ProfileManager != null and ProfileManager.has_method("update_settings"):
		ProfileManager.update_settings(patch)
	_refresh_settings_ui()

func _refresh_settings_ui() -> void:
	var cam_names: Array[String] = ["THIRD_PERSON", "BROADCAST", "PRO_HIGH", "TOP_DOWN"]
	if _sfx_btn != null:
		_sfx_btn.text = "SFX AUDIO: %s" % ("ON" if bool(_get_setting("sfx_enabled", true)) else "OFF")
	if _haptics_btn != null:
		_haptics_btn.text = "VIBRATION (HAPTICS): %s" % ("ON" if bool(_get_setting("haptics_enabled", true)) else "OFF")
	if _perf_btn != null:
		_perf_btn.text = "GRAPHICS: %s" % ("PERFORMANCE (30 FPS)" if bool(_get_setting("performance_mode", false)) else "HIGH (60 FPS)")
	if _cam_btn != null:
		var cid: int = clampi(int(_get_setting("default_camera", 0)), 0, 3)
		_cam_btn.text = "DEFAULT CAMERA: %s" % cam_names[cid]
	if _speed_btn != null:
		_speed_btn.text = "SPEED  %d%%" % int(ProfileManager.settings.get("game_speed",95))
	if _weather_btn != null:
		var w_name: String = GameManager.get_weather_name() if (GameManager != null and GameManager.has_method("get_weather_name")) else "CLEAR"
		_weather_btn.text = "WEATHER: %s" % w_name

func _apply_modern_theme() -> void:
	var body_font: Font = load("res://assets/fonts/Figtree-VF.subset.woff2") if ResourceLoader.exists("res://assets/fonts/Figtree-VF.subset.woff2") else null
	var display_font: Font = load("res://assets/fonts/Sora-VF.subset.woff2") if ResourceLoader.exists("res://assets/fonts/Sora-VF.subset.woff2") else null

	if body_font != null:
		var ui_theme: Theme = Theme.new()
		ui_theme.default_font = body_font
		ui_theme.default_font_size = 15
		theme = ui_theme

	if display_font != null:
		var title_lbl: Label = get_node_or_null("Margin/RootVBox/Header/TitleLabel") as Label
		if title_lbl != null:
			title_lbl.add_theme_font_override("font", display_font)
			title_lbl.add_theme_color_override("font_color", Color("c5fc50"))
		if credits_label != null:
			credits_label.add_theme_font_override("font", display_font)
			credits_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30, 1.0))
		if play_btn != null:
			play_btn.add_theme_font_override("font", display_font)
		if play_online_btn != null:
			play_online_btn.add_theme_font_override("font", display_font)

	# Top glowing emerald/cyan broadcast accent bar
	var top_bar_accent: ColorRect = ColorRect.new()
	top_bar_accent.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar_accent.offset_bottom = 3.0
	top_bar_accent.color = Color(0.22, 0.94, 0.68, 0.95)
	top_bar_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_bar_accent)

	# Sleek dark-glass rounded panels
	var panel_paths: Array[String] = [
		"Margin/RootVBox/BodyHBox/RosterPanel",
		"Margin/RootVBox/BodyHBox/PreviewPanel",
		"Margin/RootVBox/BodyHBox/UpgradePanel",
		"CreateModal"
	]
	for p_path in panel_paths:
		var p: PanelContainer = get_node_or_null(p_path) as PanelContainer
		if p != null:
			var sb: StyleBoxFlat = StyleBoxFlat.new()
			sb.bg_color = Color("102233")
			sb.border_color = Color("2d4a5c")
			sb.set_border_width_all(2)
			sb.set_corner_radius_all(16)
			sb.content_margin_left = 10
			sb.content_margin_right = 10
			sb.content_margin_top = 8
			sb.content_margin_bottom = 8
			p.add_theme_stylebox_override("panel", sb)

	# Highlight the active roster.
	var roster_panel: PanelContainer = get_node_or_null("Margin/RootVBox/BodyHBox/RosterPanel") as PanelContainer
	if roster_panel != null:
		var rsb: StyleBoxFlat = roster_panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		rsb.border_color = Color("a2cf52")
		roster_panel.add_theme_stylebox_override("panel", rsb)

	# Subtle holo shader on 3D Locker Room preview panel + DRAG 360° pill hint
	var preview_panel: PanelContainer = get_node_or_null("Margin/RootVBox/BodyHBox/PreviewPanel") as PanelContainer
	if preview_panel != null:
		if ResourceLoader.exists("res://shaders/holo_panel.gdshader"):
			var holo_mat: ShaderMaterial = ShaderMaterial.new()
			holo_mat.shader = load("res://shaders/holo_panel.gdshader")
			preview_panel.material = holo_mat
		var drag_hint: Label = Label.new()
		drag_hint.text = "⟲ DRAG 360°"
		drag_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		drag_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		drag_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		drag_hint.add_theme_font_size_override("font_size", 12)
		drag_hint.add_theme_color_override("font_color", Color(0.70, 0.92, 1.0, 0.72))
		drag_hint.size_flags_vertical = Control.SIZE_SHRINK_END
		drag_hint.add_theme_color_override("font_outline_color", Color("#101827"))
		drag_hint.add_theme_constant_override("outline_size", 4)
		preview_panel.add_child(drag_hint)

	# Accent CTA buttons
	_style_cta_button(play_btn,Color("c5fc50"),Color("dcff98"))
	for state in ["font_color","font_hover_color","font_pressed_color"]:
		play_btn.add_theme_color_override(state,Color("0a1927"))
	_style_cta_button(play_online_btn,Color("203b50"),Color("30546a"))

func _style_cta_button(btn: Button, bg: Color, hover_bg: Color) -> void:
	if btn == null:
		return
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = bg
	normal.set_corner_radius_all(12)
	normal.border_color = Color(1.0, 1.0, 1.0, 0.28)
	normal.set_border_width_all(2)
	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = hover_bg
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)

func _setup_radar_chart() -> void:
	var roster_vbox: VBoxContainer = $Margin/RootVBox/BodyHBox/RosterPanel/RosterVBox
	if roster_vbox != null:
		_radar_chart = RadarChart.new()
		_radar_chart.custom_minimum_size = Vector2(200, 140)
		roster_vbox.add_child(_radar_chart)

func _update_radar_chart(profile: Dictionary) -> void:
	if _radar_chart == null or ProfileManager == null:
		return
	var eff: Dictionary = ProfileManager.get_effective_attributes(profile) if ProfileManager.has_method("get_effective_attributes") else profile.get("attributes", {})
	var ovr: float = ProfileManager.get_overall_rating_10(eff) if ProfileManager.has_method("get_overall_rating_10") else 5.0
	_radar_chart.set_stats(eff, ovr)

func _setup_league_and_difficulty_ui() -> void:
	var footer: HBoxContainer = $Margin/RootVBox/Footer
	if footer != null:
		_practice_btn = Button.new()
		_practice_btn.custom_minimum_size = Vector2(130, 46)
		_practice_btn.focus_mode = Control.FOCUS_NONE
		_practice_btn.add_theme_font_size_override("font_size", 16)
		_practice_btn.text = "PRACTICE"
		_style_cta_button(_practice_btn, Color("203b50"),Color("30546a"))
		_practice_btn.pressed.connect(_on_practice_pressed)
		footer.add_child(_practice_btn)

		_boss_btn = Button.new()
		_boss_btn.custom_minimum_size = Vector2(132, 46)
		_boss_btn.focus_mode = Control.FOCUS_NONE
		_boss_btn.add_theme_font_size_override("font_size", 15)
		_boss_btn.text = "BOSS DUEL"
		_style_cta_button(_boss_btn, Color("203b50"),Color("30546a"))
		_boss_btn.pressed.connect(_on_boss_duel_pressed)
		footer.add_child(_boss_btn)

		_difficulty_btn = Button.new()
		_difficulty_btn.custom_minimum_size = Vector2(150, 46)
		_difficulty_btn.focus_mode = Control.FOCUS_NONE
		_difficulty_btn.add_theme_font_size_override("font_size", 15)
		_difficulty_btn.pressed.connect(_on_cycle_difficulty)
		footer.add_child(_difficulty_btn)

		_time_btn = Button.new()
		_time_btn.custom_minimum_size = Vector2(130, 46)
		_time_btn.focus_mode = Control.FOCUS_NONE
		_time_btn.add_theme_font_size_override("font_size", 15)
		_time_btn.pressed.connect(_on_cycle_time)
		footer.add_child(_time_btn)

	var root_vbox: VBoxContainer = $Margin/RootVBox
	if root_vbox != null:
		_league_label = Label.new()
		_league_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_league_label.add_theme_font_size_override("font_size", 16)
		_league_label.add_theme_color_override("font_color", Color(0.98, 0.84, 0.35, 1.0))
		root_vbox.add_child(_league_label)
		root_vbox.move_child(_league_label, 1)

func _on_practice_pressed(mode: int = 0) -> void:
	GameManager.drill = mode
	if NetworkManager != null and NetworkManager.has_method("disconnect_match") and NetworkManager.is_online():
		NetworkManager.disconnect_match()
	if GameManager != null:
		GameManager.set("is_practice_mode", true)
		GameManager.set("is_boss_duel", false)
	get_tree().change_scene_to_file("res://ui/LoadingScreen.tscn")

func _on_boss_duel_pressed() -> void:
	if NetworkManager != null and NetworkManager.has_method("disconnect_match") and NetworkManager.is_online():
		NetworkManager.disconnect_match()
	if GameManager != null:
		GameManager.set("is_practice_mode", false)
		GameManager.set("is_boss_duel", true)
	get_tree().change_scene_to_file("res://ui/LoadingScreen.tscn")

func _on_cycle_difficulty() -> void:
	if GameManager != null:
		GameManager.ai_difficulty = (int(GameManager.ai_difficulty) + 1) % 3
		_update_league_and_difficulty_ui()

func _on_cycle_time() -> void:
	if GameManager != null:
		var cur_t: int = int(GameManager.get("stadium_time_mode"))
		GameManager.set("stadium_time_mode", (cur_t + 1) % 3)
		_update_league_and_difficulty_ui()

func _update_league_and_difficulty_ui() -> void:
	if _difficulty_btn != null and GameManager != null and GameManager.has_method("get_ai_difficulty_name"):
		_difficulty_btn.text = "AI: %s" % GameManager.get_ai_difficulty_name()
	if _time_btn != null and GameManager != null and GameManager.has_method("get_stadium_time_name"):
		_time_btn.text = "TIME: %s" % GameManager.get_stadium_time_name()
	if _league_label != null and ProfileManager != null:
		var lg: Variant = ProfileManager.get("league")
		var career: Variant = ProfileManager.get("career")
		var txt: String = ""
		if lg is Dictionary:
			txt = "LEAGUE S%d (%d/%d) PTS: %d" % [
				int(lg.get("season", 1)),
				int(lg.get("matchday", 1)),
				int(lg.get("total_matchdays", 5)),
				int(lg.get("points", 0))
			]
		if career is Dictionary:
			txt += "  |  TROPHIES: %d  |  GOALS: %d  |  BEST: %.1f" % [
				int(career.get("league_titles", 0)),
				int(career.get("total_goals", 0)),
				float(career.get("best_rating", 0.0))
			]
		_league_label.text = txt

func _process(delta: float) -> void:
	if _preview_turntable != null and is_instance_valid(_preview_turntable) and not _user_rotated_preview and not _studio_close:
		_preview_turntable.rotation.y += delta * 0.45

func _on_preview_gui_input(event: InputEvent) -> void:
	if _preview_turntable == null or not is_instance_valid(_preview_turntable):
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_is_dragging_preview = mb.pressed
			if mb.pressed:
				_user_rotated_preview = true
	elif event is InputEventMouseMotion and _is_dragging_preview:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_preview_turntable.rotation.y += mm.relative.x * 0.012
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		_user_rotated_preview = true
		_preview_turntable.rotation.y += sd.relative.x * 0.012

func _setup_locker_room_preview() -> void:
	if not is_inside_tree():
		return
	var vpc: SubViewportContainer = $Margin/RootVBox/BodyHBox/PreviewPanel/PreviewViewportContainer
	if vpc != null:
		vpc.mouse_filter = Control.MOUSE_FILTER_STOP
		vpc.gui_input.connect(_on_preview_gui_input)
	if preview_stage == null:
		return

	# Clean stadium locker room environment
	var world_env: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.13, 0.22, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.82, 0.95, 1.0)
	env.ambient_light_energy = 0.85
	world_env.environment = env
	preview_stage.add_child(world_env)

	# Key light
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35.0, 35.0, 0.0)
	light.light_energy = 1.2
	light.shadow_enabled = false
	preview_stage.add_child(light)

	# Camera
	var cam: Camera3D = Camera3D.new()
	_studio_camera = cam
	cam.position = Vector3(0.0, 1.32, 3.15)
	cam.fov = 38.0
	cam.current = true
	preview_stage.add_child(cam)
	cam.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)

	# Emerald stadium turf backdrop floor under the pedestal
	var turf_floor: MeshInstance3D = MeshInstance3D.new()
	var turf_plane: PlaneMesh = PlaneMesh.new()
	turf_plane.size = Vector2(14.0, 14.0)
	turf_floor.mesh = turf_plane
	turf_floor.position = Vector3(0.0, -0.145, 0.0)
	var turf_mat: StandardMaterial3D = StandardMaterial3D.new()
	turf_mat.albedo_color = Color(0.08, 0.34, 0.18, 1.0)
	turf_mat.roughness = 0.85
	turf_floor.material_override = turf_mat
	preview_stage.add_child(turf_floor)

	# Circular stadium pedestal
	var pedestal: MeshInstance3D = MeshInstance3D.new()
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.82
	cyl.bottom_radius = 0.92
	cyl.height = 0.14
	pedestal.mesh = cyl
	pedestal.position = Vector3(0.0, -0.07, 0.0)
	var ped_mat: StandardMaterial3D = StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.12, 0.20, 0.34, 1.0)
	ped_mat.roughness = 0.35
	pedestal.material_override = ped_mat
	preview_stage.add_child(pedestal)

	# Glowing cyan rim around stadium pedestal
	var rim: MeshInstance3D = MeshInstance3D.new()
	var rim_mesh: CylinderMesh = CylinderMesh.new()
	rim_mesh.top_radius = 0.86
	rim_mesh.bottom_radius = 0.86
	rim_mesh.height = 0.025
	rim.mesh = rim_mesh
	rim.position = Vector3(0.0, 0.005, 0.0)
	var rim_mat: StandardMaterial3D = StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.22, 0.95, 0.85, 1.0)
	rim_mat.emission_enabled = true
	rim_mat.emission = Color(0.22, 0.95, 0.85, 1.0)
	rim_mat.emission_energy_multiplier = 2.0
	rim.material_override = rim_mat
	preview_stage.add_child(rim)

	# Turntable + preview footballer
	_preview_turntable = Node3D.new()
	_preview_turntable.rotation.y = PI
	preview_stage.add_child(_preview_turntable)

	_preview_player = PLAYER_PREVIEW_SCENE.instantiate() as Node3D
	_preview_player.set("team", MatchRules.TEAM_BLUE)
	_preview_player.set("is_human", true)
	_preview_player.set("role", "FWD")
	_preview_turntable.add_child(_preview_player)
	_preview_player.set_physics_process(false)
	_preview_player.position = Vector3.ZERO

	# Same ball and world scale as the match, with no gameplay simulation in the shop.
	_preview_ball = preload("res://entities/ball/Ball.tscn").instantiate() as BallController
	_preview_turntable.add_child(_preview_ball)
	_preview_ball.set_physics_process(false)
	_preview_ball.position = Vector3(-0.37, BallController.BALL_RADIUS, -0.04)
	_preview_ball._update_visuals(0.0)
	if ProfileManager != null:
		_update_preview_player(ProfileManager.get_active_profile())

func _update_preview_player(profile: Dictionary) -> void:
	if _preview_player == null or not is_instance_valid(_preview_player):
		return
	var dna: Dictionary = profile.get("appearance", {}).duplicate(true)
	dna["jersey_number"] = int(profile.get("jersey_number", 10))
	dna["jersey_name"] = profile.get("name", "")
	_preview_player.set("kit_materials", _preview_materials)
	if _preview_player.has_method("apply_appearance"):
		_preview_player.apply_appearance(dna)

func _refresh_ui() -> void:
	if ProfileManager == null:
		return

	var profile: Dictionary = ProfileManager.get_active_profile()
	var playing := EconomyGateway.match_profile()
	if active_info_label != null:
		var p_name: String = str(playing.get("name", "Player"))
		var p_role: String = str(playing.get("role", "FWD"))
		var p_num: int = int(playing.get("jersey_number", 10))
		var p_lvl: int = int(playing.get("level", 1))
		active_info_label.text = "%s  #%d  [%s]  LV %d" % [p_name, p_num, p_role, p_lvl]

	if credits_label != null:
		var wallet_cr: int = ProfileManager.get_credits() if ProfileManager.has_method("get_credits") else int(profile.get("credits", 0))
		credits_label.text = ("LOCAL %d CR" if EconomyGateway.is_server_mode() else "CREDITS: %d CR") % wallet_cr

	if _division_badge != null and ProfileManager.has_method("get_club_division"):
		var div: Dictionary = ProfileManager.get_club_division()
		_division_badge.text = "★ %s" % str(div.get("name", "BRONZE"))
		_division_badge.add_theme_color_override("font_color", div.get("color", Color(0.85, 0.55, 0.32)))

	_rebuild_slots_ui()
	_rebuild_upgrade_lab_ui(profile)
	_rebuild_customize_ui(profile)
	_rebuild_shop_ui(profile)
	_rebuild_quests_ui()
	_rebuild_market_ui(profile)
	_update_right_panel_tabs()
	_update_preview_player(EconomyGateway.match_profile())
	_update_radar_chart(EconomyGateway.match_profile())
	_update_league_and_difficulty_ui()

func _setup_shop_tab() -> void:
	var tab_row: HBoxContainer = $Margin/RootVBox/BodyHBox/UpgradePanel/UpgradeVBox/TabRow
	var upgrade_vbox: VBoxContainer = $Margin/RootVBox/BodyHBox/UpgradePanel/UpgradeVBox
	if upgrade_tab_btn != null:
		upgrade_tab_btn.text = "UPGRADE"
	if customize_tab_btn != null:
		customize_tab_btn.text = "LOOK"
	if tab_row != null:
		_shop_tab_btn = Button.new()
		_shop_tab_btn.custom_minimum_size = Vector2(0, 36)
		_shop_tab_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_shop_tab_btn.focus_mode = Control.FOCUS_NONE
		_shop_tab_btn.text = "SHOP"
		_shop_tab_btn.pressed.connect(func():
			_active_right_tab = 2
			_update_right_panel_tabs()
		)
		tab_row.add_child(_shop_tab_btn)

		_quests_tab_btn = Button.new()
		_quests_tab_btn.custom_minimum_size = Vector2(0, 36)
		_quests_tab_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_quests_tab_btn.focus_mode = Control.FOCUS_NONE
		_quests_tab_btn.text = "QUESTS"
		_quests_tab_btn.pressed.connect(func():
			_active_right_tab = 3
			_update_right_panel_tabs()
		)
		tab_row.add_child(_quests_tab_btn)

		_market_tab_btn = Button.new()
		_market_tab_btn.custom_minimum_size = Vector2(0, 36)
		_market_tab_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_market_tab_btn.focus_mode = Control.FOCUS_NONE
		_market_tab_btn.text = "MARKET"
		_market_tab_btn.pressed.connect(func():
			_active_right_tab = 4
			_update_right_panel_tabs()
		)
		tab_row.add_child(_market_tab_btn)

	if upgrade_vbox != null:
		_shop_scroll = ScrollContainer.new()
		_shop_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_shop_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_shop_scroll.visible = false
		_shop_box = VBoxContainer.new()
		_shop_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_shop_box.add_theme_constant_override("separation", 8)
		_shop_scroll.add_child(_shop_box)
		upgrade_vbox.add_child(_shop_scroll)

		_quests_scroll = ScrollContainer.new()
		_quests_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_quests_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_quests_scroll.visible = false
		_quests_box = VBoxContainer.new()
		_quests_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_quests_box.add_theme_constant_override("separation", 12)
		_quests_scroll.add_child(_quests_box)
		upgrade_vbox.add_child(_quests_scroll)

		_market_scroll = ScrollContainer.new()
		_market_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_market_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_market_scroll.visible = false
		_market_box = VBoxContainer.new()
		_market_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_market_box.add_theme_constant_override("separation", 10)
		_market_scroll.add_child(_market_box)
		upgrade_vbox.add_child(_market_scroll)

func _update_right_panel_tabs() -> void:
	_studio_view()
	if stats_list != null:
		stats_list.visible = (_active_right_tab == 0)
	if customize_box != null:
		customize_box.get_parent().visible = (_active_right_tab == 1)
	if _shop_scroll != null:
		_shop_scroll.visible = (_active_right_tab == 2)
	if _quests_scroll != null:
		_quests_scroll.visible = (_active_right_tab == 3)
	if _market_scroll != null:
		_market_scroll.visible = (_active_right_tab == 4)
	if upgrade_tab_btn != null:
		upgrade_tab_btn.disabled = (_active_right_tab == 0)
	if customize_tab_btn != null:
		customize_tab_btn.disabled = (_active_right_tab == 1)
	if _shop_tab_btn != null:
		_shop_tab_btn.disabled = (_active_right_tab == 2)
	if _quests_tab_btn != null:
		_quests_tab_btn.disabled = (_active_right_tab == 3)
	if _market_tab_btn != null:
		_market_tab_btn.disabled = (_active_right_tab == 4)

func _preview_dance(style: String) -> void:
	if _preview_player == null:
		return
	_user_rotated_preview = true
	_preview_turntable.rotation.y = PI
	_preview_player.set_physics_process(true)
	_preview_player.trigger_celebration(1.6, style)


func _add_celebration_shop(credits: int) -> void:
	var header := Label.new()
	header.text = "GOAL CELEBRATIONS"
	header.add_theme_color_override("font_color", Color("#48edcc"))
	_shop_box.add_child(header)
	var inventory := ProfileManager.inventory
	for style in ProfileManager.Celebrations.PRICES:
		var row := HBoxContainer.new()
		var preview := Button.new()
		preview.text = "▶  " + str(ProfileManager.Celebrations.TITLES[style])
		preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preview.custom_minimum_size.y = 38
		preview.pressed.connect(_preview_dance.bind(style))
		row.add_child(preview)
		var select := Button.new()
		var owned: bool = style in inventory.owned_celebrations
		var equipped: bool = inventory.celebration == style
		var price := int(ProfileManager.Celebrations.PRICES[style])
		select.text = ("EQUIPPED" if equipped else "EQUIP") if owned else "%d CR" % price
		select.custom_minimum_size.x = 126
		select.disabled = equipped or (not owned and credits < price)
		select.pressed.connect(func():
			if ProfileManager.equip_celebration(style):
				_refresh_ui()
				_preview_dance(style)
		)
		row.add_child(select)
		_shop_box.add_child(row)


func _rebuild_shop_ui(profile: Dictionary) -> void:
	if _shop_box == null or EconomyGateway == null:
		return
	for c in _shop_box.get_children():
		c.queue_free()

	var credits: int = ProfileManager.get_credits() if (ProfileManager != null and ProfileManager.has_method("get_credits")) else int(profile.get("credits", 0))

	# Economy mode honesty badge (#13)
	var econ_lbl: Label = Label.new()
	var is_srv: bool = (EconomyGateway.has_method("is_server_mode") and EconomyGateway.is_server_mode())
	econ_lbl.text = "Online club active. Go offline in Market for the local shop." if is_srv else "Offline career credits"
	econ_lbl.add_theme_font_size_override("font_size", 11)
	econ_lbl.add_theme_color_override("font_color", Color(0.65, 0.78, 0.88, 0.8))
	_shop_box.add_child(econ_lbl)
	if is_srv:
		_add_celebration_shop(credits)
		return

	# 0a. UNLOCK ALL (TEST) Button
	if OS.is_debug_build() and not is_srv and EconomyGateway.has_method("unlock_all_for_testing"):
		var unlock_btn: Button = Button.new()
		unlock_btn.custom_minimum_size = Vector2(0, 34)
		unlock_btn.focus_mode = Control.FOCUS_NONE
		unlock_btn.text = "🔓 UNLOCK ALL (TEST) +5000 CR"
		_style_cta_button(unlock_btn, Color(0.75, 0.55, 0.08, 1.0), Color(0.95, 0.72, 0.14, 1.0))
		unlock_btn.pressed.connect(func():
			EconomyGateway.unlock_all_for_testing()
			_refresh_ui()
		)
		_shop_box.add_child(unlock_btn)

	# 0b. Mystery Pack Loot Crate Card
	if EconomyGateway.has_method("open_mystery_pack"):
		var pack_row: HBoxContainer = HBoxContainer.new()
		pack_row.add_theme_constant_override("separation", 10)
		var pack_lbl: Label = Label.new()
		pack_lbl.text = "MYSTERY PACK (Stats / Credits / Epic Skins!)"
		pack_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25, 1.0))
		pack_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pack_row.add_child(pack_lbl)

		var pack_btn: Button = Button.new()
		pack_btn.custom_minimum_size = Vector2(162, 36)
		pack_btn.focus_mode = Control.FOCUS_NONE
		pack_btn.text = "OPEN PACK (150 CR)"
		pack_btn.disabled = (credits < 150)
		_style_cta_button(pack_btn, Color(0.85, 0.56, 0.08, 1.0), Color(1.0, 0.70, 0.14, 1.0))
		pack_btn.pressed.connect(func():
			var res: Dictionary = EconomyGateway.open_mystery_pack()
			if bool(res.get("ok", false)):
				var rar: String = str(res.get("rarity", "COMMON"))
				var rtxt: String = str(res.get("reward_text", ""))
				_mystery_result_text = "★ %s! %s" % [rar, rtxt]
				if rar == "EPIC":
					_mystery_result_color = Color(1.0, 0.84, 0.20, 1.0)
					if AudioManager != null and AudioManager.has_method("play_goal_cheer"):
						AudioManager.play_goal_cheer()
				elif rar == "RARE":
					_mystery_result_color = Color(0.28, 0.92, 1.0, 1.0)
					if AudioManager != null and AudioManager.has_method("play_kick"):
						AudioManager.play_kick(1.2)
				else:
					_mystery_result_color = Color(0.35, 0.95, 0.55, 1.0)
					if AudioManager != null and AudioManager.has_method("play_kick"):
						AudioManager.play_kick(1.0)
			else:
				_mystery_result_text = str(res.get("reason", "Not enough credits"))
				_mystery_result_color = Color(1.0, 0.4, 0.4, 1.0)
			_refresh_ui()
		)
		pack_row.add_child(pack_btn)
		_shop_box.add_child(pack_row)

		if not _mystery_result_text.is_empty():
			var res_lbl: Label = Label.new()
			res_lbl.text = _mystery_result_text
			res_lbl.add_theme_color_override("font_color", _mystery_result_color)
			_shop_box.add_child(res_lbl)

	# 1. Stadium Upgrades
	var st_hdr: Label = Label.new()
	st_hdr.text = "STADIUM UPGRADES (Ticket Bonus: +%d CR/match)" % EconomyGateway.get_match_ticket_bonus()
	st_hdr.add_theme_color_override("font_color", Color(0.55, 0.9, 1.0, 1.0))
	_shop_box.add_child(st_hdr)

	var stadium: Dictionary = EconomyGateway.get_stadium_state()
	var facilities: Array = [
		{"key": "turf_level", "name": "Turf (+15 CR)"},
		{"key": "stands_level", "name": "Stands (+25 CR)"},
		{"key": "lights_level", "name": "Floodlights"},
		{"key": "training_level", "name": "Training Ground"}
	]
	for f in facilities:
		var key: String = f["key"]
		var lvl: int = int(stadium.get(key, 1))
		var cost: int = EconomyGateway.get_stadium_upgrade_cost(key)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lbl: Label = Label.new()
		lbl.text = "%s — Lv.%d/5" % [f["name"], lvl]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(148, 34)
		btn.focus_mode = Control.FOCUS_NONE
		if lvl >= 5:
			btn.text = "MAX"
			btn.disabled = true
		else:
			btn.text = "UPGRADE (%d CR)" % cost
			btn.disabled = (credits < cost)
			var k_copy: String = key
			btn.pressed.connect(func():
				if EconomyGateway.upgrade_stadium(k_copy):
					_refresh_ui()
			)
		row.add_child(btn)
		_shop_box.add_child(row)

	_add_celebration_shop(credits)
	# 2. Cosmetics Shop
	var shop_hdr: Label = Label.new()
	shop_hdr.text = "COSMETICS SHOP (Balls & Kits)"
	shop_hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4, 1.0))
	_shop_box.add_child(shop_hdr)

	var inv: Dictionary = ProfileManager.get("inventory") if (ProfileManager != null and ProfileManager.get("inventory") is Dictionary) else {}
	var owned_balls: Array = inv.get("owned_balls", ["classic"])
	var owned_kits: Array = inv.get("owned_kits", ["blue_classic"])
	var eq_ball: String = EconomyGateway.get_equipped_ball()
	var eq_kit: String = EconomyGateway.get_equipped_kit()

	for item in EconomyGateway.get_shop_catalog():
		if not (item is Dictionary):
			continue
		var item_id: String = str(item.get("id", ""))
		var item_name: String = str(item.get("name", item_id))
		var cat: String = str(item.get("category", "ball"))
		var cost: int = int(item.get("cost", 0))
		var is_owned: bool = (item_id in owned_balls) if cat == "ball" else (item_id in owned_kits)
		var is_equipped: bool = (item_id == eq_ball) if cat == "ball" else (item_id == eq_kit)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lbl: Label = Label.new()
		lbl.text = "[%s] %s" % [cat.to_upper(), item_name]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.clip_text = true
		row.add_child(lbl)

		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(96, 32)
		btn.focus_mode = Control.FOCUS_NONE
		if is_equipped:
			btn.text = "EQUIPPED"
			btn.disabled = true
		elif is_owned:
			btn.text = "EQUIP"
		else:
			btn.text = "BUY (%d CR)" % cost
			btn.disabled = (credits < cost)

		var cat_copy: String = cat
		var id_copy: String = item_id
		btn.pressed.connect(func():
			if EconomyGateway.buy_or_equip_item(cat_copy, id_copy):
				if cat_copy == "ball" and _preview_ball != null:
					_preview_ball._apply_ball_cosmetic()
				_refresh_ui()
		)
		row.add_child(btn)
		_shop_box.add_child(row)

	# 3. Special Character Skins
	if EconomyGateway.has_method("get_character_skins"):
		var skins_hdr: Label = Label.new()
		skins_hdr.text = "SPECIAL SKINS (Buy or Unlock via Quests)"
		skins_hdr.add_theme_color_override("font_color", Color(0.5, 1.0, 0.72, 1.0))
		_shop_box.add_child(skins_hdr)

		var owned_skins: Array = inv.get("owned_skins", ["human_pro"])
		var active_model_path: String = str(profile.get("appearance", {}).get("custom_model_id", ""))

		for skin in EconomyGateway.get_character_skins():
			if not (skin is Dictionary):
				continue
			var s_id: String = str(skin.get("id", ""))
			var s_name: String = str(skin.get("name", s_id))
			var s_cost: int = int(skin.get("cost", 0))
			var s_path: String = str(skin.get("model_path", ""))
			var is_owned: bool = (s_id in owned_skins) or (s_cost == 0)
			var is_equipped: bool = active_model_path == s_path or (s_id == "striker_001" and active_model_path.ends_with("/striker_001.glb"))

			var row: HBoxContainer = HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var lbl: Label = Label.new()
			lbl.text = "[SKIN] %s" % s_name
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lbl)

			var btn: Button = Button.new()
			btn.custom_minimum_size = Vector2(148, 34)
			btn.focus_mode = Control.FOCUS_NONE
			if is_equipped:
				btn.text = "EQUIPPED"
				btn.disabled = true
			elif is_owned:
				btn.text = "EQUIP"
			else:
				btn.text = "BUY (%d CR)" % s_cost
				btn.disabled = (credits < s_cost)

			var sid_copy: String = s_id
			btn.pressed.connect(func():
				if EconomyGateway.has_method("buy_or_equip_skin") and EconomyGateway.buy_or_equip_skin(sid_copy):
					_refresh_ui()
			)
			row.add_child(btn)
			_shop_box.add_child(row)

func _rebuild_quests_ui() -> void:
	if _quests_box == null or EconomyGateway == null or not EconomyGateway.has_method("get_quests"):
		return
	for c in _quests_box.get_children():
		c.queue_free()

	var hdr: Label = Label.new()
	hdr.text = "CAREER QUESTS & SKIN UNLOCKS"
	hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35, 1.0))
	_quests_box.add_child(hdr)

	for q in EconomyGateway.get_quests():
		if not (q is Dictionary):
			continue
		var q_id: String = str(q.get("id", ""))
		var q_title: String = str(q.get("title", "Quest"))
		var q_cur: int = int(q.get("current", 0))
		var q_target: int = maxi(1, int(q.get("target", 1)))
		var q_rew: String = str(q.get("reward_text", ""))
		var q_claimed: bool = bool(q.get("claimed", false))

		var card: VBoxContainer = VBoxContainer.new()
		card.add_theme_constant_override("separation", 4)

		var top_row: HBoxContainer = HBoxContainer.new()
		var t_lbl: Label = Label.new()
		t_lbl.text = "%s  (%d / %d)  —  %s" % [q_title, mini(q_cur, q_target), q_target, q_rew]
		t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_row.add_child(t_lbl)

		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(124, 34)
		btn.focus_mode = Control.FOCUS_NONE
		if q_claimed:
			btn.text = "CLAIMED"
			btn.disabled = true
		elif q_cur >= q_target:
			btn.text = "CLAIM"
			var qid_copy: String = q_id
			btn.pressed.connect(func():
				if EconomyGateway.has_method("claim_quest") and EconomyGateway.claim_quest(qid_copy):
					_refresh_ui()
			)
		else:
			btn.text = "IN PROGRESS"
			btn.disabled = true
		top_row.add_child(btn)
		card.add_child(top_row)

		var bar: ProgressBar = ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = float(q_target)
		bar.value = float(mini(q_cur, q_target))
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 14)
		card.add_child(bar)

		_quests_box.add_child(card)

func _rebuild_market_ui(profile: Dictionary) -> void:
	if _market_box == null or EconomyGateway == null or not EconomyGateway.has_method("get_market_listings"):
		return
	for c in _market_box.get_children():
		c.queue_free()
	var panel := preload("res://ui/MarketPanel.gd").new()
	_market_box.add_child(panel)
	panel.build(EconomyGateway.market, _refresh_ui)
	if panel.active:
		return

	var credits: int = int(profile.get("credits", 0))
	var filled_slots: int = 0
	if ProfileManager != null:
		for s in ProfileManager.slots:
			if s != null:
				filled_slots += 1
	var has_free_slot: bool = (filled_slots < 5)

	var hdr: Label = Label.new()
	hdr.text = "STAR TRANSFER MARKET (%d/5 Roster Slots)" % filled_slots
	hdr.add_theme_color_override("font_color", Color(0.32, 0.95, 0.62, 1.0))
	_market_box.add_child(hdr)

	if not _market_status_text.is_empty():
		var st_lbl: Label = Label.new()
		st_lbl.text = _market_status_text
		st_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35, 1.0))
		_market_box.add_child(st_lbl)

	for star in EconomyGateway.get_market_listings():
		if not (star is Dictionary):
			continue
		var s_id: String = str(star.get("id", ""))
		var s_name: String = str(star.get("name", "Star"))
		var s_role: String = str(star.get("role", "FWD"))
		var s_ovr: float = float(star.get("ovr", 7.0))
		var s_cost: int = int(star.get("cost", 400))

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lbl: Label = Label.new()
		lbl.text = "%s [%s]  OVR %.1f" % [s_name, s_role, s_ovr]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(140, 36)
		btn.focus_mode = Control.FOCUS_NONE
		if not has_free_slot:
			btn.text = "ROSTER FULL"
			btn.disabled = true
		else:
			btn.text = "SIGN (%d CR)" % s_cost
			btn.disabled = (credits < s_cost)

		var id_copy: String = s_id
		btn.pressed.connect(func():
			if EconomyGateway.has_method("buy_market_player"):
				var res: Dictionary = EconomyGateway.buy_market_player(id_copy)
				if bool(res.get("ok", false)):
					var new_slot: int = int(res.get("slot_id", 0))
					_market_status_text = "Signed %s into Slot %d!" % [s_name, new_slot + 1]
					if ProfileManager != null:
						ProfileManager.set_active_slot(new_slot)
				else:
					_market_status_text = str(res.get("reason", "Cannot sign player."))
				_refresh_ui()
		)
		row.add_child(btn)
		_market_box.add_child(row)

	# Sell Active Player card
	if ProfileManager != null and EconomyGateway.has_method("get_player_sell_value"):
		var active_id: int = ProfileManager.active_slot_id
		var sell_val: int = EconomyGateway.get_player_sell_value(active_id)
		var sell_hdr: Label = Label.new()
		sell_hdr.text = "SELL ACTIVE PLAYER"
		sell_hdr.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45, 1.0))
		_market_box.add_child(sell_hdr)

		var sell_row: HBoxContainer = HBoxContainer.new()
		sell_row.add_theme_constant_override("separation", 8)
		var sell_lbl: Label = Label.new()
		sell_lbl.text = "%s #%d" % [str(profile.get("name", "Player")), int(profile.get("jersey_number", 10))]
		sell_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sell_row.add_child(sell_lbl)

		var sell_btn: Button = Button.new()
		sell_btn.custom_minimum_size = Vector2(168, 36)
		sell_btn.focus_mode = Control.FOCUS_NONE
		sell_btn.text = "SELL (+%d CR)" % sell_val
		sell_btn.disabled = (filled_slots <= 1)
		sell_btn.pressed.connect(func():
			if EconomyGateway.has_method("sell_roster_player"):
				var res: Dictionary = EconomyGateway.sell_roster_player(active_id)
				if bool(res.get("ok", false)):
					_market_status_text = "Sold player for +%d CR!" % int(res.get("credits_gained", 0))
				else:
					_market_status_text = "Cannot sell your last player."
				_refresh_ui()
		)
		sell_row.add_child(sell_btn)
		_market_box.add_child(sell_row)

const Studio = preload("res://core/PlayerStudio.gd")
const STUDIO_PAGES: Array[String] = ["Hair", "Face", "Body", "Gear", "Kit", "Photo"]
var _studio_page := "Hair"
var _studio_camera: Camera3D
var _studio_active := false
var _studio_close := false
var _drag_appearance := false

func _studio_view() -> void:
	if not is_instance_valid(_studio_camera):
		return
	var close := _studio_active and _active_right_tab == 1 and _studio_page in ["Hair", "Face", "Photo"]
	if close:
		var height := float(ProfileManager.get_active_profile().appearance.get("height_scale", 1.0))
		_studio_camera.position = Vector3(0, 1.56 * height, 1.09)
		_studio_camera.look_at(Vector3(0, 1.53 * height, 0))
		if not _studio_close:
			_preview_turntable.rotation.y = PI
	else:
		_studio_camera.position = Vector3(0, 1.32, 3.15)
		_studio_camera.look_at(Vector3(0, 0.95, 0))
	_studio_close = close

func _studio_button(parent: Control, caption: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 40
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	_style_cta_button(button, Color("#164660"), Color("#187790"))
	button.pressed.connect(callback)
	parent.add_child(button)

func _studio_redraw() -> void:
	_rebuild_customize_ui(ProfileManager.get_active_profile())
	_studio_view()
	customize_box.get_parent().set_deferred("scroll_vertical", 0)

func _studio_equip() -> void:
	if EconomyGateway.buy_or_equip_skin("studio_001"):
		_studio_page = "Hair"
		_refresh_ui()
		customize_box.get_parent().set_deferred("scroll_vertical", 0)

func _studio_shape(value: float, key: String, dna: Dictionary) -> void:
	dna.studio[key] = value
	_save_appearance(dna)

func _studio_toggle(enabled: bool, bit: int, dna: Dictionary) -> void:
	var flags := int(dna.studio.gear)
	dna.studio.gear = flags | bit if enabled else flags & ~bit
	_save_appearance(dna)

func _studio_color(hex: String, field: String, dna: Dictionary) -> void:
	dna[field] = hex
	_save_appearance(dna)
	_studio_redraw()

func _studio_controls(dna: Dictionary) -> void:
	dna.studio = Studio.normalize(dna.get("studio"))
	_add_option_row("STUDIO 001", STUDIO_PAGES, _studio_page, func(page: String):
		_studio_page = page
		_studio_redraw()
	)
	if _studio_page == "Photo":
		_photo_controls(dna)
		return
	var tools := HBoxContainer.new()
	customize_box.add_child(tools)
	_studio_button(tools, "Shuffle", func():
		var rng := RandomNumberGenerator.new()
		dna.studio.hair = rng.randi_range(0, Studio.HAIR.size()-1)
		dna.studio.beard = rng.randi_range(0, Studio.BEARD.size()-1)
		dna.studio.gear = 0
		for key in Studio.FACE + Studio.BODY:
			dna.studio[key] = rng.randi_range(0, 12) * 0.05
		_save_appearance(dna)
		_studio_redraw()
	)
	_studio_button(tools, "Reset look", func():
		dna.studio = Studio.normalize({})
		dna.merge({"height_scale":1.0, "build_scale":1.0, "skin_tone":"#E0AC69", "hair_color":"#1E1E1E", "boot_color":"#FF3B30"}, true)
		_save_appearance(dna)
		_studio_redraw()
	)
	match _studio_page:
		"Hair":
			_add_option_row("HAIR", Studio.HAIR, Studio.HAIR[dna.studio.hair], func(value: String):
				dna.studio.hair = Studio.HAIR.find(value)
				dna.studio.gear = int(dna.studio.gear) & ~4
				_save_appearance(dna)
			)
			_add_option_row("BEARD", Studio.BEARD, Studio.BEARD[dna.studio.beard], func(value: String):
				dna.studio.beard = Studio.BEARD.find(value)
				_save_appearance(dna)
			)
			_add_swatch_row("COLOR", HAIR_SWATCHES, dna.hair_color, _studio_color.bind("hair_color",dna))
		"Face", "Body":
			var body := _studio_page == "Body"
			if body:
				_add_slider_row("Height", 0.85, 1.15, 0.01, dna.height_scale, func(v: float):
					dna.height_scale = v
					_save_appearance(dna)
				)
				_add_slider_row("Build", 0.88, 1.15, 0.01, dna.build_scale, func(v: float):
					dna.build_scale = v
					_save_appearance(dna)
				)
			else:
				_add_swatch_row("SKIN", SKIN_SWATCHES, dna.skin_tone, _studio_color.bind("skin_tone",dna))
			for key in (Studio.BODY if body else Studio.FACE):
				_add_slider_row(str(key).capitalize(), 0, 1, 0.05, dna.studio.get(key,0), _studio_shape.bind(key,dna))
		"Gear":
			_add_swatch_row("BOOTS", BOOT_SWATCHES, dna.boot_color, _studio_color.bind("boot_color",dna))
			for i in Studio.GEAR.size():
				var toggle := CheckButton.new()
				toggle.text = Studio.GEAR[i]
				toggle.custom_minimum_size.y = 40
				toggle.button_pressed = (int(dna.studio.gear) & (1 << i)) != 0
				toggle.toggled.connect(_studio_toggle.bind(1 << i, dna))
				customize_box.add_child(toggle)

func _rebuild_customize_ui(profile: Dictionary) -> void:
	if customize_box == null:
		return
	var active := EconomyGateway.match_kit()
	if active != _preview_kit:
		if _kit_cache != null:
			_kit_cache.queue_free()
		_kit_cache = Node.new()
		add_child(_kit_cache)
		_preview_kit = active
		_preview_materials = KitBaker.materials(_kit_cache, active)
	for c in customize_box.get_children():
		c.queue_free()

	var scan_btn: Button = Button.new()
	scan_btn.custom_minimum_size = Vector2(0, 32)
	scan_btn.focus_mode = Control.FOCUS_NONE
	scan_btn.text = "FACE PHOTO  /  SCAN"
	_style_cta_button(scan_btn, Color(0.12, 0.48, 0.82, 1.0), Color(0.18, 0.60, 0.96, 1.0))
	scan_btn.pressed.connect(func():
		if _face_scan_panel != null:
			_fs_status_lbl.text = "Front photo stays on device. Two-photo fit sends both views to localhost:42841. Use a 35° side view."
			_face_scan_panel.visible = true
	)
	_studio_active = profile.get("appearance", {}).get("custom_model_id", "") == Studio.MODEL
	if not _studio_active and not EconomyGateway.is_server_mode():
		_studio_button(customize_box, "CREATE LOOK   /   STUDIO 001", _studio_equip)
	if not _studio_active or _studio_page in ["Face", "Photo"]:
		customize_box.add_child(scan_btn)
	else:
		scan_btn.free()

	var dna: Dictionary = profile.get("appearance", {
		"height_scale": 1.0,
		"build_scale": 1.0,
		"skin_tone": "#E0AC69",
		"hair_style": "short_fade",
		"hair_color": "#1E1E1E",
		"beard_style": "none",
		"boot_color": "#FF3B30",
		"custom_model_id": ""
	}).duplicate(true)

	if _studio_active:
		_studio_controls(dna)
		if _studio_page != "Kit":
			return
	else:
		# Height slider
		_add_slider_row("HEIGHT", 0.85, 1.15, 0.02, float(dna.get("height_scale", 1.0)), func(val: float):
			dna["height_scale"] = val
			_save_appearance(dna)
		)
		# Build slider
		_add_slider_row("BUILD", 0.88, 1.15, 0.02, float(dna.get("build_scale", 1.0)), func(val: float):
			dna["build_scale"] = val
			_save_appearance(dna)
		)
		# Hair Style selector
		_add_option_row("HAIR", HAIR_STYLES, str(dna.get("hair_style", "short_fade")), func(choice: String):
			dna["hair_style"] = choice
			_save_appearance(dna)
		)
		# Beard selector
		_add_option_row("BEARD", BEARD_STYLES, str(dna.get("beard_style", "none")), func(choice: String):
			dna["beard_style"] = choice
			_save_appearance(dna)
		)
	# Quick KIT selector (owned + free iconic kits)
	if EconomyGateway != null and EconomyGateway.has_method("get_equipped_kit"):
		var kit_choices: Array[String] = []
		var inv_k: Dictionary = ProfileManager.get("inventory") if (ProfileManager != null and ProfileManager.get("inventory") is Dictionary) else {}
		var owned_k: Array = inv_k.get("owned_kits", ["blue_classic"])
		for item in EconomyGateway.get_shop_catalog():
			if item is Dictionary and str(item.get("category", "")) == "kit":
				var kid: String = str(item.get("id", ""))
				if (kid in owned_k) or int(item.get("cost", 0)) == 0:
					if not (kid in kit_choices):
						kit_choices.append(kid)
		if kit_choices.is_empty():
			kit_choices.append("blue_classic")
		var cur_kit: String = EconomyGateway.get_equipped_kit()
		_add_option_row("KIT", kit_choices, cur_kit, func(choice: String):
			if EconomyGateway.buy_or_equip_item("kit", choice):
				_refresh_ui()
		)

	# Custom Team Kit Designer (V2 Phase 2.2)
	if ProfileManager != null and ProfileManager.has_method("update_custom_kit"):
		var ckit: Dictionary = ProfileManager.get("custom_kit") if (ProfileManager.get("custom_kit") is Dictionary) else {}
		var ck_enabled: bool = bool(ckit.get("enabled", false))
		var ck_btn: Button = Button.new()
		ck_btn.custom_minimum_size = Vector2(0, 32)
		ck_btn.focus_mode = Control.FOCUS_NONE
		ck_btn.text = "CUSTOM TEAM KIT: %s" % ("ON" if ck_enabled else "OFF")
		_style_cta_button(ck_btn, Color(0.14, 0.56, 0.40, 1.0) if ck_enabled else Color(0.18, 0.22, 0.30, 1.0), Color(0.20, 0.68, 0.50, 1.0))
		ck_btn.pressed.connect(func():
			ProfileManager.update_custom_kit({"enabled": not ck_enabled})
			_refresh_ui()
		)
		customize_box.add_child(ck_btn)

		if ck_enabled:
			var preview := TextureRect.new()
			preview.custom_minimum_size = Vector2(0, 132)
			preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
			customize_box.add_child(preview)
			var panels := AtlasTexture.new()
			panels.atlas = _preview_materials.jersey.get_shader_parameter("atlas")
			panels.region = Rect2(0, 0, 512, 256)
			preview.texture = panels
			_add_option_row("PATTERN", KIT_PATTERNS, str(ckit.get("pattern", "stripes")), func(choice: String):
				ProfileManager.update_custom_kit({"pattern": choice})
				_refresh_ui()
			)
			_add_swatch_row("PRIMARY", KIT_PRIMARY_SWATCHES, str(ckit.get("primary", "#1E88E5")), func(hex: String):
				ProfileManager.update_custom_kit({"primary": hex})
				_refresh_ui()
			)
			_add_swatch_row("SECOND", KIT_SECONDARY_SWATCHES, str(ckit.get("secondary", "#FFFFFF")), func(hex: String):
				ProfileManager.update_custom_kit({"secondary": hex})
				_refresh_ui()
			)
			for field in KitBaker.OPTIONS:
				var items: Array[String] = []
				items.assign(KitBaker.OPTIONS[field])
				_add_option_row(field.to_upper(), items, ckit[field], _kit_option.bind(field))
			for field in ["trim", "shorts", "socks", "gk_base", "gk_sec"]:
				_add_swatch_row(field.to_upper().replace("_", " "), KIT_SECONDARY_SWATCHES, ckit[field], _kit_option.bind(field))
	if _studio_active:
		return
	# Color Swatches
	_add_swatch_row("SKIN", SKIN_SWATCHES, str(dna.get("skin_tone", "#E0AC69")), func(hex: String):
		dna["skin_tone"] = hex
		_save_appearance(dna)
		_refresh_ui()
	)
	_add_swatch_row("HAIR CLR", HAIR_SWATCHES, str(dna.get("hair_color", "#1E1E1E")), func(hex: String):
		dna["hair_color"] = hex
		_save_appearance(dna)
		_refresh_ui()
	)
	_add_swatch_row("BOOTS", BOOT_SWATCHES, str(dna.get("boot_color", "#FF3B30")), func(hex: String):
		dna["boot_color"] = hex
		_save_appearance(dna)
		_refresh_ui()
	)

func _save_appearance(dna: Dictionary) -> void:
	if _drag_appearance:
		var draft: Dictionary = ProfileManager.get_active_profile().duplicate(true)
		draft.appearance = dna
		_update_preview_player(draft)
		return
	if ProfileManager != null and ProfileManager.has_method("update_active_appearance"):
		ProfileManager.update_active_appearance(dna)
		var updated_prof: Dictionary = ProfileManager.get_active_profile()
		_update_preview_player(updated_prof)
		_update_radar_chart(updated_prof)

func _add_slider_row(label_text: String, min_v: float, max_v: float, step_v: float, current_v: float, on_change: Callable) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(92, 30)
	row.add_child(lbl)

	var slider: HSlider = HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = current_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)

	var val_lbl: Label = Label.new()
	val_lbl.text = "%.2f" % current_v
	val_lbl.custom_minimum_size = Vector2(44, 30)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val_lbl)

	slider.drag_started.connect(func(): _drag_appearance = true)
	slider.drag_ended.connect(func(_changed: bool):
		_drag_appearance = false
		on_change.call(slider.value)
	)
	slider.value_changed.connect(func(v: float):
		val_lbl.text = "%.2f" % v
		on_change.call(v)
	)
	customize_box.add_child(row)

func _kit_option(value: String, key: String) -> void:
	ProfileManager.update_custom_kit({key: value})
	_refresh_ui()


func _add_option_row(label_text: String, items: Array[String], current: String, on_change: Callable) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(92, 32)
	row.add_child(lbl)

	var opt: OptionButton = OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.focus_mode = Control.FOCUS_NONE
	var selected_idx: int = 0
	for i in range(items.size()):
		opt.add_item(items[i].replace("_", " ").capitalize())
		if items[i] == current:
			selected_idx = i
	opt.select(selected_idx)
	opt.item_selected.connect(func(idx: int):
		on_change.call(items[idx])
	)
	row.add_child(opt)
	customize_box.add_child(row)

func _add_swatch_row(label_text: String, hexes: Array[String], current_hex: String, on_pick: Callable) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(92, 32)
	row.add_child(lbl)

	for hex in hexes:
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(40, 32)
		btn.focus_mode = Control.FOCUS_NONE
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color.from_string(hex, Color.WHITE)
		sb.set_corner_radius_all(6)
		if hex.to_upper() == current_hex.to_upper():
			sb.border_color = Color(0.2, 0.95, 1.0, 1.0)
			sb.set_border_width_all(3)
		else:
			sb.border_color = Color(1.0, 1.0, 1.0, 0.35)
			sb.set_border_width_all(1)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		var hex_copy: String = hex
		btn.pressed.connect(func(): on_pick.call(hex_copy))
		row.add_child(btn)
	customize_box.add_child(row)

func _rebuild_slots_ui() -> void:
	if slots_list == null:
		return
	for child in slots_list.get_children():
		child.queue_free()

	var filled_count: int = 0
	for s in ProfileManager.slots:
		if s != null:
			filled_count += 1

	for i in range(ProfileManager.slots.size()):
		var slot_data: Variant = ProfileManager.slots[i]
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)

		var btn: Button = Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 36)
		btn.focus_mode = Control.FOCUS_NONE

		if slot_data == null:
			btn.text = "Slot %d  —  [ + Create Player ]" % (i + 1)
			var slot_idx: int = i
			btn.pressed.connect(func(): _open_create_modal(slot_idx))
			row.add_child(btn)
		else:
			var is_active: bool = (i == ProfileManager.active_slot_id)
			var marker: String = "★ " if is_active else ""
			btn.text = "%s%s #%d  [%s]  LV %d" % [
				marker,
				str(slot_data.get("name", "Player")),
				int(slot_data.get("jersey_number", 10)),
				str(slot_data.get("role", "FWD")),
				int(slot_data.get("level", 1))
			]
			var slot_idx: int = i
			btn.pressed.connect(func():
				ProfileManager.set_active_slot(slot_idx)
				_refresh_ui()
			)
			row.add_child(btn)

			var del_btn: Button = Button.new()
			del_btn.text = "X"
			del_btn.custom_minimum_size = Vector2(36, 36)
			del_btn.focus_mode = Control.FOCUS_NONE
			del_btn.disabled = (filled_count <= 1)
			del_btn.pressed.connect(func():
				ProfileManager.delete_slot(slot_idx)
				_refresh_ui()
			)
			row.add_child(del_btn)

		slots_list.add_child(row)

func _rebuild_upgrade_lab_ui(profile: Dictionary) -> void:
	if stats_list == null:
		return
	for child in stats_list.get_children():
		child.queue_free()

	var attrs: Dictionary = profile.get("attributes", {})
	var credits: int = int(profile.get("credits", 0))

	for stat_key in STAT_KEYS:
		var val: int = int(attrs.get(stat_key, 50))
		var cost: int = ProfileManager.get_upgrade_cost(stat_key)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)

		var lbl: Label = Label.new()
		lbl.text = STAT_LABELS.get(stat_key, stat_key.to_upper())
		lbl.custom_minimum_size = Vector2(96, 36)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(lbl)

		var bar: ProgressBar = ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 99.0
		bar.value = float(val)
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(140, 24)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)

		var val_lbl: Label = Label.new()
		val_lbl.text = "%d" % val
		val_lbl.custom_minimum_size = Vector2(36, 36)
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(val_lbl)

		var upg_btn: Button = Button.new()
		upg_btn.custom_minimum_size = Vector2(128, 40)
		upg_btn.focus_mode = Control.FOCUS_NONE
		if val >= 99:
			upg_btn.text = "MAX"
			upg_btn.disabled = true
		else:
			upg_btn.text = "+2 (%d CR)" % cost
			upg_btn.disabled = (credits < cost)
			var key_copy: String = stat_key
			upg_btn.pressed.connect(func():
				if ProfileManager.upgrade_stat(key_copy):
					_refresh_ui()
			)
		row.add_child(upg_btn)

		stats_list.add_child(row)

func _open_create_modal(slot_idx: int) -> void:
	_pending_create_slot = slot_idx
	if name_input != null:
		name_input.text = "Player %d" % (slot_idx + 1)
	if role_option != null:
		role_option.select(0)
	if jersey_spin != null:
		jersey_spin.value = 7 + slot_idx
	if create_modal != null:
		create_modal.visible = true

func _on_confirm_create() -> void:
	if _pending_create_slot < 0:
		return
	var p_name: String = name_input.text.strip_edges() if name_input != null else "Player"
	if p_name.is_empty():
		p_name = "Player %d" % (_pending_create_slot + 1)
	var p_role: String = ROLES[role_option.selected] if (role_option != null and role_option.selected >= 0) else "FWD"
	var p_jersey: int = int(jersey_spin.value) if jersey_spin != null else 10

	ProfileManager.create_slot(_pending_create_slot, p_name, p_role, p_jersey)
	ProfileManager.set_active_slot(_pending_create_slot)
	_active_right_tab = 1
	_studio_page = "Hair"
	_pending_create_slot = -1
	if create_modal != null:
		create_modal.visible = false
	_refresh_ui()

func _on_play_pressed() -> void:
	if _match_setup_panel != null:
		_refresh_match_setup_ui()
		_match_setup_panel.visible = true
	else:
		_launch_offline_match()

func _launch_offline_match() -> void:
	if NetworkManager != null and NetworkManager.has_method("disconnect_match") and NetworkManager.is_online():
		NetworkManager.disconnect_match()
	if GameManager != null:
		GameManager.set("is_practice_mode", false)
		GameManager.set("is_boss_duel", false)
	get_tree().change_scene_to_file("res://ui/LoadingScreen.tscn")

func _on_play_online_pressed() -> void:
	get_tree().change_scene_to_file("res://ui/OnlineLobby.tscn")
