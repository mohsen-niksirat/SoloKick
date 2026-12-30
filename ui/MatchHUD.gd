class_name MatchHUD
extends CanvasLayer

signal camera_switch_pressed
signal play_again_pressed
signal replay_skip_pressed

@onready var score_label: Label = $Root/TopBar/ScoreLabel
@onready var timer_label: Label = $Root/TopBar/TimerLabel
@onready var camera_btn: Button = $Root/CameraBtn
@onready var goal_banner: PanelContainer = $Root/GoalBanner
@onready var goal_label: Label = $Root/GoalBanner/GoalLabel
@onready var match_over_panel: PanelContainer = $Root/MatchOverPanel
@onready var final_score_label: Label = $Root/MatchOverPanel/VBox/FinalScoreLabel
@onready var reward_label: Label = $Root/MatchOverPanel/VBox/RewardLabel
@onready var play_again_btn: Button = $Root/MatchOverPanel/VBox/PlayAgainBtn
@onready var main_menu_btn: Button = $Root/MatchOverPanel/VBox/MainMenuBtn

var _score_blue: int = 0
var _score_red: int = 0
var _goal_banner_timer: float = 0.0
var _human_goals_scored: int = 0
var _human_shots: int = 0
var _human_passes: int = 0
var _blue_possession_pct: int = 50
var _rewards_awarded: bool = false

var _commentary_label: Label = null
var _commentary_timer: float = 0.0

var _human_ref: Node3D = null
var _blue_refs: Array = []
var _red_refs: Array = []
var _ball_ref: Node3D = null

var _minimap: Control = null
var _stamina_bar: ProgressBar = null
var _stamina_fill: StyleBoxFlat = null
var _pause_btn: Button = null
var _tactic_btn: Button = null
var _pause_panel: PanelContainer = null
var _pause_main_box: VBoxContainer = null
var _pause_settings_box: VBoxContainer = null
var _p_sfx_btn: Button = null
var _p_hap_btn: Button = null
var _p_speed_btn: Button
var _p_perf_btn: Button = null
var _fps_label: Label = null
var _fps_timer: float = 0.0
var _map_timer := 0.0
var _replay_bar: Variant

class MinimapControl extends Control:
	var hud: MatchHUD = null
	func _draw() -> void:
		if hud == null:
			return
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.05, 0.24, 0.12, 0.80), true)
		draw_rect(rect, Color(0.85, 0.96, 0.90, 0.70), false, 1.5)
		# Vertical halfway line, center circle, and left/right penalty boxes
		draw_line(Vector2(size.x * 0.5, 0.0), Vector2(size.x * 0.5, size.y), Color(1, 1, 1, 0.45), 1.0)
		var half_w: float = GameManager.get_pitch_width()*0.5
		var half_l: float = GameManager.get_pitch_length()*0.5
		var m := MatchRules.markings(half_l*2)
		var scale_m := size / Vector2(half_l*2,half_w*2)
		var ink := Color(1,1,1,0.45)
		draw_arc(size*0.5,m.circle*minf(scale_m.x,scale_m.y),0,TAU,32,ink,1.0)
		for box in [m.box,m.goal_area]:
			var extent := Vector2(box.y,box.x)*scale_m
			for x in [0.0,size.x-extent.x]:
				draw_rect(Rect2(Vector2(x,(size.y-extent.y)*0.5),extent),ink,false,1.0)
		var to_map := func(pos: Vector3) -> Vector2:
			# Landscape Broadcast orientation: +Z (Blue goal) = left, -Z (Red goal) = right, -X = top, +X = bottom
			var u: float = clampf((half_l - pos.z) / (half_l * 2.0), 0.04, 0.96)
			var v: float = clampf((pos.x + half_w) / (half_w * 2.0), 0.04, 0.96)
			return Vector2(u * size.x, v * size.y)

		for p in hud._blue_refs:
			if p != null and is_instance_valid(p):
				var pt: Vector2 = to_map.call(p.global_position)
				draw_circle(pt, 3.2, Color(0.22, 0.62, 1.0, 0.95))
				if p == hud._human_ref:
					draw_arc(pt, 5.5, 0.0, TAU, 14, Color(0.2, 0.98, 1.0, 1.0), 1.8)
		for p in hud._red_refs:
			if p != null and is_instance_valid(p):
				var pt: Vector2 = to_map.call(p.global_position)
				draw_circle(pt, 3.2, Color(0.95, 0.28, 0.28, 0.95))
		if hud._ball_ref != null and is_instance_valid(hud._ball_ref):
			var bpt: Vector2 = to_map.call(hud._ball_ref.global_position)
			draw_circle(bpt, 2.8, Color(1.0, 1.0, 1.0, 1.0))

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_hud_polish()
	_setup_minimap_stamina_pause()
	if goal_label != null:
		goal_label.add_theme_font_size_override("font_size", 42)
	if goal_banner != null:
		goal_banner.visible = false
	if match_over_panel != null:
		match_over_panel.visible = false

	if camera_btn != null:
		camera_btn.pressed.connect(func(): camera_switch_pressed.emit())
	if play_again_btn != null:
		if NetworkManager.lan_duel:
			play_again_btn.text="LAN LOBBY"
		play_again_btn.pressed.connect(func(): play_again_pressed.emit())
	if main_menu_btn != null:
		main_menu_btn.pressed.connect(func():
			get_tree().paused = false
			get_tree().change_scene_to_file("res://ui/MainMenu.tscn")
		)

	if EventBus.has_signal("goal_scored"):
		EventBus.goal_scored.connect(_on_goal_scored)
	if EventBus.has_signal("match_time_updated"):
		EventBus.match_time_updated.connect(_on_match_time_updated)
	if EventBus.has_signal("match_ended"):
		EventBus.match_ended.connect(_on_match_ended)
	if EventBus.has_signal("camera_mode_changed"):
		EventBus.camera_mode_changed.connect(_on_camera_mode_changed)
	if EventBus.has_signal("match_event"):
		EventBus.match_event.connect(_on_match_event)

	_update_score_display()

func set_match_refs(p_human: Node3D, p_blue: Array, p_red: Array, p_ball: Node3D) -> void:
	_human_ref = p_human
	_blue_refs = p_blue
	_red_refs = p_red
	_ball_ref = p_ball

func _apply_hud_polish() -> void:
	var body_font: Font = load("res://assets/fonts/Figtree-VF.subset.woff2") if ResourceLoader.exists("res://assets/fonts/Figtree-VF.subset.woff2") else null
	var display_font: Font = load("res://assets/fonts/Sora-VF.subset.woff2") if ResourceLoader.exists("res://assets/fonts/Sora-VF.subset.woff2") else null
	var root_ctrl: Control = get_node_or_null("Root") as Control
	if root_ctrl != null and body_font != null:
		var t: Theme = Theme.new()
		t.default_font = body_font
		root_ctrl.theme = t

	if display_font != null:
		if score_label != null:
			score_label.add_theme_font_override("font", display_font)
			score_label.add_theme_font_size_override("font_size", 22)
		if timer_label != null:
			timer_label.add_theme_font_override("font", display_font)
			timer_label.add_theme_font_size_override("font_size", 20)
			timer_label.add_theme_color_override("font_color", Color(0.32, 0.95, 0.62, 1.0))
		if goal_label != null:
			goal_label.add_theme_font_override("font", display_font)
			goal_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.30, 1.0))
			goal_label.add_theme_constant_override("outline_size", 8)
			goal_label.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.10, 0.92))
			goal_label.add_theme_constant_override("shadow_offset_x", 0)
			goal_label.add_theme_constant_override("shadow_offset_y", 4)
			goal_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))

	# Clean floating Goal/Countdown banner (no dark box blocking pitch, positioned higher)
	if goal_banner != null:
		goal_banner.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		goal_banner.anchor_top = 0.26
		goal_banner.anchor_bottom = 0.26
		goal_banner.offset_top = -36.0
		goal_banner.offset_bottom = 36.0

	if match_over_panel != null:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = Color(0.04, 0.09, 0.13, 0.92)
		sb.border_color = Color(0.32, 0.95, 0.62, 0.65)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(16)
		sb.content_margin_left = 20
		sb.content_margin_right = 20
		sb.content_margin_top = 14
		sb.content_margin_bottom = 14
		match_over_panel.add_theme_stylebox_override("panel", sb)

	# Sleek Champions League / DLS-style Broadcast Scoreboard Pill behind TopBar
	var top_bar: Control = get_node_or_null("Root/TopBar") as Control
	if root_ctrl != null and top_bar != null:
		var score_pill: Panel = Panel.new()
		score_pill.name = "ScoreBroadcastPill"
		score_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
		score_pill.offset_left = -236.0
		score_pill.offset_top = 10.0
		score_pill.offset_right = 236.0
		score_pill.offset_bottom = 52.0
		score_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pill_sb: StyleBoxFlat = StyleBoxFlat.new()
		pill_sb.bg_color = Color(0.04, 0.08, 0.14, 0.90)
		pill_sb.border_color = Color(0.32, 0.95, 0.62, 0.55)
		pill_sb.set_border_width_all(2)
		pill_sb.set_corner_radius_all(14)
		score_pill.add_theme_stylebox_override("panel", pill_sb)
		root_ctrl.add_child(score_pill)
		root_ctrl.move_child(score_pill, 0)

func _setup_minimap_stamina_pause() -> void:
	var root_ctrl: Control = get_node_or_null("Root") as Control
	if root_ctrl == null:
		return

	# 1. Tactical Minimap Radar (top-left)
	var mm: MinimapControl = MinimapControl.new()
	mm.name = "Minimap"
	mm.hud = self
	mm.position = Vector2(16.0, 14.0)
	mm.size = Vector2(150.0, 95.0)
	mm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(mm)
	if NetworkManager.lan_duel:
		_link=Label.new()
		root_ctrl.add_child(_link)
		_link.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_link.offset_left=-160
		_link.offset_right=160
		_link.offset_top=66
		_link.offset_bottom=94
		_link.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		_link.mouse_filter=Control.MOUSE_FILTER_IGNORE
		_link.add_theme_constant_override("outline_size",5)
	_minimap = mm

	# 2. Live Stamina Bar (top-center under TopBar)
	_stamina_bar = ProgressBar.new()
	_stamina_bar.name = "StaminaBar"
	_stamina_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_stamina_bar.offset_left = -90.0
	_stamina_bar.offset_top = 56.0
	_stamina_bar.offset_right = 90.0
	_stamina_bar.offset_bottom = 68.0
	_stamina_bar.min_value = 0.0
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.show_percentage = false
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamina_fill = StyleBoxFlat.new()
	_stamina_fill.bg_color = Color(0.24, 0.90, 0.52, 0.95)
	_stamina_fill.set_corner_radius_all(5)
	_stamina_bar.add_theme_stylebox_override("fill", _stamina_fill)
	root_ctrl.add_child(_stamina_bar)

	# 2b. Live Commentary / Event Callout Banner (below stamina bar)
	_commentary_label = Label.new()
	_commentary_label.name = "CommentaryLabel"
	_commentary_label.visible = false
	_commentary_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_commentary_label.offset_left = -220.0
	_commentary_label.offset_top = 74.0
	_commentary_label.offset_right = 220.0
	_commentary_label.offset_bottom = 110.0
	_commentary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_commentary_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_commentary_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_commentary_label.add_theme_font_size_override("font_size", 24)
	if ResourceLoader.exists("res://assets/fonts/Sora-VF.subset.woff2"):
		_commentary_label.add_theme_font_override("font", load("res://assets/fonts/Sora-VF.subset.woff2"))
	root_ctrl.add_child(_commentary_label)

	# 3. Pause button (top-right next to CameraBtn)
	_pause_btn = Button.new()
	_pause_btn.name = "PauseBtn"
	_pause_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_pause_btn.offset_left = -262.0
	_pause_btn.offset_top = 14.0
	_pause_btn.offset_right = -218.0
	_pause_btn.offset_bottom = 52.0
	_pause_btn.focus_mode = Control.FOCUS_NONE
	_pause_btn.text = "||"
	_pause_btn.pressed.connect(_toggle_pause)
	root_ctrl.add_child(_pause_btn)

	# 3b. Live Team Mentality TACTIC pill button (next to Pause)
	_tactic_btn = Button.new()
	_tactic_btn.name = "TacticBtn"
	_tactic_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_tactic_btn.offset_left = -384.0
	_tactic_btn.offset_top = 14.0
	_tactic_btn.offset_right = -270.0
	_tactic_btn.offset_bottom = 52.0
	_tactic_btn.focus_mode = Control.FOCUS_NONE
	_tactic_btn.pressed.connect(_on_cycle_tactic)
	root_ctrl.add_child(_tactic_btn)
	_refresh_tactic_btn()

	# 4. Pause Overlay Panel
	_pause_panel = PanelContainer.new()
	_pause_panel.name = "PausePanel"
	_pause_panel.visible = false
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.offset_left = -160.0
	_pause_panel.offset_top = -120.0
	_pause_panel.offset_right = 160.0
	_pause_panel.offset_bottom = 120.0
	var psb: StyleBoxFlat = StyleBoxFlat.new()
	psb.bg_color = Color(0.04, 0.09, 0.14, 0.95)
	psb.border_color = Color(0.32, 0.95, 0.62, 0.7)
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(16)
	psb.content_margin_left = 20
	psb.content_margin_right = 20
	psb.content_margin_top = 16
	psb.content_margin_bottom = 16
	_pause_panel.add_theme_stylebox_override("panel", psb)

	var pvbox: VBoxContainer = VBoxContainer.new()
	pvbox.add_theme_constant_override("separation", 10)
	pvbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_panel.add_child(pvbox)
	_pause_main_box = pvbox

	var ptitle: Label = Label.new()
	ptitle.text = "MATCH PAUSED"
	ptitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ptitle.add_theme_font_size_override("font_size", 22)
	pvbox.add_child(ptitle)

	var resume_btn: Button = Button.new()
	resume_btn.text = "RESUME"
	resume_btn.custom_minimum_size = Vector2(0, 38)
	resume_btn.focus_mode = Control.FOCUS_NONE
	resume_btn.pressed.connect(_toggle_pause)
	pvbox.add_child(resume_btn)

	if not NetworkManager.is_online() and not GameManager.is_practice_mode and not GameManager.is_boss_duel:
		var tactics := Button.new()
		tactics.text = "TACTICS  /  SUBS"
		tactics.custom_minimum_size.y = 38
		tactics.focus_mode = Control.FOCUS_NONE
		tactics.pressed.connect(func(): preload("res://ui/TeamSheet.gd").new().open(self,get_parent()))
		pvbox.add_child(tactics)

	var restart_btn: Button = Button.new()
	restart_btn.visible = not NetworkManager.lan_duel
	restart_btn.text = "RESTART"
	restart_btn.custom_minimum_size = Vector2(0, 38)
	restart_btn.focus_mode = Control.FOCUS_NONE
	restart_btn.pressed.connect(func():
		get_tree().paused = false
		_pause_panel.visible = false
		play_again_pressed.emit()
	)
	pvbox.add_child(restart_btn)

	var settings_btn: Button = Button.new()
	settings_btn.text = "SETTINGS"
	settings_btn.custom_minimum_size = Vector2(0, 38)
	settings_btn.focus_mode = Control.FOCUS_NONE
	settings_btn.pressed.connect(func():
		_refresh_pause_settings_ui()
		_pause_main_box.visible = false
		_pause_settings_box.visible = true
	)
	pvbox.add_child(settings_btn)

	var menu_btn: Button = Button.new()
	menu_btn.text = "MAIN MENU"
	menu_btn.custom_minimum_size = Vector2(0, 38)
	menu_btn.focus_mode = Control.FOCUS_NONE
	menu_btn.pressed.connect(func():
		get_tree().paused = false
		get_tree().change_scene_to_file("res://ui/MainMenu.tscn")
	)
	pvbox.add_child(menu_btn)

	# Inline Pause Settings sub-view
	_pause_settings_box = VBoxContainer.new()
	_pause_settings_box.visible = false
	_pause_settings_box.add_theme_constant_override("separation", 10)
	_pause_settings_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_panel.add_child(_pause_settings_box)

	var stitle: Label = Label.new()
	stitle.text = "SETTINGS"
	stitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stitle.add_theme_font_size_override("font_size", 20)
	_pause_settings_box.add_child(stitle)

	_p_sfx_btn = Button.new()
	_p_sfx_btn.custom_minimum_size = Vector2(0, 38)
	_p_sfx_btn.focus_mode = Control.FOCUS_NONE
	_p_sfx_btn.pressed.connect(func():
		if ProfileManager != null and ProfileManager.has_method("update_settings"):
			var cur: bool = bool(ProfileManager.settings.get("sfx_enabled", true))
			ProfileManager.update_settings({"sfx_enabled": not cur})
		_refresh_pause_settings_ui()
	)
	_pause_settings_box.add_child(_p_sfx_btn)

	_p_hap_btn = Button.new()
	_p_hap_btn.custom_minimum_size = Vector2(0, 38)
	_p_hap_btn.focus_mode = Control.FOCUS_NONE
	_p_hap_btn.pressed.connect(func():
		if ProfileManager != null and ProfileManager.has_method("update_settings"):
			var cur: bool = bool(ProfileManager.settings.get("haptics_enabled", true))
			ProfileManager.update_settings({"haptics_enabled": not cur})
		_refresh_pause_settings_ui()
	)
	_pause_settings_box.add_child(_p_hap_btn)

	_p_perf_btn = Button.new()
	_p_perf_btn.custom_minimum_size = Vector2(0, 38)
	_p_perf_btn.focus_mode = Control.FOCUS_NONE
	_p_perf_btn.pressed.connect(func():
		if ProfileManager != null and ProfileManager.has_method("update_settings"):
			var cur := GameManager.graphics_mode
			ProfileManager.update_settings({"graphics_mode": (cur+1)%GameManager.QUALITY_NAMES.size()})
		_refresh_pause_settings_ui()
	)
	_pause_settings_box.add_child(_p_perf_btn)
	_p_speed_btn = Button.new()
	_p_speed_btn.custom_minimum_size.y = 42
	_p_speed_btn.visible = not NetworkManager.is_online()
	_p_speed_btn.pressed.connect(func():
		ProfileManager.cycle_game_speed()
		var scene := get_tree().current_scene
		if scene and scene.has_method("apply_game_speed"):
			scene.apply_game_speed()
		_refresh_pause_settings_ui()
	)
	_pause_settings_box.add_child(_p_speed_btn)

	var pback_btn: Button = Button.new()
	pback_btn.text = "BACK"
	pback_btn.custom_minimum_size = Vector2(0, 38)
	pback_btn.focus_mode = Control.FOCUS_NONE
	pback_btn.pressed.connect(func():
		_pause_settings_box.visible = false
		_pause_main_box.visible = true
	)
	_pause_settings_box.add_child(pback_btn)

	root_ctrl.add_child(_pause_panel)

	# 5. Live FPS Counter (bottom-left directly above PC controls hint)
	_fps_label = Label.new()
	_fps_label.name = "FpsLabel"
	_fps_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_fps_label.offset_left = 18.0
	_fps_label.offset_top = -56.0
	_fps_label.offset_right = 140.0
	_fps_label.offset_bottom = -34.0
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_label.add_theme_font_size_override("font_size", 14)
	_fps_label.text = "FPS: 60"
	root_ctrl.add_child(_fps_label)

	_replay_bar = preload("res://ui/ReplayBar.gd").new()
	add_child(_replay_bar)
	_replay_bar.hide()

func show_replay_controls(show: bool, replay_data: Dictionary = {}) -> void:
	$Root.visible = not show
	_replay_bar.visible = show
	if show:
		_replay_bar.begin(get_tree().current_scene,replay_data)
	else:
		hide_banner()
		_replay_bar.release_clip()

func _refresh_pause_settings_ui() -> void:
	if ProfileManager == null:
		return
	var st: Dictionary = ProfileManager.get("settings") if ProfileManager.get("settings") is Dictionary else {}
	if _p_sfx_btn != null:
		_p_sfx_btn.text = "SFX: %s" % ("ON" if bool(st.get("sfx_enabled", true)) else "OFF")
	if _p_hap_btn != null:
		_p_hap_btn.text = "VIBRATION: %s" % ("ON" if bool(st.get("haptics_enabled", true)) else "OFF")
	if _p_speed_btn != null:
		_p_speed_btn.text = "GAME SPEED  %d%%" % int(st.get("game_speed",85))
	if _p_perf_btn != null:
		_p_perf_btn.text = "GRAPHICS: " + GameManager.graphics_label()

var _last_back_ms := -500

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		_handle_back()

func _handle_back() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_back_ms < 180:
		return
	_last_back_ms = now
	if GameManager.replay_active:
		replay_skip_pressed.emit()
		return
	if has_node("TeamSheet"):
		get_node("TeamSheet").close()
		return
	if match_over_panel != null and match_over_panel.visible:
		main_menu_btn.pressed.emit()
	elif _pause_settings_box != null and _pause_settings_box.is_visible_in_tree():
		_pause_settings_box.hide()
		_pause_main_box.show()
	else:
		_toggle_pause()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: Key = (event as InputEventKey).keycode
		if kc == KEY_ESCAPE or kc == KEY_BACK:
			get_viewport().set_input_as_handled()
			_handle_back()
		elif kc == KEY_T:
			_on_cycle_tactic()

func _on_cycle_tactic() -> void:
	if GameManager != null and GameManager.has_method("cycle_team_mentality"):
		GameManager.cycle_team_mentality()
	_refresh_tactic_btn()

func _refresh_tactic_btn() -> void:
	if _tactic_btn == null:
		return
	var m: int = int(GameManager.get("team_mentality")) if GameManager != null else 1
	var short_name: String = "BAL"
	var bg: Color = Color(0.18, 0.24, 0.34, 0.90)
	if m == 0:
		short_name = "DEF"
		bg = Color(0.12, 0.42, 0.82, 0.92)
	elif m == 2:
		short_name = "ATK"
		bg = Color(0.86, 0.26, 0.18, 0.92)
	_tactic_btn.text = "TACTIC: %s" % short_name
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(1.0, 1.0, 1.0, 0.45)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	_tactic_btn.add_theme_stylebox_override("normal", sb)
	_tactic_btn.add_theme_stylebox_override("hover", sb)
	_tactic_btn.add_theme_stylebox_override("pressed", sb)

func _toggle_pause() -> void:
	if GameManager.replay_active:
		return
	if match_over_panel != null and match_over_panel.visible:
		return
	var next_paused: bool = not _pause_panel.visible if NetworkManager.lan_duel else not get_tree().paused
	var controls := get_node_or_null("../TouchControls")
	if controls != null:
		controls.reset_input()
	get_tree().paused = next_paused and not NetworkManager.lan_duel
	if NetworkManager.lan_duel and controls:
		controls.visible=not next_paused
	if _pause_panel != null:
		_pause_panel.visible = next_paused

var _link: Label
var _next_ping := 0

func _process(delta: float) -> void:
	if _link and Time.get_ticks_msec()>=_next_ping:
		_next_ping=Time.get_ticks_msec()+500
		if NetworkManager.expiry>0:
			_link.text="Guest reconnecting  %ds" % ceili((NetworkManager.expiry-Time.get_ticks_msec())/1000.0)
		else:
			_link.text=("CO-OP" if NetworkManager.lan_coop else "VS")+"   %d ms" % NetworkManager.lan_ping()
	if GameManager != null:
		var gm_blue: int = int(GameManager.get("score_blue"))
		var gm_red: int = int(GameManager.get("score_red"))
		if gm_blue != _score_blue or gm_red != _score_red:
			var blue_scored: bool = gm_blue > _score_blue
			var red_scored: bool = gm_red > _score_red
			_score_blue = gm_blue
			_score_red = gm_red
			_update_score_display()
			if blue_scored:
				_show_goal_banner(MatchRules.TEAM_BLUE)
			elif red_scored:
				_show_goal_banner(MatchRules.TEAM_RED)

	if _goal_banner_timer > 0.0:
		_goal_banner_timer -= delta
		if _goal_banner_timer <= 0.0 and goal_banner != null:
			goal_banner.visible = false

	if _commentary_timer > 0.0:
		_commentary_timer -= delta
		if _commentary_timer <= 0.0 and _commentary_label != null:
			_commentary_label.visible = false

	_map_timer -= delta
	if _minimap != null and _map_timer <= 0:
		_map_timer = 0.08 if GameManager.graphics_level <= GameManager.Graphics.LOW else 0.0
		_minimap.queue_redraw()

	if _fps_label != null:
		_fps_timer += delta
		if _fps_timer >= 0.25:
			_fps_timer = 0.0
			var fps: int = int(Engine.get_frames_per_second())
			_fps_label.text = "FPS: %d" % fps
			var fcol: Color = Color(0.24, 0.94, 0.55, 0.95) if fps >= 50 else (Color(1.0, 0.84, 0.20, 0.95) if fps >= 30 else Color(0.98, 0.28, 0.25, 0.95))
			_fps_label.add_theme_color_override("font_color", fcol)

	if _stamina_bar != null and _human_ref != null and is_instance_valid(_human_ref):
		var st_val: Variant = _human_ref.get("current_stamina")
		if st_val == null:
			st_val = _human_ref.get("stamina")
		if st_val != null:
			var pct: float = clampf(float(st_val), 0.0, 100.0)
			_stamina_bar.value = pct
			if _stamina_fill != null:
				if pct > 50.0:
					_stamina_fill.bg_color = Color(0.24, 0.90, 0.52, 0.95)
				elif pct > 25.0:
					_stamina_fill.bg_color = Color(0.98, 0.78, 0.18, 0.95)
				else:
					_stamina_fill.bg_color = Color(0.95, 0.25, 0.22, 0.95)

func _show_goal_banner(scoring_team: int) -> void:
	if goal_label != null:
		if scoring_team == MatchRules.TEAM_BLUE:
			goal_label.text = "GOAL! BLUE SCORES!"
		else:
			goal_label.text = "GOAL! RED SCORES!"
	if goal_banner != null:
		goal_banner.visible = true
		_goal_banner_timer = 2.5

func show_countdown(text: String, auto_hide_seconds: float = 0.0) -> void:
	if goal_label != null:
		goal_label.text = text
	if goal_banner != null:
		goal_banner.visible = true
	_goal_banner_timer = auto_hide_seconds

func hide_countdown() -> void:
	_goal_banner_timer = 0.0
	if goal_banner != null:
		goal_banner.visible = false

func hide_banner() -> void:
	hide_countdown()

func _on_match_event(text: String, color: Color) -> void:
	if _commentary_label == null:
		return
	_commentary_label.text = text
	_commentary_label.add_theme_color_override("font_color", color)
	_commentary_label.visible = true
	_commentary_timer = 1.6

func set_human_goals(count: int) -> void:
	_human_goals_scored = count

func set_human_stats(goals: int, shots: int, passes: int) -> void:
	_human_goals_scored = goals
	_human_shots = shots
	_human_passes = passes

func set_possession_pct(blue_pct: int) -> void:
	_blue_possession_pct = clampi(blue_pct, 0, 100)

func reset_hud() -> void:
	_score_blue = 0
	_score_red = 0
	_goal_banner_timer = 0.0
	_commentary_timer = 0.0
	_human_goals_scored = 0
	_human_shots = 0
	_human_passes = 0
	_rewards_awarded = false
	if _commentary_label != null:
		_commentary_label.visible = false
	if goal_banner != null:
		goal_banner.visible = false
	if match_over_panel != null:
		match_over_panel.visible = false
	if _pause_panel != null:
		_pause_panel.visible = false
	_update_score_display()

func _update_score_display() -> void:
	if score_label != null:
		if GameManager != null and GameManager.get("is_penalty_shootout") == true:
			var pb: int = int(GameManager.get("penalties_blue"))
			var pr: int = int(GameManager.get("penalties_red"))
			var rd: int = int(GameManager.get("penalty_round"))
			score_label.text = "PENALTIES  %d - %d  (RD %d)" % [pb, pr, rd]
			if timer_label != null:
				timer_label.text = "SHOOTOUT"
		elif GameManager != null and GameManager.get("is_practice_mode") == true:
			score_label.text = ["FREE PRACTICE  |  GOALS: %d" % _score_blue,"CLOSE CONTROL","FINISHING"][GameManager.drill]
			if timer_label != null:
				timer_label.text = "PRACTICE"
		else:
			var opponent: String = "RED" if NetworkManager.is_online() or GameManager.is_boss_duel else ProfileManager.rival_name().to_upper()
			score_label.text = "BLUE  %d  -  %d  %s" % [_score_blue, _score_red,opponent]

func _on_goal_scored(scoring_team: int) -> void:
	if GameManager != null:
		_score_blue = int(GameManager.get("score_blue"))
		_score_red = int(GameManager.get("score_red"))
	else:
		if scoring_team == MatchRules.TEAM_BLUE:
			_score_blue += 1
		else:
			_score_red += 1
	_update_score_display()
	_show_goal_banner(scoring_team)

func _on_match_time_updated(seconds_left: float, half: int) -> void:
	if timer_label == null:
		return
	if GameManager != null and GameManager.get("is_practice_mode") == true:
		timer_label.text = "PRACTICE"
		return
	var total_sec: int = maxi(0, int(ceilf(seconds_left)))
	var mins: int = total_sec / 60
	var secs: int = total_sec % 60
	var half_str: String = "1ST"
	if half == 2:
		half_str = "2ND"
	elif half >= 3:
		half_str = "OT"
		timer_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.20, 1.0))
	else:
		timer_label.add_theme_color_override("font_color", Color(0.32, 0.95, 0.62, 1.0))
	timer_label.text = "%s  %02d:%02d" % [half_str, mins, secs]

var _report_button: Button

func _open_map() -> void:
	var game := get_tree().current_scene
	var panel := PopupPanel.new()
	add_child(panel)
	panel.popup_hide.connect(panel.queue_free)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var map := preload("res://ui/MatchMap.gd").new()
	map.setup(game.metrics,game)
	var picker := OptionButton.new()
	picker.add_item("Team comparison")
	for i in map.size_per_team:
		picker.add_item("Slot %d   %s" % [i+1,map.roles[i]])
	picker.add_item("Shots under pressure")
	picker.add_item("First touch by position")
	picker.item_selected.connect(func(index: int):
		map.selected = map.size_per_team-index-1 if index > map.size_per_team else index-1
		map.queue_redraw()
	)
	column.add_child(picker)
	var totals: Dictionary = game.ball.shot_totals
	var summary := Label.new()
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.text = "BLUE   %d  On target  %d     /     %d  Blocks  %d     /     %d  Saves  %d   RED" % [
		totals.on_target[0],totals.on_target[1],totals.blocks[0],totals.blocks[1],totals.saves[0],totals.saves[1]]
	column.add_child(summary)
	column.add_child(map)
	var close := Button.new()
	close.text = "BACK TO RESULT"
	close.custom_minimum_size.y = 42
	close.pressed.connect(panel.hide)
	column.add_child(close)
	panel.popup_centered()

func _on_match_ended(score_blue: int, score_red: int) -> void:
	_score_blue = score_blue
	_score_red = score_red
	_update_score_display()

	if final_score_label != null:
		var pen_b: int = int(GameManager.get("penalties_blue")) if GameManager != null else 0
		var pen_r: int = int(GameManager.get("penalties_red")) if GameManager != null else 0
		var has_pens: bool = (pen_b > 0 or pen_r > 0)
		var winner: String = "DRAW!"
		if score_blue > score_red or (score_blue == score_red and pen_b > pen_r):
			winner = "BLUE WINS!"
		elif score_red > score_blue or (score_blue == score_red and pen_r > pen_b):
			winner = "RED WINS!"
		if has_pens:
			final_score_label.text = "%s\nFT %d - %d (PEN %d - %d)" % [winner, score_blue, score_red, pen_b, pen_r]
		else:
			final_score_label.text = "%s\nBLUE %d - %d RED" % [winner, score_blue, score_red]

	if not NetworkManager.lan_duel and not _rewards_awarded and ProfileManager != null and ProfileManager.has_method("award_match_rewards"):
		_rewards_awarded = true
		var league_game := not NetworkManager.is_online() and not GameManager.is_boss_duel and not GameManager.is_practice_mode
		var shootout := score_blue == score_red and GameManager.penalties_blue != GameManager.penalties_red
		var won := score_blue > score_red or (shootout and GameManager.penalties_blue > GameManager.penalties_red)
		var draw := score_blue == score_red and not shootout
		var seconds := GameManager.half_seconds() if league_game else 120.0
		var factor := ProfileManager.match_factor(seconds)
		var res: Dictionary = ProfileManager.award_match_rewards(won, draw, _human_goals_scored,seconds)
		var streak_bonus: int = 0
		if ProfileManager.has_method("record_quest_progress"):
			var qres: Variant = ProfileManager.record_quest_progress(won, _human_goals_scored)
			if qres is Dictionary:
				streak_bonus = int(qres.get("streak_bonus", 0))
		var reward_text: String = "+%d Credits  |  +%d XP  (LV %d)" % [
			int(res.get("credits_earned", 0)),
			int(res.get("xp_earned", 0)),
			int(res.get("level", 1))
		]
		if not is_equal_approx(factor,1.0):
			reward_text += "   •   %.2fx base" % factor
		if streak_bonus > 0:
			reward_text += "\n+%d CR STREAK CRATE!" % streak_bonus
		if GameManager != null and GameManager.get("is_boss_duel") == true and won:
			if ProfileManager.has_method("add_credits"):
				ProfileManager.add_credits(200)
			GameManager.set("boss_duel_index", int(GameManager.get("boss_duel_index")) + 1)
			reward_text += "\n+200 CR BOSS BOUNTY!"
		if EconomyGateway != null and EconomyGateway.has_method("get_match_ticket_bonus"):
			var ticket_bonus := roundi(EconomyGateway.get_match_ticket_bonus()*minf(1.0,factor))
			if ticket_bonus > 0:
				if ProfileManager.has_method("add_credits"):
					ProfileManager.add_credits(ticket_bonus)
				reward_text += "  |  +%d Stadium Bonus" % ticket_bonus
		var won_league: bool = false
		if league_game:
			if play_again_btn:
				play_again_btn.text = "NEXT MATCH"
			var scene := get_tree().current_scene
			var stats: Dictionary = scene.match_summary() if scene and scene.has_method("match_summary") else {}
			var lres := ProfileManager.record_league_match(score_blue,score_red,GameManager.penalties_blue,GameManager.penalties_red,stats)
			won_league = bool(lres.get("champion", false))
			if lres.rank>0:
				reward_text+="   /   Rank %d of 6" % lres.rank
			if won_league:
				reward_text += "\nLEAGUE CHAMPION! +%d CR" % int(lres.get("bonus_credits", 500))
				if not str(lres.get("celebration_reward", "")).is_empty():
					reward_text += "  + " + str(lres.celebration_reward)
			elif lres.get("season_finished",false):
				reward_text += "\nSeason %d complete   •   %d pts" % [int(lres.season)-1,lres.points]
			else:
				reward_text += "\nLeague S%d — PTS: %d (Match %d/5)" % [
					int(lres.get("season", 1)),
					int(lres.get("points", 0)),
					int(lres.get("matchday", 1))
				]
		var rating: float = snappedf(clampf(6.0 + float(_human_goals_scored) * 1.4 + float(_human_shots) * 0.25 + float(_human_passes) * 0.15, 5.5, 10.0), 0.1)
		if ProfileManager.has_method("record_career_match"):
			ProfileManager.record_career_match(won, _human_goals_scored, rating, won_league)
		reward_text += "\nPOSSESSION: %d%% - %d%%  |  Rating: %.1f / 10" % [_blue_possession_pct, 100 - _blue_possession_pct, rating]
		if rating >= 8.0:
			if ProfileManager.has_method("add_credits"):
				var bonus := roundi(50.0*minf(factor,1.0))
				ProfileManager.add_credits(bonus)
				reward_text += "  —  MAN OF THE MATCH! +%d CR" % bonus
		if reward_label != null:
			var game := get_tree().current_scene
			if game != null and game.has_method("team_report"):
				var report: String = game.team_report()
				if not report.is_empty():
					reward_text += "\n" + report
					if _report_button == null:
						_report_button = Button.new()
						_report_button.text = "MATCH MAPS  /  xG"
						_report_button.custom_minimum_size.y = 40
						_report_button.pressed.connect(_open_map)
						reward_label.get_parent().add_child(_report_button)
						_report_button.move_to_front()
			reward_label.text = reward_text

	if match_over_panel != null:
		match_over_panel.visible = true

func _on_camera_mode_changed(mode_name: String) -> void:
	if camera_btn != null:
		camera_btn.text = "CAM: %s (C)" % mode_name
