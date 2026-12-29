extends Node

const HALF_DURATION: float = 120.0
var match_speed := 1.0
var offline_half_seconds := 120
var replay_active := false

func half_seconds() -> float:
	if NetworkManager.is_online() or is_boss_duel or is_practice_mode:
		return HALF_DURATION
	return float(clampi(offline_half_seconds, 30, 2700))

const OVERTIME_DURATION: float = 30.0
const TOTAL_HALVES: int = 2
const KICKOFF_DELAY: float = 2.0

var score_blue: int = 0
var score_red: int = 0
var match_time_left: float = HALF_DURATION
var current_half: int = 1
var is_match_active: bool = false
var selected_camera_mode: int = 0
var ai_difficulty: int = 1 # 0=EASY, 1=NORMAL, 2=PRO
var team_mentality: int = 1 # 0=DEFEND, 1=BALANCED, 2=ATTACK
var drill := 0
var is_practice_mode: bool = false
var is_boss_duel: bool = false
var boss_duel_index: int = 0
var stadium_time_mode: int = 0 # 0=DAY, 1=SUNSET, 2=NIGHT
var weather_mode: int = 0 # 0=CLEAR, 1=RAIN, 2=SNOW
var team_size: int = 5 # 5, 7, or 11
var selected_stadium: int = 0 # 0=STREET CAGE, 1=FOOTBALL COURT, 2=GRAND STADIUM
var is_penalty_shootout: bool = false
var penalties_blue: int = 0
var penalties_red: int = 0
var kicks_blue: int = 0
var kicks_red: int = 0
var penalty_kicker_team: int = MatchRules.TEAM_BLUE
var penalty_round: int = 1

var _goal_cooldown: bool = false
var _kickoff_timer: float = 0.0
var _net_match_ended_emitted: bool = false


func _ready() -> void:
	if OS.has_feature("android"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
	get_tree().set_auto_accept_quit(false)
	EventBus.goal_scored.connect(register_goal)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()


func _process(delta: float) -> void:
	_track_render_rate()
	if NetworkManager != null and NetworkManager.is_online() and not NetworkManager.is_server_authority():
		return

	if not is_match_active:
		return

	if _goal_cooldown:
		if replay_active:
			return
		_kickoff_timer -= delta
		if _kickoff_timer <= 0.0:
			_goal_cooldown = false
			EventBus.kickoff_reset.emit()
		return

	if is_practice_mode or is_penalty_shootout:
		return

	match_time_left -= delta / match_speed
	if match_time_left <= 0.0:
		if current_half < TOTAL_HALVES:
			current_half += 1
			match_time_left = half_seconds()
			EventBus.match_time_updated.emit(match_time_left, current_half)
			EventBus.kickoff_reset.emit()
		elif current_half == TOTAL_HALVES and score_blue == score_red and not NetworkManager.lan_duel:
			current_half = 3
			match_time_left = OVERTIME_DURATION
			EventBus.match_time_updated.emit(match_time_left, current_half)
			EventBus.match_event.emit("GOLDEN GOAL! NEXT GOAL WINS!", Color(1.0, 0.85, 0.2))
			EventBus.kickoff_reset.emit()
		elif current_half == 3 and score_blue == score_red:
			current_half = 4
			match_time_left = 0.0
			is_penalty_shootout = true
			penalties_blue = 0
			penalties_red = 0
			kicks_blue = 0
			kicks_red = 0
			penalty_kicker_team = MatchRules.TEAM_BLUE
			penalty_round = 1
			EventBus.match_time_updated.emit(0.0, current_half)
			EventBus.match_event.emit("PENALTY SHOOTOUT!", Color(1.0, 0.85, 0.2))
			EventBus.kickoff_reset.emit()
		else:
			match_time_left = 0.0
			is_match_active = false
			EventBus.match_time_updated.emit(0.0, current_half)
			EventBus.match_ended.emit(score_blue, score_red)
	else:
		EventBus.match_time_updated.emit(match_time_left, current_half)


func start_match() -> void:
	replay_active = false
	score_blue = 0
	score_red = 0
	match_time_left = 60.0 if is_boss_duel else half_seconds()
	current_half = 2 if is_boss_duel else 1
	is_match_active = true
	is_penalty_shootout = false
	penalties_blue = 0
	penalties_red = 0
	kicks_blue = 0
	kicks_red = 0
	penalty_kicker_team = MatchRules.TEAM_BLUE
	penalty_round = 1
	_goal_cooldown = false
	_kickoff_timer = 0.0
	_net_match_ended_emitted = false
	EventBus.match_time_updated.emit(match_time_left, current_half)
	EventBus.kickoff_reset.emit()


func register_goal(scoring_team: int) -> void:
	if not is_match_active or _goal_cooldown or is_penalty_shootout:
		return

	if scoring_team == MatchRules.TEAM_BLUE:
		score_blue += 1
	elif scoring_team == MatchRules.TEAM_RED:
		score_red += 1

	if current_half == 3:
		is_match_active = false
		_goal_cooldown = false
		EventBus.match_event.emit("GOLDEN GOAL WINNER!", Color(1.0, 0.9, 0.1))
		EventBus.match_ended.emit(score_blue, score_red)
		return

	# MainMatch owns practice resets, including drill scoring.
	if is_practice_mode:
		return
	_goal_cooldown = true
	_kickoff_timer = KICKOFF_DELAY


func extend_goal_pause(duration: float) -> void:
	if _goal_cooldown:
		if replay_active:
			return
		_kickoff_timer = maxf(_kickoff_timer, duration)


func reset_match() -> void:
	replay_active = false
	score_blue = 0
	score_red = 0
	match_time_left = half_seconds()
	current_half = 1
	is_match_active = false
	is_penalty_shootout = false
	penalties_blue = 0
	penalties_red = 0
	kicks_blue = 0
	kicks_red = 0
	penalty_kicker_team = MatchRules.TEAM_BLUE
	penalty_round = 1
	_goal_cooldown = false
	_kickoff_timer = 0.0
	_net_match_ended_emitted = false
	EventBus.match_time_updated.emit(match_time_left, current_half)
	EventBus.kickoff_reset.emit()


func record_penalty_kick(team: int, scored: bool) -> Dictionary:
	if team == MatchRules.TEAM_BLUE:
		kicks_blue += 1
		if scored:
			penalties_blue += 1
		penalty_kicker_team = MatchRules.TEAM_RED
	else:
		kicks_red += 1
		if scored:
			penalties_red += 1
		penalty_kicker_team = MatchRules.TEAM_BLUE

	penalty_round = maxi(kicks_blue, kicks_red)
	var finished: bool = false
	var winner: int = -1

	if kicks_blue <= 5 and kicks_red <= 5:
		var rem_blue: int = 5 - kicks_blue
		var rem_red: int = 5 - kicks_red
		if penalties_blue > penalties_red + rem_red:
			finished = true
			winner = MatchRules.TEAM_BLUE
		elif penalties_red > penalties_blue + rem_blue:
			finished = true
			winner = MatchRules.TEAM_RED
	else:
		# Sudden death: decided once both teams have taken equal kicks and scores differ
		if kicks_blue == kicks_red and penalties_blue != penalties_red:
			finished = true
			winner = MatchRules.TEAM_BLUE if penalties_blue > penalties_red else MatchRules.TEAM_RED

	if finished:
		is_match_active = false
		is_penalty_shootout = false
		EventBus.match_ended.emit(score_blue, score_red)

	return {
		"finished": finished,
		"winner": winner,
		"penalties_blue": penalties_blue,
		"penalties_red": penalties_red,
		"kicks_blue": kicks_blue,
		"kicks_red": kicks_red,
		"next_kicker_team": penalty_kicker_team,
	}


func apply_net_match_state(sb: int, sr: int, t: float, h: int, active: bool, ended: bool) -> void:
	score_blue = sb
	score_red = sr
	match_time_left = t
	current_half = h
	is_match_active = active
	EventBus.match_time_updated.emit(match_time_left, current_half)
	if ended and not _net_match_ended_emitted:
		_net_match_ended_emitted = true
		EventBus.match_ended.emit(score_blue, score_red)
	elif not ended:
		_net_match_ended_emitted = false


func get_attack_dir_z(team: int) -> float:
	var base_dir: float = -1.0 if team == MatchRules.TEAM_BLUE else 1.0
	return -base_dir if current_half == 2 else base_dir


func get_scoring_team_for_goal_z(goal_z_sign: float) -> int:
	if goal_z_sign < 0.0:
		return MatchRules.TEAM_BLUE if get_attack_dir_z(MatchRules.TEAM_BLUE) < 0.0 else MatchRules.TEAM_RED
	return MatchRules.TEAM_BLUE if get_attack_dir_z(MatchRules.TEAM_BLUE) > 0.0 else MatchRules.TEAM_RED


func get_ai_difficulty_speed_mult() -> float:
	match ai_difficulty:
		0:
			return 0.78
		2:
			return 1.04
		_:
			return 0.92


func get_ai_difficulty_name() -> String:
	match ai_difficulty:
		0:
			return "EASY"
		2:
			return "PRO"
		_:
			return "NORMAL"


func get_gk_reaction_delay() -> float:
	match ai_difficulty:
		0:
			return 0.36
		2:
			return 0.10
		_:
			return 0.18


func get_gk_reach_mult() -> float:
	match ai_difficulty:
		0:
			return 0.76
		2:
			return 1.04
		_:
			return 0.92


func get_team_mentality_name() -> String:
	match team_mentality:
		0:
			return "DEFEND"
		2:
			return "ATTACK"
		_:
			return "BALANCED"


func cycle_team_mentality() -> String:
	team_mentality = (team_mentality + 1) % 3
	var m_name: String = get_team_mentality_name()
	var col: Color = Color(0.35, 0.72, 1.0) if team_mentality == 0 else (Color(1.0, 0.42, 0.22) if team_mentality == 2 else Color(0.82, 0.88, 0.94))
	if EventBus != null:
		EventBus.match_event.emit("TACTICS: " + m_name, col)
	return m_name


func get_mentality_z_shift() -> float:
	match team_mentality:
		0:
			return -5.0
		2:
			return 5.5
		_:
			return 0.0


func get_stadium_time_name() -> String:
	match stadium_time_mode:
		1:
			return "SUNSET"
		2:
			return "NIGHT"
		_:
			return "DAY"


func get_weather_name() -> String:
	match weather_mode:
		1:
			return "RAIN"
		2:
			return "SNOW"
		_:
			return "CLEAR"


func get_pitch_length() -> float:
	match team_size:
		7:
			return 54.0
		11:
			return 72.0
		_:
			return MatchRules.PITCH_LENGTH


func get_pitch_width() -> float:
	match team_size:
		7:
			return 34.0
		11:
			return 46.0
		_:
			return MatchRules.PITCH_WIDTH


func get_stadium_name() -> String:
	match selected_stadium:
		1:
			return "FOOTBALL COURT"
		2:
			return "GRAND STADIUM"
		_:
			return "STREET CAGE"


enum Graphics { AUTO, LITE, LOW, MEDIUM, HIGH }
const QUALITY_NAMES := ["AUTO","LITE","LOW","MEDIUM","HIGH"]
var graphics_mode := -1
var graphics_level := Graphics.HIGH
var _sample_start := 0
var _sample_frames := 0
var _slow_windows := 0

func graphics_label() -> String:
	var prefix := "AUTO / " if graphics_mode == Graphics.AUTO else ""
	return prefix + QUALITY_NAMES[graphics_level] + " (%d)" % Engine.max_fps

func apply_graphics(mode: int) -> void:
	if graphics_mode == mode:
		return
	graphics_mode = mode
	_sample_start = 0
	_slow_windows = 0
	_set_quality(Graphics.HIGH if mode == Graphics.AUTO else mode)

func _set_quality(level: int) -> void:
	graphics_level = level
	Engine.max_fps = 30 if level <= Graphics.LOW else 60
	# ANGLE adds an intermediate framebuffer when scaling. Avoid it at 720p on Windows.
	var native := OS.get_name() == "Windows" and get_window().size.y <= 720
	get_viewport().scaling_3d_scale = 1.0 if native else float([1.0,0.55,0.72,0.85,1.0][level])
	get_tree().call_group("kit_lettering","set_visible",level > Graphics.LITE)
	get_tree().call_group("quality_pitches","apply_quality",level)
	for container in get_tree().get_nodes_in_group("quality_previews"):
		var view := container.get_child(0) as SubViewport
		if view:
			apply_preview_quality(container,view)

func apply_preview_quality(container: SubViewportContainer, view: SubViewport) -> void:
	container.stretch_shrink = 2 if graphics_level <= Graphics.LOW else 1
	view.msaa_3d = Viewport.MSAA_2X if graphics_level == Graphics.HIGH else Viewport.MSAA_DISABLED

func _track_render_rate() -> void:
	if graphics_mode != Graphics.AUTO or graphics_level == Graphics.LITE or DisplayServer.get_name() == "headless":
		return
	if not is_match_active or replay_active or get_tree().paused:
		_sample_start = 0
		return
	var now := Time.get_ticks_msec()
	if not _sample_start:
		_sample_start = now
		_sample_frames = 0
		return
	_sample_frames += 1
	if now - _sample_start >= 2000:
		_sample_fps(_sample_frames * 1000.0 / (now - _sample_start))
		_sample_start = 0

func _sample_fps(fps: float) -> void:
	if graphics_mode != Graphics.AUTO or graphics_level <= Graphics.LITE:
		return
	var threshold := 25.0 if graphics_level == Graphics.LOW else 34.0
	_slow_windows = _slow_windows + 1 if fps < threshold else 0
	if _slow_windows >= 2:
		_slow_windows = 0
		_set_quality(Graphics.LITE if fps < 15.0 else graphics_level - 1)
