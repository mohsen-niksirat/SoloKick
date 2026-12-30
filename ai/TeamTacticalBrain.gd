class_name TeamTacticalBrain
extends Node

var team: int = MatchRules.TEAM_BLUE
var _formation_size := 0
var teammates: Array = []
var opponents: Array = []
var ball_ref: Node3D = null

var presser_player: Node3D = null
var pass_request_target: Node3D = null
var pass_request_timer: float = 0.0
var request_probe := 0.0

var _tactic_timer: float = 0.0

const TACTIC_UPDATE_INTERVAL: float = 0.1

func _ready() -> void:
	if EventBus.has_signal("pass_requested"):
		EventBus.pass_requested.connect(_on_pass_requested)
	if EventBus.has_signal("kickoff_reset"):
		EventBus.kickoff_reset.connect(_on_kickoff_reset)

func setup(p_team: int, p_teammates: Array, p_opponents: Array, p_ball: Node3D) -> void:
	team = p_team
	_formation_size = p_teammates.size()
	teammates = p_teammates
	opponents = p_opponents
	ball_ref = p_ball

func _on_pass_requested(requester: Node) -> void:
	if requester == null or not is_instance_valid(requester):
		return
	if requester.get("team") == team:
		pass_request_target = requester as Node3D
		pass_request_timer = 1.5 if NetworkManager.is_online() else 2.4
		request_probe = 0.48

var wall: Node3D
var passer: Node3D
var third: Node3D
var runs: Dictionary = {}
var combination_left := 0.0
var marker: Node3D
var threat: Node3D


func _clear_runs() -> void:
	wall = null
	passer = null
	third = null
	runs.clear()
	combination_left = 0.0


# Evaluate once at release. A stable destination avoids oscillating between lanes.
func _run_target(actor: Node3D, base: Vector3, flank: float, extra: bool) -> Vector3:
	var attack := get_attack_dir_z()
	var width := _get_pitch_wid()*0.5-1.4
	var depth := _get_pitch_len()*0.5-2.8
	var best := -INF
	var chosen := base
	for option in [Vector2(4.0,5.2),Vector2(2.5,7.0),Vector2(5.8,3.0),Vector2(-3.5,5.5)]:
		var spot := base+Vector3(flank*option.x,0,attack*(option.y+float(extra)))
		spot.x = clampf(spot.x,-width,width)
		spot.z = clampf(spot.z,-depth,depth)
		if spot.distance_squared_to(base)<6.25:
			continue
		if extra and spot.distance_squared_to(runs[passer])<16.0:
			continue
		var room := 5.0
		var lane := 3.0
		for rival in opponents:
			var mark: Vector3 = rival.global_position+rival.velocity.limit_length(6.0)*0.28
			room = minf(room,mark.distance_to(spot))
			lane = minf(lane,mark.distance_to(Geometry3D.get_closest_point_to_segment(mark,base,spot)))
		for mate in teammates:
			if mate!=actor and mate!=wall and mate!=passer:
				room = minf(room,mate.global_position.distance_to(spot))
		var score := room+lane*1.45-actor.global_position.distance_to(spot)*0.38-absf(spot.x)*0.09
		if option.x<0:
			score-=1.3
		if score>best:
			best=score
			chosen=spot
	return chosen


func _track_pass(delta: float) -> void:
	var owner: Node3D = ball_ref.owner_player
	var target: Node3D = ball_ref.intended_receiver
	var kicker: Node3D = ball_ref.last_kicker
	if wall != null:
		combination_left -= delta
		if combination_left <= 0 or (owner != null and owner != wall) or (owner == null and (target != wall or kicker != passer)):
			_clear_runs()
	if owner != null or target == null or kicker == null or wall != null:
		return
	if kicker.team != team or target.team != team or kicker.role in ["DEF","GK"]:
		return
	var origin := kicker.global_position
	var end := target.global_position
	var attack := get_attack_dir_z()
	if origin.distance_to(end) > 11.0 or (end.z-origin.z)*attack < -3.0:
		return
	var adaptive := not NetworkManager.is_online() and _formation_size>=5
	if adaptive and _formation_size==7:
		# Preserve midfield width during build-up and the near-post run on crosses.
		if end.z*attack<0 or (absf(end.x)>4.5 and absf(get_opp_goal_z()-end.z)<15):
			return
	if adaptive and (target.role=="GK" or kicker.get_meta("sub_role","")=="CDM" or end.z*attack < -_get_pitch_len()*0.20):
		return
	passer = kicker
	wall = target
	combination_left = 1.85
	var side := signf(origin.x-end.x) if absf(origin.x-end.x)>0.5 else attack
	runs[passer] = Vector3(end.x+side*4.0,0,end.z+attack*5.2)
	var far := Vector3(end.x-side*5.0,0,end.z+attack*6.5)
	if adaptive:
		runs[passer] = _run_target(passer,end,side,false)
		if end.distance_squared_to(runs[passer])<6.25:
			_clear_runs()
			return
		# Keep an outlet behind the ball on a small pitch.
		if _formation_size==5 and end.z*attack<2.0:
			return
		side = signf(runs[passer].x-end.x)
		far = Vector3(end.x-side*4.5,0,end.z+attack*5.0)
	var cost := 10.0
	for p in teammates:
		if adaptive and (p.get_meta("sub_role","")=="CDM" or p.current_stamina<30):
			continue
		if p == passer or p == wall or p.role in ["GK","DEF"] or p.is_human:
			continue
		if adaptive and _formation_size==7 and (p.global_position.z-end.z)*attack>5.0:
			continue
		var distance: float = p.global_position.distance_to(far)
		if distance < cost:
			third = p
			cost = distance
	if third != null:
		runs[third] = _run_target(third,end,-side,true) if adaptive else far
		if adaptive and runs[third].distance_squared_to(end)<6.25:
			runs.erase(third)
			third=null


var assignments := {}
var recovery_left := 0.0
var back_line := 0.0
var organising := false

func _organise_defence(pos: Vector3) -> void:
	var old := assignments
	assignments = {}
	var attack := get_attack_dir_z()
	var half := _get_pitch_len()*0.5
	var depth := pos.z*attack
	var forward_pass: bool = ball_ref.owner_player==null and ball_ref.intended_receiver!=null and ball_ref.intended_receiver.team!=team
	# A lateral pass in midfield should not pull the whole team back.
	var distance := half+depth
	var breaking := recovery_left>0 and distance<minf(half*0.78,24.0)
	var through: bool = forward_pass and distance<19.0 and ball_ref.velocity.z*attack < -5.0
	organising = not attacking and (breaking or through or distance<10.5)
	if not organising:
		_assign_marker(pos)
		return
	marker=null
	threat=null
	var retreat := clampf(recovery_left/1.6,0,1)
	var lead := minf(0.0,ball_ref.velocity.z*attack)*0.22 if forward_pass else 0.0
	# Keep a common line behind the ball and leave a spare defender.
	back_line = clampf(minf(depth-3.2+lead,depth*0.48-half*0.51)-retreat*1.8,3.1-half,-half*0.22)
	var goal := Vector3(0,0,get_own_goal_z())
	var free_backs := 0
	for mate in teammates:
		if mate.role=="DEF" and mate!=presser_player and mate!=cover and not mate.is_human:
			free_backs+=1
	var tracked: Array = []
	for slot in (2 if _formation_size==11 else 1):
		var best := INF
		var danger: Node3D
		var intercept := Vector3.ZERO
		for rival in opponents:
			if rival==ball_ref.owner_player or rival.role=="GK" or rival in tracked:
				continue
			var predicted: Vector3 = rival.position+rival.velocity.limit_length(7.0)*0.32
			var gap := predicted.distance_to(goal)
			if gap>minf(half*0.75,13.0)+retreat*4.0 or predicted.z*attack>depth+5.0:
				continue
			var risk := gap+absf(predicted.x)*0.32+minf(0,rival.velocity.z*attack)*0.65
			if rival==ball_ref.intended_receiver:
				risk-=4.0
			if old.has(rival):
				risk-=1.3
			if risk<best:
				best=risk
				danger=rival
				intercept=predicted
		if danger==null:
			break
		tracked.append(danger)
		var point := intercept.move_toward(goal,1.05)
		var chosen: Node3D
		best=14.0
		for mate in teammates:
			if mate.is_human or mate.role in ["GK","FWD"] or mate==cover or mate==presser_player or assignments.find_key(mate)!=null:
				continue
			if mate.role=="DEF" and (free_backs<=1 or point.z*attack>back_line+6.0):
				continue
			var cost: float = mate.position.distance_to(point)
			if old.get(danger)==mate:
				cost-=2.0
			if cost<best:
				best=cost
				chosen=mate
		if chosen:
			assignments[danger]=chosen
			if chosen.role=="DEF":
				free_backs-=1
			if not marker:
				marker=chosen
				threat=danger

func _assign_marker(pos: Vector3) -> void:
	var old := marker
	marker = null
	threat = null
	var goal := Vector3(0,0,get_own_goal_z())
	if attacking or pos.distance_to(goal)>16.0:
		return
	var danger := 11.0
	for opp in opponents:
		if opp == ball_ref.owner_player or opp.role == "GK":
			continue
		var d: float = opp.global_position.distance_to(goal)
		if d < danger:
			threat = opp
			danger = d
	if threat == null:
		return
	var best := 14.0
	for mate in teammates:
		if mate == presser_player or mate == cover or mate.is_human or mate.role in ["GK","FWD"]:
			continue
		var cost: float = mate.global_position.distance_to(threat.global_position)
		if mate == old:
			cost -= 1.5
		if cost < best:
			best = cost
			marker = mate


func _on_kickoff_reset() -> void:
	assignments.clear()
	organising=false
	recovery_left=0
	_clear_runs()
	marker = null
	threat = null
	presser_player = null
	outlets.clear()
	pass_request_target = null
	pass_request_timer = 0.0
	attacking = false
	_transition = 0.0
	_support_shift = 0.0
	cover = null
	support = null
	runner = null

func _physics_process(delta: float) -> void:

	if ball_ref != null:
		_track_pass(delta)
	if pass_request_timer > 0.0:
		if not NetworkManager.is_online() and ball_ref:
			var holder: Node3D = ball_ref.owner_player
			if holder == pass_request_target or ball_ref.intended_receiver == pass_request_target:
				pass_request_timer = 0
			elif holder and holder.team == team:
				request_probe = maxf(0,request_probe-delta)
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
	# Reassign a parry to the closest attacker instead of retaining the previous presser.
	var parry := _formation_size >= 7 and not NetworkManager.is_online() and not GameManager.is_boss_duel
	parry = parry and ball_ref.owner_player == null and ball_ref.intended_receiver == null and is_instance_valid(ball_ref.last_kicker)
	parry = parry and ball_ref.last_kicker.role == "GK" and ball_ref.last_kicker.team != team and absf(ball_pos.z-get_opp_goal_z()) < 9.0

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
			d_sq = 0.0 if ball_ref.pass_window > 0.0 else d_sq*0.08
		elif ball_ref.last_kicker == p and ball_ref.pickup_cooldown > 0:
			d_sq += 30.0
		if _formation_size >= 7 and p.current_stamina < 30.0:
			d_sq *= 1.35
		if p == presser_player and not parry:
			d_sq *= 0.68
		if p.role == "DEF" and ball_pos.z * get_attack_dir_z() > 0:
			d_sq *= 1.65
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_player = p

	presser_player = best_player
	_assign_unit(ball_pos)
	if _formation_size>=7 and not NetworkManager.is_online():
		_organise_defence(ball_pos)
	else:
		_assign_marker(ball_pos)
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
var outlets := {}
var support: Node3D
var _support_shift := 0.0
var rival_style := 0
var runner: Node3D
var attacking := false
var mentality := 0
var _transition := 0.0


func _assign_unit(ball_pos: Vector3) -> void:
	var carrier: Node3D = ball_ref.owner_player
	if _formation_size>=7 and not NetworkManager.is_online():
		recovery_left=maxf(0,recovery_left-TACTIC_UPDATE_INTERVAL)
		if carrier!=null:
			if carrier.team==team:
				recovery_left=0
			elif attacking:
				recovery_left=1.6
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
	if not online and team == MatchRules.TEAM_RED:
		mentality = rival_style
	var late_window := minf(180.0,GameManager.half_seconds()*0.5)
	if not online and GameManager.current_half == 2 and GameManager.match_time_left < late_window and GameManager.score_blue != GameManager.score_red:
		# Both AI squads adapt late. Keep the human coach's chosen approach.
		if team == MatchRules.TEAM_RED or not teammates.any(func(p): return p.is_human):
			var deficit := GameManager.score_blue - GameManager.score_red
			mentality = signi(deficit if team==MatchRules.TEAM_RED else -deficit)
	var last_runner := runner
	var old_support := support
	var old_cover := cover
	cover = null
	support = null
	runner = null
	var best := INF
	var best_run := -INF
	var large_offline := _formation_size >= 7 and not online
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
				if large_offline and mate.get_meta("sub_role","") == "ST":
					run_score += 4.0
				if _formation_size >= 7:
					run_score -= maxf(0.0, progress - 13.0) * 1.6
					run_score -= maxf(0.0, 35.0 - mate.current_stamina) * 0.12
				if large_offline and _formation_size>=7:
					# Prefer an unmarked winger over a tightly tracked striker.
					var clearance := 4.0
					for rival in opponents:
						clearance=minf(clearance,mate.global_position.distance_to(rival.global_position))
					run_score+=1.25*clearance+(0.8 if mate==last_runner else 0.0)
				if run_score > best_run:
					runner = mate
					best_run = run_score
			elif mate.role == "MID":
				# Leave the holding midfielder behind advanced attacks as a counter screen.
				if large_offline and mate.get_meta("sub_role","") == "CDM" and ball_pos.z*attack > _get_pitch_len()/6.0:
					continue
				cost -= 2.0 if mate == old_support else 0.0
				if cost < best:
					best = cost
					support = mate
		elif mate != presser_player and mate.role != "FWD":
			cost += maxf(progress, 0.0) + (0.0 if mate == old_cover else 1.8)
			if cost < best:
				best = cost
				cover = mate


	_plan_outlets(carrier,ball_pos)
	if not online and attacking and runner and absf(ball_pos.x)<=4.0:
		_choose_channel(ball_pos,attack)
	else:
		_free_side=0.0
	var previous_shift := _support_shift if support == old_support else 0.0
	_support_shift = 0.0
	# In 11s keep the CPU build-up intact while offering the user a clear return.
	if not large_offline or not attacking or not carrier or (_formation_size == 11 and not carrier.is_human):
		return
	if support and not outlets.has(support) and not support.get_meta("instruction",0):
		_support_shift = _find_support_shift(ball_pos, get_formation_anchor(support), previous_shift)


# Search once per tactical update. Stay on the same flank and keep a return angle.
var _free_side := 0.0

func _choose_channel(origin:Vector3, attack:float) -> void:
	# Score both through-ball routes once per tactical update. Retain close calls.
	var best := -INF
	var choice := 0.0
	var depth := minf(origin.z*attack+8.0,_get_pitch_len()*0.5-3.5)
	var span := 2.5 if _formation_size==5 else (3.0 if _formation_size==7 else 4.2)
	for side:float in [-attack,attack]:
		var end := Vector3(side*span,0,attack*depth)
		var space := 5.0
		var lane := 3.0
		for rival in opponents:
			var ahead:Vector3=rival.global_position+rival.velocity*0.2
			space=minf(space,ahead.distance_to(end))
			lane=minf(lane,ahead.distance_to(Geometry3D.get_closest_point_to_segment(ahead,origin,end)))
		var score := space+lane*1.4-0.25*absf(runner.global_position.x-end.x)
		if side==_free_side:
			score+=1.3
		if score>best:
			best=score
			choice=side
	_free_side=choice

func _find_support_shift(origin: Vector3, anchor: Vector3, previous: float) -> float:
	origin.y = 0
	anchor.y = 0
	if _pivot_lane_open(origin,anchor):
		return 0.0
	var attack := get_attack_dir_z()
	var best := -INF
	var shift := 0.0
	for offset in [-3.0, 2.0, -5.0]:
		var target := anchor + Vector3(0,0,attack*offset)
		if absf(target.z) > _get_pitch_len()*0.5-2 or not _pivot_lane_open(origin,target):
			continue
		var gap := 4.0
		for mate in teammates:
			if mate != support:
				gap = minf(gap,target.distance_to(mate.global_position))
		if gap < 2.2:
			continue
		var score := gap - 0.35*absf(offset) + (0.8 if offset == previous else 0.0)
		if score > best:
			best = score
			shift = offset
	return shift


# Only the two closest available midfielders move out of shape under a double press.
func _plan_outlets(carrier: Node3D, origin: Vector3) -> void:
	var previous := outlets
	outlets = {}
	if not attacking or not carrier or not carrier.is_human or NetworkManager.is_online():
		return
	var threats := 0
	for opponent in opponents:
		if opponent.global_position.distance_squared_to(origin) < 12.25:
			threats += 1
	if threats < 2:
		return
	var width := _get_pitch_wid()*0.5-1.4
	var length := _get_pitch_len()*0.5-2.7
	var attack := get_attack_dir_z()
	var reach := 4.8 if _formation_size==7 else (4.0 if _formation_size==5 else 6.2)
	var options: Array[Vector3] = []
	for side in [-1.0,1.0]:
		for depth in [-0.65,0.35,-1.05]:
			var point := origin + Vector3(side*reach,0,depth*reach*attack)
			point.y = 0
			if absf(point.x)<=width and absf(point.z)<=length:
				options.append(point)
	for slot in (2 if _formation_size==7 else 1):
		var best := -INF
		var helper: Node3D
		var target := Vector3.ZERO
		for mate in teammates:
			if mate == carrier or mate.role != "MID" or mate.is_human or outlets.has(mate):
				continue
			for point in options:
				var travel: float = mate.global_position.distance_to(point)
				if travel > 11.0:
					continue
				var separation := 1.0
				if slot > 0:
					var first: Vector3 = outlets.values()[0]
					separation = 1.0-origin.direction_to(first).dot(origin.direction_to(point))
					if separation < 0.65:
						continue
				var space := 4.0
				var lane := 2.0
				for opp in opponents:
					var q: Vector3 = opp.global_position+opp.velocity*0.2
					space = minf(space,q.distance_to(point))
					lane = minf(lane,q.distance_to(Geometry3D.get_closest_point_to_segment(q,origin,point)))
				if space < 1.1:
					continue
				var score := lane*3 + space + separation - travel*0.46
				if previous.has(mate) and point.distance_to(previous[mate]) < 2:
					score += 1.3
				if score > best:
					best = score
					helper = mate
					target = point
		if not helper:
			break
		outlets[helper] = target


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
	if attacking and _formation_size == 5:
		# 1-2-1: one outlet behind the ball, far midfielder goes beyond it.
		var up := pos.z * attack
		var flank := -attack * signf(lane.x)
		if player.role == "DEF":
			x = pos.x * 0.35
			depth = clampf(up - 7.0,-half_l+3.0,1.5)
			if not NetworkManager.is_online():
				# Keep the sole defender behind a turnover at halfway.
				depth = minf(depth,-half_l*0.18)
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
	elif _formation_size == 5 and not attacking and role == "ST":
		# Screen the pivot while staying available beyond the first line on a regain.
		depth = clampf(half_l * 0.44 + pos.z * attack * 0.27, 1.0, half_l - 4.0)
		x = clampf(-pos.x * 0.55,-half_w*0.45,half_w*0.45)
	elif not attacking and player == cover:
		x = lerpf(pos.x, 0, 0.36)
		depth = pos.z * attack - clampf(half_l * 0.19, 3.5, 6.0)
		if _formation_size==5 and not NetworkManager.is_online():
			# Screen the shooting lane behind the presser, including on cutbacks.
			var to_goal := maxf(0.1,half_l+pos.z*attack)
			var drop := clampf(to_goal*0.42,1.25,4.6)
			depth = pos.z*attack-drop
			x = pos.x*clampf(1.0-drop/to_goal,0.20,0.72)
	elif attacking and player == support:
		var side := signf(x - pos.x)
		if absf(pos.x) > half_w * 0.65:
			side = -signf(pos.x)
		x = pos.x + (side if side else attack) * half_w * 0.36
		depth = pos.z * attack - 3.3
		if _formation_size >= 7:
			# Keep the pivot within a short return pass on a wide pitch.
			x = pos.x + (side if side else attack) * clampf(half_w * 0.37, 5.0, 7.5)
			depth = pos.z * attack - (4.0 if _formation_size == 11 else 2.5) + _support_shift
	elif attacking and player == runner:
		depth = maxf(depth, pos.z * attack + half_l * 0.34)
		x *= 0.72
		# Meet wide attacks inside the far post, leaving room for a cutback.
		if _formation_size >= 7 and pos.z * attack > half_l - 14.0 and absf(pos.x) > 4.0:
			x = -signf(pos.x) * 1.8
			if not NetworkManager.is_online() and not GameManager.is_boss_duel:
				# Stay inside the posts but separate from a keeper guarding the near side.
				x = -signf(pos.x) * lerpf(1.8, 2.65, smoothstep(4.0, 9.0, absf(pos.x)))
			depth = clampf(pos.z * attack + 2.0, half_l - 8.5, half_l - 4.0)
	elif attacking and _formation_size >= 7 and player.role == "MID":
		var upfield := pos.z * attack
		if _formation_size == 7:
			# The free midfielder runs beyond the pivot into the opposite channel.
			x = (-signf(pos.x) if absf(pos.x)>2.0 else -attack*signf(lane.x))*half_w*0.48
			depth = maxf(depth, upfield + 5.0)
		elif role != "CDM":
			x = -attack * signf(lane.x) * half_w * 0.39 + pos.x * 0.17
			depth = maxf(depth, upfield + (4.0 if pos.x*x < 0 else 1.5))
	elif player.role == "DEF":
		if attacking and role in ["LB","RB"] and x * pos.x > 0 and mentality >= 0:
			depth += half_l * 0.24
		else:
			depth = minf(depth, half_l * 0.08)
	elif not attacking and role == "CDM":
		x *= 0.55
	# Coordinate the near post, far post and edge of the box in attack-relative space.
	if attacking and _formation_size >= 7 and not NetworkManager.is_online():
		var up := pos.z*attack
		var gap := half_l-up
		var wide := absf(pos.x)>4.5
		var flank := signf(pos.x) if wide else attack
		if gap < 19.0 and wide:
			if role == "ST":
				x = flank*1.65
				depth = half_l-clampf(gap-3.5,4.5,10.5)
			elif role in ["LW","RW"] and lane.x*attack*flank > 0:
				x = -flank*3.2
				depth = half_l-clampf(gap-2.0,5.2,11.5)
			elif player.role=="MID" and player!=support and role!="CDM":
				x = -flank*(2.8 if _formation_size==7 else 1.2)
				depth = half_l-clampf(gap+0.7,9.5,15.0)
		elif gap >= 19.0 and role=="ST":
			# Stay within a progressive pass instead of drifting behind the back line.
			x = -flank*(3.2 if _formation_size==7 else 4.0)
			depth = minf(half_l-6,up+minf(16.0,half_l*0.40))
		if role == "CDM" and player!=support:
			depth = minf(up-6.0,half_l*0.28)
			x = pos.x*0.32
	if attacking and player.has_meta("instruction"):
		match int(player.get_meta("instruction")):
			1:
				depth = minf(depth, lane.y*half_l)
			2:
				depth = maxf(depth+3.0,pos.z*attack+3.5)
			3:
				x = (-attack*signf(lane.x) if lane.x!=0 else (-signf(pos.x) if pos.x!=0 else attack))*half_w*0.82
	if _formation_size==5 and attacking and player==runner and _free_side!=0 and not player.get_meta("instruction",0) and pos.z*attack<half_l-8.0:
		x=lerpf(x,_free_side*2.5,0.55)
	if _formation_size >= 7 and attacking and player == runner and absf(pos.x) <= 4 and (NetworkManager.is_online() or not player.get_meta("instruction",0)):
		var channel := -attack if absf(pos.x)<0.5 else -signf(pos.x)
		if _free_side!=0 and not NetworkManager.is_online():
			channel=_free_side
		x = channel * (3.0 if _formation_size==7 else 4.2)
		depth = clampf(depth, pos.z*attack+4.0, pos.z*attack+12.0)
		if _free_side != 0 and not NetworkManager.is_online() and not GameManager.is_boss_duel and pos.z*attack < half_l-14.0:
			# Bend around the nearest marker when the inside channel is covered.
			for rival in opponents:
				if absf(rival.position.x-x) < 2.1 and absf(rival.position.z*attack-depth) < 3.0:
					x += channel * (2.2 if _formation_size == 7 else 3.1)
					break
	if _formation_size >= 7 and not attacking and player.role == "DEF" and player != cover:
		# Slide together and guard the space behind the press.
		x = -attack*lane.x*half_w*0.68 + pos.x*0.28
		depth = minf(depth,pos.z*attack-2.5)
	if player.has_meta("restart_target"):
		return player.get_meta("restart_target")
	if attacking and outlets.has(player) and ball_ref.owner_player != null and ball_ref.owner_player.is_human:
		return outlets[player]
	if runs.has(player) and (ball_ref.owner_player == wall or ball_ref.intended_receiver == wall):
		x = runs[player].x
		depth = runs[player].z * attack
	elif organising and not attacking:
		var mark: Node3D = assignments.find_key(player)
		if mark:
			var projected: Vector3 = mark.position+mark.velocity.limit_length(7.0)*0.26
			var screen := projected.move_toward(Vector3(0,0,get_own_goal_z()),1.05)
			x=screen.x
			depth=screen.z*attack
		elif player==cover:
			var retreat := clampf(recovery_left/1.6,0,1)
			depth=lerpf(depth,minf(depth,back_line+5.5),retreat*0.55)
			x=pos.x*0.55
		elif player.role=="DEF":
			depth=lerpf(depth,back_line+minf(1.25,absf(lane.x)*1.6),0.45+0.35*clampf(recovery_left/1.6,0,1))
			x=-attack*lane.x*half_w*0.64+pos.x*0.23
		elif role=="CDM":
			depth=lerpf(depth,minf(depth,back_line+6.0),0.45)
			x=clampf(x,-half_w*0.52,half_w*0.52)
	elif player == marker and threat != null and not attacking:
		var point := threat.global_position.move_toward(Vector3(0,0,get_own_goal_z()),1.15)
		x = point.x
		depth = point.z * attack
	return Vector3(clampf(x, 1.2-half_w, half_w-1.2), 0, attack * clampf(depth, 2.6-half_l, half_l-2.6))


func combination_score(carrier: Node3D, mate: Node3D) -> float:
	var start := carrier.global_position
	var end := mate.global_position
	var gain := (end.z-start.z)*get_attack_dir_z()
	if carrier == wall and runs.has(mate) and gain > 1.2 and start.distance_to(end)<12:
		if _formation_size>=5 and not NetworkManager.is_online():
			if not _pivot_lane_open(start,end):
				return 0.0
			return 9.0 if mate==passer else 8.0
		return 7.0 if mate == passer else 5.0
	if absf(start.z-get_opp_goal_z())<7 and absf(start.x)>4 and absf(end.x)<3.8 and gain > -4.5:
		return 10.0
	if absf(start.x)>_get_pitch_wid()*0.25 and start.x*end.x<0 and absf(end.x)>_get_pitch_wid()*0.18 and gain > -1:
		var pressure := false
		for opp in opponents:
			if opp.global_position.distance_to(end)<3.5:
				return 0.0
			if opp.global_position.distance_to(start)<3:
				pressure = true
		if pressure:
			return 6.0
	return 0.0


func _pivot_lane_open(start: Vector3, end: Vector3) -> bool:
	# Compare travel times along the ground pass, including rolling resistance.
	start.y = 0
	end.y = 0
	var route := end-start
	var length := route.length()
	if length < 1.5:
		return false
	var axis := route/length
	var pace := clampf(5.0+length*0.97,7.0,35.0)
	for opponent in opponents:
		if opponent.role == "GK":
			continue
		var rel: Vector3 = (opponent.global_position-start).slide(Vector3.UP)
		var along := rel.dot(axis)
		if along < 0.4 or along > length+2.5:
			continue
		var travel := clampf(along,0.0,length)
		var arrival := -log(maxf(0.05,1.0-0.91*travel/pace))/0.91
		var drift: Vector3 = opponent.velocity.slide(Vector3.UP)*minf(arrival,0.20)
		var reach: float = 0.60+maxf(0.0,arrival-0.24)*opponent.stats.get_max_speed()*0.70
		if (rel+drift).distance_to(axis*travel) < reach:
			return false
	return true


func get_best_pass_target(carrier: Node3D) -> Node3D:
	var best_mate: Node3D
	var best_score := -INF
	for mate in teammates:
		if mate == carrier or mate.role == "GK":
			continue
		var start := carrier.global_position
		var pivot: bool = mate.get_meta("sub_role","")=="CDM" and not NetworkManager.is_online()
		if pivot and ball_ref and ball_ref.owner_player==carrier:
			start = ball_ref.global_position.slide(Vector3.UP)
		# Evaluate exactly the same lead used by PlayerController.pass_route.
		var travel := clampf(start.distance_to(mate.global_position)/15.0,0.22,1.05)
		var end: Vector3 = mate.global_position + (mate.velocity*travel*0.65).limit_length(3.0)
		var dist := start.distance_to(end)
		var called: bool = mate == pass_request_target and not NetworkManager.is_online()
		if dist < (1.55 if called else 2.3) or dist > (30.0 if called else 26.0):
			continue
		if pivot and not _pivot_lane_open(start,end):
			continue
		var space := 6.0
		var lane := 3.0
		for opp in opponents:
			var along := clampf((opp.global_position-start).dot(end-start)/(dist*dist),0,1)
			var q: Vector3 = opp.global_position + opp.velocity * minf(0.45,along*travel)
			space = minf(space, q.distance_to(end))
			lane = minf(lane, q.distance_to(Geometry3D.get_closest_point_to_segment(q, start, end)))
		if called:
			# Accept a closely marked receiver, but never pass through a defender.
			if lane >= 0.68 + clampf((dist-8)*0.035,0,0.58) and space >= 0.92:
				return mate
			continue
		if lane < 0.78+clampf((dist-8)*0.035,0,0.48) or space < 1.2:
			continue
		var progress := (end.z - start.z) * get_attack_dir_z()
		var score := minf(progress,14.0) * (0.65 + mentality * 0.18) + space + lane * 2.4 - absf(dist-9.0)*0.48
		if _formation_size == 5:
			var near_box := end.z * get_attack_dir_z() > _get_pitch_len()*0.5 - 9.0
			score += maxf(0.0,progress)*0.55
			score += 5.0 if near_box and absf(end.x) < 5.5 else 0.0
			score -= maxf(0.0,dist-11.0)*1.45
			if progress < -2.0 and carrier.role == "FWD":
				score -= 2.5
		if _formation_size >= 7:
			var goal_gap := _get_pitch_len()*0.5-end.z*get_attack_dir_z()
			if not NetworkManager.is_online():
				if _formation_size == 7 and mate.role == "MID" and dist > 6.0 and not _pivot_lane_open(start,end):
					score -= 4.0
				# Reward a central finish from wide play only after checking the passing lane.
				var central := absf(end.x)<4.5 and goal_gap>2.0 and goal_gap<13.0
				if central and absf(start.x)>5 and progress > -4 and dist < 15:
					score += 6.5
				# Prefer a free receiver facing goal over a longer pass into traffic.
				if central and goal_gap < 10.5 and progress > -3.5 and lane > 1.35 and space > 2.2 and dist < 16.0:
					score += 4.0 if absf(start.x) > 4.0 else 2.0
				if progress>3 and progress<16 and lane>1.1 and space>1.8:
					score += 2.2
				score -= maxf(0.0,dist-16.0)*0.65
			if progress > 1.5 and goal_gap < 14 and absf(end.x)<7:
				score += 3.5
			if mate == runner and progress > 3 and lane > 1.45 and space > 2.4:
				score += 2.5
			if not NetworkManager.is_online() and not GameManager.is_boss_duel and goal_gap > 9.0 and progress > 2.0 and lane > 1.6 and space > 2.6:
				if mate == runner and mate.velocity.z * get_attack_dir_z() > 1.0:
					score += 2.4
				elif start.x * end.x < -12.0 and dist < 19.0 and mate.role != "DEF":
					score += 1.8
			if mate.current_stamina < 20:
				score -= 1.5
		if not NetworkManager.is_online():
			# Reward a safer exit when under pressure, especially while protecting a lead.
			var relief := space>2.7 and lane>1.25 and dist<12 and progress> -4.0
			if relief and mentality<0:
				score+=2.0
			if mate==runner and progress>2 and lane>1.4 and space>2:
				score+=2.5 if mentality>0 else 1.0
			if progress>5 and space<1.7 and lane<1.3:
				score-=3.0
		score += combination_score(carrier, mate)
		if mate == pass_request_target:
			score += 20
		elif mate == runner or mate == support:
			score += 2
		if score > best_score:
			best_score = score
			best_mate = mate
	return best_mate
