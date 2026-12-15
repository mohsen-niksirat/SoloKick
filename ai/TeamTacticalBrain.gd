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
	attacking = false
	_transition = 0.0
	cover = null
	support = null
	runner = null

func _physics_process(delta: float) -> void:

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
		var intercept: Vector3 = ball_pos
		if ball_ref.owner_player == null:
			intercept += ball_ref.velocity.limit_length(14.0) * 0.28
		var d_sq: float = p.global_position.distance_squared_to(intercept)
		if ball_ref.intended_receiver == p:
			d_sq *= 0.08
		elif ball_ref.last_kicker == p and ball_ref.pickup_cooldown > 0:
			d_sq += 30.0
		if p == presser_player:
			d_sq *= 0.68
		if p.role == "DEF" and ball_pos.z * get_attack_dir_z() > 0:
			d_sq *= 1.65
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_player = p

	presser_player = best_player
	_assign_unit(ball_pos)
	# In a low block, wait for the carrier to cross the pressing line.
	if mentality < 0 and ball_ref.owner_player != null and not attacking and ball_pos.z * get_attack_dir_z() > _get_pitch_len() * 0.12:
		presser_player = null
		cover = null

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

# Coordinates are normalized to our attacking direction. Each lane has a home
# depth and width, even when the ball is in the opposite penalty area.
const LANES := {
	"LB": Vector2(-0.72,-0.44), "RB": Vector2(0.72,-0.44),
	"LCB": Vector2(-0.25,-0.50), "RCB": Vector2(0.25,-0.50),
	"CB": Vector2(0,-0.50), "CDM": Vector2(0,-0.23),
	"LM": Vector2(-0.62,0), "RM": Vector2(0.62,0),
	"LCM": Vector2(-0.34,0.03), "RCM": Vector2(0.34,0.03),
	"LW": Vector2(-0.74,0.31), "RW": Vector2(0.74,0.31),
	"ST": Vector2(0,0.43)
}
var cover: Node3D
var support: Node3D
var runner: Node3D
var attacking := false
var mentality := 0
var _transition := 0.0


func _assign_unit(ball_pos: Vector3) -> void:
	var carrier: Node3D = ball_ref.owner_player
	if carrier != null:
		attacking = carrier.team == team
		_transition = 0.75
	else:
		_transition -= TACTIC_UPDATE_INTERVAL
		if _transition <= 0:
			attacking = false
	# Online backfills must not inherit a host's offline career strategy.
	var online := NetworkManager.is_online()
	mentality = GameManager.team_mentality - 1 if not online and team == MatchRules.TEAM_BLUE else 0
	if not online and team == MatchRules.TEAM_RED and GameManager.current_half == 2 and GameManager.match_time_left < 60:
		mentality = signi(GameManager.score_blue - GameManager.score_red)
	var old_support := support
	var old_cover := cover
	cover = null
	support = null
	runner = null
	var best := INF
	var best_run := -INF
	var attack := get_attack_dir_z()
	for mate in teammates:
		if mate.is_human or mate.role == "GK" or mate == carrier:
			continue
		var offset: Vector3 = mate.global_position - ball_pos
		var progress := offset.z * attack
		var cost := offset.length()
		if attacking:
			if mate.role == "FWD":
				var run_score := progress - absf(offset.x) * 0.23
				if run_score > best_run:
					runner = mate
					best_run = run_score
			elif mate.role == "MID":
				cost -= 2.0 if mate == old_support else 0.0
				if cost < best:
					best = cost
					support = mate
		elif mate != presser_player and mate.role != "FWD":
			cost += maxf(progress, 0.0) + (0.0 if mate == old_cover else 1.8)
			if cost < best:
				best = cost
				cover = mate


func get_formation_anchor(player: Node3D, _slot_index: int = 0) -> Vector3:
	var attack := get_attack_dir_z()
	var pos := ball_ref.global_position
	var half_l := _get_pitch_len() * 0.5
	var half_w := _get_pitch_wid() * 0.5
	if player.role == "GK":
		return Vector3(clampf(pos.x * 0.22, -2, 2), 0, get_own_goal_z() + attack * 1.35)
	var role := str(player.get_meta("sub_role", player.role))
	var lane: Vector2 = LANES.get(role, Vector2.ZERO)
	var x := -attack * lane.x * half_w * (1.0 if attacking else 0.74) + pos.x * 0.22
	var depth := lane.y * half_l + pos.z * attack * 0.54
	depth += (0.14 if attacking else -0.09) * half_l + mentality * half_l * 0.10
	if attacking and teammates.size() == 5:
		# 1-2-1: one outlet behind the ball, far midfielder goes beyond it.
		var up := pos.z * attack
		var flank := -attack * signf(lane.x)
		if player.role == "DEF":
			x = pos.x * 0.35
			depth = clampf(up - 7.0,-half_l+3.0,1.5)
		elif role == "ST":
			var blind_side := -signf(pos.x) if absf(pos.x)>1.0 else attack
			# Keep the existing lane when already ahead of the ball.
			if absf(player.position.x) > 1.8 and player.position.z * attack > up+2:
				blind_side = signf(player.position.x)
			x = blind_side * (2.7 if up > 5.0 else 3.6)
			depth = clampf(up + 10.5, 6.5, half_l-2.8)
		elif player == support:
			x = clampf(pos.x + flank*5.5,-half_w*0.8,half_w*0.8)
			if absf(x-pos.x) < 3.2:
				x = pos.x * 0.35
			depth = up + (3.8 if up < -3.0 else -2.0)
		else:
			x = flank*half_w*(0.33 if up > 4 else 0.62)
			depth = up + 8.0 + mentality
	elif teammates.size() == 5 and not attacking and role == "ST":
		# Screen the pivot while staying available beyond the first line on a regain.
		depth = clampf(half_l * 0.44 + pos.z * attack * 0.27, 1.0, half_l - 4.0)
		x = clampf(-pos.x * 0.55,-half_w*0.45,half_w*0.45)
	elif not attacking and player == cover:
		x = lerpf(pos.x, 0, 0.36)
		depth = pos.z * attack - clampf(half_l * 0.19, 3.5, 6.0)
	elif attacking and player == support:
		var side := signf(x - pos.x)
		if absf(pos.x) > half_w * 0.65:
			side = -signf(pos.x)
		x = pos.x + (side if side else 1.0) * half_w * 0.36
		depth = pos.z * attack - 3.3
	elif attacking and player == runner:
		depth = maxf(depth, pos.z * attack + half_l * 0.34)
		x *= 0.72
	elif player.role == "DEF":
		if attacking and role in ["LB","RB"] and x * pos.x > 0 and mentality >= 0:
			depth += half_l * 0.24
		else:
			depth = minf(depth, half_l * 0.08)
	elif not attacking and role == "CDM":
		x *= 0.55
	return Vector3(clampf(x, 1.2-half_w, half_w-1.2), 0, attack * clampf(depth, 2.6-half_l, half_l-2.6))


func get_best_pass_target(carrier: Node3D) -> Node3D:
	var best_mate: Node3D
	var best_score := -INF
	for mate in teammates:
		if mate == carrier or mate.role == "GK":
			continue
		var start := carrier.global_position
		var end: Vector3 = mate.global_position + mate.velocity * 0.25
		var dist := start.distance_to(end)
		if dist < 2.3 or dist > 26.0:
			continue
		var space := 6.0
		var lane := 3.0
		for opp in opponents:
			var q: Vector3 = opp.global_position + opp.velocity * 0.14
			space = minf(space, q.distance_to(end))
			lane = minf(lane, q.distance_to(Geometry3D.get_closest_point_to_segment(q, start, end)))
		if lane < 0.78 or space < 1.2:
			continue
		var progress := (end.z - start.z) * get_attack_dir_z()
		var score := progress * (0.65 + mentality * 0.18) + space + lane * 2.4 - absf(dist-9.0)*0.48
		if teammates.size() == 5:
			var near_box := end.z * get_attack_dir_z() > _get_pitch_len()*0.5 - 9.0
			score += maxf(0.0,progress)*0.55
			score += 5.0 if near_box and absf(end.x) < 5.5 else 0.0
			score -= maxf(0.0,dist-11.0)*1.45
			if progress < -2.0 and carrier.role == "FWD":
				score -= 2.5
		if mate == pass_request_target:
			score += 20
		elif mate == runner or mate == support:
			score += 2
		if score > best_score:
			best_score = score
			best_mate = mate
	return best_mate
