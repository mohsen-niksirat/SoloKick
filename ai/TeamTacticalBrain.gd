class_name TeamTacticalBrain
extends Node

var team: int = MatchRules.TEAM_BLUE
var teammates: Array = []
var opponents: Array = []
var ball_ref: Node3D = null

var presser_player: Node3D = null
var pass_request_target: Node3D = null
var pass_request_timer: float = 0.0

var _tactic_timer: float = 0.0
var _roam_time: float = 0.0
const TACTIC_UPDATE_INTERVAL: float = 0.1

func _ready() -> void:
	if EventBus.has_signal("pass_requested"):
		EventBus.pass_requested.connect(_on_pass_requested)
	if EventBus.has_signal("kickoff_reset"):
		EventBus.kickoff_reset.connect(_on_kickoff_reset)

func setup(p_team: int, p_teammates: Array, p_opponents: Array, p_ball: Node3D) -> void:
	team = p_team
	teammates = p_teammates
	opponents = p_opponents
	ball_ref = p_ball

func _on_pass_requested(requester: Node) -> void:
	if requester == null or not is_instance_valid(requester):
		return
	if requester.get("team") == team:
		pass_request_target = requester as Node3D
		pass_request_timer = 1.5

func _on_kickoff_reset() -> void:
	presser_player = null
	pass_request_target = null
	pass_request_timer = 0.0

func _physics_process(delta: float) -> void:
	_roam_time += delta
	if pass_request_timer > 0.0:
		pass_request_timer -= delta
		if pass_request_timer <= 0.0:
			pass_request_target = null

	_tactic_timer -= delta
	if _tactic_timer <= 0.0:
		_tactic_timer = TACTIC_UPDATE_INTERVAL
		_update_presser()

func _update_presser() -> void:
	if ball_ref == null or not is_instance_valid(ball_ref):
		presser_player = null
		return

	var ball_pos: Vector3 = ball_ref.global_position
	var best_player: Node3D = null
	var best_dist_sq: float = INF

	for p in teammates:
		if p == null or not is_instance_valid(p):
			continue
		if p.get("is_human") == true:
			continue
		if p.get("role") == "GK":
			continue
		var d_sq: float = p.global_position.distance_squared_to(ball_pos)
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_player = p

	presser_player = best_player

func is_presser(player: Node3D) -> bool:
	return presser_player == player

func get_attack_dir_z() -> float:
	if GameManager != null and GameManager.has_method("get_attack_dir_z"):
		return float(GameManager.get_attack_dir_z(team))
	return -1.0 if team == MatchRules.TEAM_BLUE else 1.0

func _get_pitch_len() -> float:
	if GameManager != null and GameManager.has_method("get_pitch_length"):
		return float(GameManager.get_pitch_length())
	return MatchRules.PITCH_LENGTH

func _get_pitch_wid() -> float:
	if GameManager != null and GameManager.has_method("get_pitch_width"):
		return float(GameManager.get_pitch_width())
	return MatchRules.PITCH_WIDTH

func get_own_goal_z() -> float:
	var half_len: float = _get_pitch_len() * 0.5
	return -get_attack_dir_z() * half_len

func get_opp_goal_z() -> float:
	var half_len: float = _get_pitch_len() * 0.5
	return get_attack_dir_z() * half_len

func get_formation_anchor(player: Node3D, slot_index: int = 0) -> Vector3:
	var attack_z: float = get_attack_dir_z()
	var ball_z: float = ball_ref.global_position.z if (ball_ref != null and is_instance_valid(ball_ref)) else 0.0
	var ball_x: float = ball_ref.global_position.x if (ball_ref != null and is_instance_valid(ball_ref)) else 0.0
	var half_len: float = _get_pitch_len() * 0.5
	var half_w: float = _get_pitch_wid() * 0.5

	var role: String = str(player.get("role"))
	var target_x: float = 0.0
	var target_z: float = 0.0

	# Lively dynamic roaming offset so off-ball players never freeze statically
	var phase: float = _roam_time * 1.15 + float(slot_index) * 1.7 + float(team) * 2.3
	var roam_x: float = sin(phase) * 2.2
	var roam_z: float = cos(phase * 0.85) * 2.0

	# Push up slightly when our team has possession + apply live team mentality for Blue
	var ball_owner: Variant = ball_ref.get("owner_player") if (ball_ref != null and is_instance_valid(ball_ref)) else null
	var team_attacking: bool = (ball_owner != null and is_instance_valid(ball_owner) and ball_owner.get("team") == team)
	var mentality_shift: float = 0.0
	if team == MatchRules.TEAM_BLUE and GameManager != null and GameManager.has_method("get_mentality_z_shift"):
		mentality_shift = float(GameManager.get_mentality_z_shift()) * attack_z
	var attack_shift: float = attack_z * (3.0 if team_attacking else -1.5) + mentality_shift

	var sub_role: String = str(player.get_meta("sub_role", role)) if player.has_meta("sub_role") else role
	match sub_role:
		"GK":
			target_x = clampf(ball_x * 0.22, -2.0, 2.0)
			target_z = get_own_goal_z() + attack_z * 1.35
		"LB":
			target_x = clampf(-half_w * 0.72 + ball_x * 0.15 + roam_x * 0.5, -half_w + 1.8, half_w - 1.8)
			target_z = clampf(ball_z - attack_z * (half_len * 0.36) + attack_shift + roam_z * 0.5, -half_len + 3.5, half_len - 3.5)
		"RB":
			target_x = clampf(half_w * 0.72 + ball_x * 0.15 + roam_x * 0.5, -half_w + 1.8, half_w - 1.8)
			target_z = clampf(ball_z - attack_z * (half_len * 0.36) + attack_shift + roam_z * 0.5, -half_len + 3.5, half_len - 3.5)
		"LCB":
			target_x = clampf(-half_w * 0.28 + ball_x * 0.2 + roam_x * 0.4, -half_w + 2.2, half_w - 2.2)
			target_z = clampf(ball_z - attack_z * (half_len * 0.44) + attack_shift + roam_z * 0.4, -half_len + 3.5, half_len - 3.5)
		"RCB":
			target_x = clampf(half_w * 0.28 + ball_x * 0.2 + roam_x * 0.4, -half_w + 2.2, half_w - 2.2)
			target_z = clampf(ball_z - attack_z * (half_len * 0.44) + attack_shift + roam_z * 0.4, -half_len + 3.5, half_len - 3.5)
		"CB", "DEF":
			target_x = clampf(ball_x * 0.28 + roam_x * 0.5, -half_w + 2.2, half_w - 2.2)
			target_z = clampf(ball_z - attack_z * (half_len * 0.42) + attack_shift + roam_z * 0.5, -half_len + 3.5, half_len - 3.5)
		"CDM":
			target_x = clampf(ball_x * 0.25 + roam_x * 0.6, -half_w + 2.2, half_w - 2.2)
			target_z = clampf(ball_z - attack_z * (half_len * 0.18) + attack_shift + roam_z * 0.6, -half_len + 3.5, half_len - 3.5)
		"LM", "LCM":
			var wx_l: float = -half_w * (0.64 if sub_role == "LM" else 0.32)
			target_x = clampf(wx_l + ball_x * 0.18 + roam_x * 0.7, -half_w + 2.0, half_w - 2.0)
			target_z = clampf(ball_z + attack_z * (half_len * 0.08) + attack_shift + roam_z * 0.7, -half_len + 3.5, half_len - 3.5)
		"RM", "RCM":
			var wx_r: float = half_w * (0.64 if sub_role == "RM" else 0.32)
			target_x = clampf(wx_r + ball_x * 0.18 + roam_x * 0.7, -half_w + 2.0, half_w - 2.0)
			target_z = clampf(ball_z + attack_z * (half_len * 0.08) + attack_shift + roam_z * 0.7, -half_len + 3.5, half_len - 3.5)
		"LW":
			target_x = clampf(-half_w * 0.72 + roam_x * 0.6, -half_w + 2.0, half_w - 2.0)
			target_z = clampf(ball_z + attack_z * (half_len * 0.34) + attack_shift + roam_z * 0.7, -half_len + 3.0, half_len - 3.0)
		"RW":
			target_x = clampf(half_w * 0.72 + roam_x * 0.6, -half_w + 2.0, half_w - 2.0)
			target_z = clampf(ball_z + attack_z * (half_len * 0.34) + attack_shift + roam_z * 0.7, -half_len + 3.0, half_len - 3.0)
		"ST", "FWD":
			target_x = clampf(ball_x * 0.15 + roam_x * 0.8, -half_w + 2.5, half_w - 2.5)
			target_z = clampf(ball_z + attack_z * (half_len * 0.40) + attack_shift + roam_z * 0.7, -half_len + 3.0, half_len - 3.0)
		_:
			target_x = clampf(ball_x * 0.3 + roam_x, -half_w + 2.2, half_w - 2.2)
			target_z = clampf(ball_z + roam_z, -half_len + 4.0, half_len - 4.0)

	return Vector3(target_x, 0.0, target_z)

func get_best_pass_target(carrier: Node3D) -> Node3D:
	if pass_request_target != null and is_instance_valid(pass_request_target) and pass_request_target != carrier:
		return pass_request_target

	var attack_z: float = get_attack_dir_z()
	var best_mate: Node3D = null
	var best_score: float = -INF

	for mate in teammates:
		if mate == null or not is_instance_valid(mate) or mate == carrier:
			continue
		if mate.get("role") == "GK":
			continue

		var dist: float = carrier.global_position.distance_to(mate.global_position)
		if dist < 2.5 or dist > 26.0:
			continue

		# Prefer forward teammates
		var forward_progress: float = (mate.global_position.z - carrier.global_position.z) * attack_z
		var score: float = forward_progress * 1.5 - absf(dist - 10.0) * 0.3

		# Bonus for human player to make gameplay fun
		if mate.get("is_human") == true:
			score += 3.0

		# Penalize heavily marked teammates
		var min_opp_dist: float = 99.0
		for opp in opponents:
			if opp != null and is_instance_valid(opp):
				var od: float = mate.global_position.distance_to(opp.global_position)
				if od < min_opp_dist:
					min_opp_dist = od
		score += minf(min_opp_dist, 6.0) * 1.2

		if score > best_score:
			best_score = score
			best_mate = mate

	return best_mate
