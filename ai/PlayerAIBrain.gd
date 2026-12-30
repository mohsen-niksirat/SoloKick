class_name PlayerAIBrain
extends Node

var player_ref: Node3D = null
var ball_ref: Node3D = null
var tactical_brain: TeamTacticalBrain = null
var slot_index: int = 0

var _decision_timer: float = 0.0
var _commit_timer: float = 0.0
var _had_ball_last_tick: bool = false
const DECISION_INTERVAL: float = 0.1
const COMMIT_DURATION: float = 0.4
const ARRIVAL_DEADZONE_SQ: float = 0.64 # 0.8m arrival deadzone to prevent jitter/oscillation

var _desired_target: Vector3 = Vector3.ZERO
var _move_mode: String = "FORMATION" # "PRESS", "FORMATION", "DRIBBLE", "GK_INTERCEPT"
var _smoothed_move_dir: Vector2 = Vector2.ZERO
var _want_sprint: bool = false
var _want_through := false
var _want_pass: bool = false
var _want_shoot: bool = false
var _want_tackle: bool = false
var _aim_dir: Vector3 = Vector3.FORWARD
var _carry_lane := 0.0
var _control_time := 0.0
var _seen_strike := -1

var _cmd: PlayerCommand = null

func setup(p_player: Node3D, p_ball: Node3D, p_brain: TeamTacticalBrain, p_slot: int = 0) -> void:
	player_ref = p_player
	ball_ref = p_ball
	tactical_brain = p_brain
	slot_index = p_slot
	# Stagger 10 Hz AI updates across bots so they don't all spike on the same frame
	_decision_timer = fmod(float(p_slot % maxi(1,p_brain.teammates.size())) * 0.019, DECISION_INTERVAL)
	_cmd = PlayerCommand.new()

func reset_steering() -> void:
	_smoothed_move_dir = Vector2.ZERO
	_move_mode = "FORMATION"
	_commit_timer = 0.0
	_had_ball_last_tick = false
	_decision_timer = fmod(float(slot_index % maxi(1,tactical_brain.teammates.size())) * 0.019, DECISION_INTERVAL)
	_desired_target = tactical_brain.get_formation_anchor(player_ref, slot_index)


func compute_command(delta: float) -> PlayerCommand:
	if _cmd == null:
		_cmd = PlayerCommand.new()

	# Reset one-shot actions
	_cmd.move_dir = Vector2.ZERO
	_cmd.sprint = false
	_cmd.kick_pass = false
	_cmd.through_pass = false
	_cmd.kick_shoot = false
	_cmd.tackle = false
	_cmd.call_pass = false
	_cmd.aim_dir = _aim_dir

	if player_ref == null or not is_instance_valid(player_ref) or ball_ref == null or not is_instance_valid(ball_ref) or tactical_brain == null:
		return _cmd

	# 10 Hz tactical decision update with 0.4s commitment hysteresis
	if _commit_timer > 0.0:
		_commit_timer -= delta
	_decision_timer -= delta
	var carrier: Node3D = ball_ref.get("owner_player")
	var has_ball_now: bool = carrier == player_ref
	_control_time = _control_time + delta if has_ball_now else 0.0
	# A scheduled keeper update just after contact must not bypass reaction time.
	if player_ref.role == "GK" and _seen_strike != ball_ref.strike_id:
		_seen_strike = ball_ref.strike_id
		if carrier == null and ball_ref.velocity.z * tactical_brain.get_attack_dir_z() < -12.0:
			_decision_timer = GameManager.get_gk_reaction_delay()
			if GameManager.team_size == 5 and not NetworkManager.is_online():
				# Stay set for short-range shots without reading the kick instantly.
				var distance := absf(ball_ref.global_position.z-tactical_brain.get_own_goal_z())
				_decision_timer *= lerpf(0.68,1.0,smoothstep(6.0,13.0,distance))
			# Keep shuffling toward the pre-shot angle until the read completes.
			_move_mode = "GK_HOLD"
			_want_tackle = false
			_want_sprint = false
	if _decision_timer <= 0.0 or has_ball_now != _had_ball_last_tick:
		var is_gk: bool = (player_ref.get("role") == "GK")
		if is_gk:
			_decision_timer = 0.05 # Track continuously after the initial reaction.
		else:
			_decision_timer = DECISION_INTERVAL
		var state_changed: bool = (has_ball_now != _had_ball_last_tick)
		var pass_req_active: bool = (has_ball_now and tactical_brain.pass_request_target != null)
		var urgent_pressure: bool = has_ball_now and _is_opponent_close(2.2)
		_had_ball_last_tick = has_ball_now
		var can_press: bool = carrier == null or (carrier.get("team") != tactical_brain.team and not carrier.get("is_gk_holding"))
		var should_press: bool = can_press and tactical_brain.is_presser(player_ref)
		var press_changed: bool = (_move_mode == "PRESS") != should_press
		if is_gk or press_changed or _commit_timer <= 0.0 or state_changed or pass_req_active or urgent_pressure:
			_make_decision()
			_commit_timer = 0.0 if is_gk else (0.15 if has_ball_now else COMMIT_DURATION)
		elif _move_mode == "FORMATION":
			# Refresh formation at tactical frequency, steer every physics frame.
			_desired_target = tactical_brain.get_formation_anchor(player_ref, slot_index)

	# 60 Hz live target tracking so bots never stutter when chasing a moving human player
	match _move_mode:
		"PRESS":
			var gap := player_ref.global_position.distance_to(ball_ref.global_position)
			var lead := clampf((gap-0.65)*0.055,0.0,0.37)
			_desired_target = ball_ref.global_position + ball_ref.velocity.limit_length(12.0)*lead
		"DRIBBLE":
			var goal := Vector3(0,0,tactical_brain.get_opp_goal_z())
			_desired_target = player_ref.global_position.move_toward(goal, 5.0)
			_desired_target.x += _carry_lane
		"GK_HOLD":
			pass # Keep exact intercept/hold position set by _decide_gk

	# 60 Hz smooth steering toward _desired_target (tighter 0.095m deadzone for GK, 0.8m for outfield)
	var to_target: Vector3 = _desired_target - player_ref.global_position
	to_target.y = 0.0
	var dist_sq: float = to_target.length_squared()
	var deadzone_sq: float = 0.009 if player_ref.role == "GK" else ARRIVAL_DEADZONE_SQ
	if _move_mode == "PRESS":
		deadzone_sq = 0.025
	var target_move_dir: Vector2 = Vector2.ZERO
	if dist_sq > deadzone_sq:
		var dir_norm: Vector3 = to_target.normalized()
		target_move_dir = Vector2(dir_norm.x, dir_norm.z) * clampf(sqrt(dist_sq) * (1.8 if _move_mode == "PRESS" else 0.65), 0.25, 1.0)
	else:
		_want_sprint = false

	# Scale the target once, not the previous frame's accumulated steering.
	if _move_mode == "GK_HOLD":
		target_move_dir = Vector2(to_target.x,to_target.z).limit_length(0.98 if _want_sprint else 0.78) if dist_sq>deadzone_sq else Vector2.ZERO
	elif _move_mode == "PRESS" and carrier == null and dist_sq < 2.25:
		target_move_dir *= 0.64
	elif _move_mode == "OPEN_PASS":
		target_move_dir *= 0.66
	elif _move_mode == "DRIBBLE" and has_ball_now:
		if _want_pass or _want_shoot or player_ref.is_winding_up():
			# Keep the planted foot stable while redirecting a pass on first touch.
			target_move_dir = Vector2.ZERO
			_smoothed_move_dir = Vector2.ZERO
		elif _control_time < 0.10:
			target_move_dir *= 0.62
	if _move_mode=="PRESS" and carrier!=null and player_ref.role!="GK" and not NetworkManager.is_online():
		# Brake on approach, even between decisions. Keep tackles available.
		var separation:=player_ref.global_position.distance_to(ball_ref.global_position)
		target_move_dir*=lerpf(0.68,1.0,smoothstep(1.0,3.8,separation))
		# Ease off the first touch without granting immunity or delaying a loose-ball chase.
		if carrier.is_human and carrier.first_touch_left>0:
			target_move_dir*=lerpf(1.0,0.52,smoothstep(0.0,0.32,carrier.first_touch_left))
			_want_sprint=false
		if separation<(3.3 if tactical_brain.mentality>0 else 4.3):
			_want_sprint=false
	_smoothed_move_dir = _smoothed_move_dir.lerp(target_move_dir, 1.0 - exp((-19.0 if player_ref.role=="GK" else -10.0) * delta))
	if target_move_dir == Vector2.ZERO and _smoothed_move_dir.length_squared() < 0.005:
		_smoothed_move_dir = Vector2.ZERO
	_cmd.move_dir = _smoothed_move_dir

	_cmd.sprint = _want_sprint
	_cmd.kick_pass = _want_pass
	_cmd.through_pass = _want_pass and _want_through
	_cmd.kick_shoot = _want_shoot
	_cmd.shoot_power = 1.26 if _want_shoot else 1.0
	if _want_shoot and GameManager.team_size>=7 and not NetworkManager.is_online() and not GameManager.is_penalty_shootout and player_ref.role!="GK":
		var depth:=absf(player_ref.position.z-tactical_brain.get_opp_goal_z())
		if depth>7.0 and not _is_opponent_close(2.0):
			_cmd.shoot_power=1.34
	_cmd.tackle = _want_tackle
	_cmd.aim_dir = _aim_dir

	# 60 Hz immediate tackle trigger when pressing an opposing ball-carrier within 1.6m
	# (prevents human players from cheesing by standing still in a corner)
	if _move_mode == "PRESS" and not _cmd.tackle:
		var b_own: Variant = ball_ref.get("owner_player")
		if b_own != null and is_instance_valid(b_own) and b_own.get("team") != tactical_brain.team:
			if b_own.get("is_gk_holding") != true and player_ref.global_position.distance_to(ball_ref.global_position) < 1.6:
				_cmd.tackle = true
				var to_c: Vector3 = ball_ref.global_position - player_ref.global_position
				to_c.y = 0.0
				if to_c.length_squared() > 0.001:
					_cmd.aim_dir = to_c.normalized()

	# Give the local receiver time to turn on compact pitches.
	if carrier and carrier.get("is_human") and carrier.get("team") != tactical_brain.team and GameManager.team_size < 11 and not NetworkManager.is_online():
		var small := GameManager.team_size <= 5
		var gap := player_ref.global_position.distance_to(carrier.global_position)
		if _move_mode == "PRESS" and gap < (5.5 if small else 4.5):
			_cmd.sprint = false
			if ball_ref.steal_immunity > 0.35:
				_cmd.move_dir *= smoothstep(0.95,2.2,gap)
			_cmd.move_dir *= lerpf(0.62 if small else 0.77,1.0,smoothstep(1.2,5.5,gap))
		if ball_ref.steal_immunity > 0 or player_ref.global_position.distance_to(ball_ref.global_position) > (1.08 if small else 1.22):
			_cmd.tackle = false

	# Clear one-shot triggers after emitting
	_want_pass = false
	_want_through = false
	_want_shoot = false
	_want_tackle = false

	return _cmd

func _make_decision() -> void:
	_want_sprint = false
	_want_pass = false
	_want_through = false
	_want_shoot = false
	_want_tackle = false

	var role: String = str(player_ref.get("role"))
	var ball_owner: Variant = ball_ref.get("owner_player")
	var has_ball: bool = (ball_owner == player_ref)
	var ball_pos: Vector3 = ball_ref.global_position
	var my_pos: Vector3 = player_ref.global_position

	if role == "GK":
		_decide_gk(has_ball, ball_pos, my_pos)
		return

	if has_ball:
		_decide_with_ball(my_pos)
		return

	# Defending or chasing loose ball
	var team_has_ball: bool = (ball_owner != null and is_instance_valid(ball_owner) and ball_owner.get("team") == tactical_brain.team)
	var opp_gk_holding: bool = (not team_has_ball and ball_owner != null and is_instance_valid(ball_owner) and ball_owner.get("is_gk_holding") == true)

	if opp_gk_holding:
		# Back off respectfully to defensive/midfield formation when opponent GK holds the ball in hands
		_move_mode = "FORMATION"
		_desired_target = tactical_brain.get_formation_anchor(player_ref, slot_index)
		_want_sprint = false
		return

	if not team_has_ball and tactical_brain.is_presser(player_ref):
		_move_mode = "PRESS"
		_desired_target = ball_pos
		var dist_to_ball: float = my_pos.distance_to(ball_pos)
		var stamina_val: Variant = player_ref.get("current_stamina")
		var has_stamina: bool = (stamina_val == null) or (float(stamina_val) > 25.0)
		var chasing_carrier: bool = ball_owner != null and dist_to_ball > (1.2 if tactical_brain.mentality > 0 else 2.0)
		var chasing_loose: bool = (ball_owner == null and dist_to_ball > 5.0)
		_want_sprint = has_stamina and (chasing_carrier or chasing_loose)

		# Approach loose balls under control. A blind kick here used to override
		# the pass or shot selected on the first frame of possession.
		if ball_owner != null and is_instance_valid(ball_owner) and dist_to_ball < 1.8:
			if not NetworkManager.is_online() and ball_owner.is_human and ball_owner.first_touch_left>0.08:
				return
			_want_tackle = true
			var to_ball: Vector3 = ball_pos - my_pos
			to_ball.y = 0.0
			if to_ball.length_squared() > 0.001:
				_aim_dir = to_ball.normalized()
	else:
		# Hold dynamic formation anchor relative to ball Z (calm jog, no sprinting)
		_move_mode = "FORMATION"
		_desired_target = tactical_brain.get_formation_anchor(player_ref, slot_index)
		var advancing := (_desired_target.z-my_pos.z)*tactical_brain.get_attack_dir_z()
		_want_sprint = tactical_brain.attacking and player_ref.role != "DEF" and advancing > 4.0 and player_ref.current_stamina > 40.0
		if team_has_ball and tactical_brain.runner == player_ref and GameManager.team_size >= 7 and not NetworkManager.is_online() and not GameManager.is_boss_duel:
			if advancing > 2.0 and player_ref.current_stamina > 35.0 and not player_ref.get_meta("instruction",0):
				_want_sprint = true
		if team_has_ball and tactical_brain.runs.has(player_ref) and player_ref.current_stamina>35 and advancing>2.0 and not NetworkManager.is_online():
			_want_sprint = true
		if not team_has_ball and tactical_brain.organising and player_ref.current_stamina>26:
			var recovering: bool = tactical_brain.recovery_left>0 and (player_ref.role=="DEF" or player_ref==tactical_brain.cover)
			if advancing < -2.0 and (recovering or tactical_brain.assignments.find_key(player_ref)!=null):
				_want_sprint = true
		if not team_has_ball and GameManager.team_size==5 and not NetworkManager.is_online():
			var tracking: bool = player_ref==tactical_brain.cover or player_ref==tactical_brain.marker or player_ref.role=="DEF"
			if tracking and player_ref.current_stamina>25 and (advancing < -2.2 or (advancing<0 and absf(_desired_target.x-my_pos.x)>3.2)):
				_want_sprint = true

func _keeper_outlet() -> Node3D:
	var start := player_ref.global_position
	var best: Node3D
	var best_score := -INF
	for mate in tactical_brain.teammates:
		if mate == player_ref:
			continue
		var end: Vector3 = mate.global_position + (mate.velocity*0.45).limit_length(2.0)
		var advance := (end.z-start.z)*tactical_brain.get_attack_dir_z()
		var distance := start.distance_to(end)
		if advance < 2.5 or distance > 26:
			continue
		var space := 6.0
		var lane := 4.0
		for opp in tactical_brain.opponents:
			var q: Vector3 = opp.global_position + opp.velocity*0.2
			lane = minf(lane,q.distance_to(Geometry3D.get_closest_point_to_segment(q,start,end)))
			space = minf(space,q.distance_to(end))
		if lane < 1.35 or space < 2.4:
			continue
		var score := lane*2.0+space-absf(distance-10)*0.48+absf(end.x)*0.22
		if mate == tactical_brain.pass_request_target:
			score += 4
		if score > best_score:
			best_score = score
			best = mate
	return best


func _decide_gk(has_ball: bool, ball_pos: Vector3, my_pos: Vector3) -> void:
	var is_holding: bool = (player_ref.get("is_gk_holding") == true)
	var in_own_box: bool = player_ref._is_in_own_penalty_box()

	if has_ball or is_holding:
		_move_mode = "GK_HOLD"
		_desired_target = my_pos
		_want_sprint = false
		# If outside penalty box (or dribbling with feet, not holding in hands), clear/pass IMMEDIATELY!
		var should_release: bool = (not is_holding) or (not in_own_box)
		# Catch starts a two-second hold. Use elapsed game time, independent of AI difficulty.
		if is_holding and not should_release and player_ref._has_keeper_motion():
			var remaining: float = player_ref.gk_hold_timer
			if remaining>1.4 and remaining<=1.6:
				var early_outlet := _keeper_outlet()
				if early_outlet!=null:
					player_ref.prepare_distribution(early_outlet,remaining-1.4+0.055)
		if should_release or float(player_ref.get("gk_hold_timer")) <= 1.4:
			var target_mate := _keeper_outlet()
			if target_mate != null:
				player_ref.pass_receiver = target_mate
				var to_mate: Vector3 = target_mate.global_position - my_pos
				to_mate.y = 0.0
				_aim_dir = to_mate.normalized() if to_mate.length_squared() > 0.01 else Vector3(0.0, 0.0, tactical_brain.get_attack_dir_z())
				_want_pass = true
			else:
				if is_holding and player_ref.gk_hold_timer > 0.55:
					player_ref.prepare_distribution(null,player_ref.gk_hold_timer-0.55+0.055)
					return
				player_ref.pass_receiver = null
				var pressure := 0.0
				for opp in tactical_brain.opponents:
					pressure += signf(opp.global_position.x-my_pos.x)/maxf(1.0,my_pos.distance_to(opp.global_position))
				_aim_dir = Vector3(-0.52 if pressure>0 else 0.52,0,tactical_brain.get_attack_dir_z()).normalized()
				_want_pass = true
		return

	var own_goal_z: float = tactical_brain.get_own_goal_z()
	var attack_z: float = tactical_brain.get_attack_dir_z()

	var ball_owner: Variant = ball_ref.get("owner_player")

	var v: Vector3 = ball_ref.velocity
	var depth_now := (ball_pos.z-own_goal_z)*attack_z
	var half_width := MatchRules.GOAL_WIDTH*0.5
	_move_mode = "GK_HOLD"
	_want_sprint = false
	if ball_owner == null and v.z*attack_z < -3.5 and depth_now>0:
		var line := (own_goal_z-ball_pos.z)/v.z
		var curve: float = 4.75*ball_ref.curve_spin*Vector3(-v.z,0,v.x).normalized().x
		var at_goal := ball_pos.x + v.x*line + curve*minf(1.0,line*line)
		if line < 1.45 and absf(at_goal)<half_width+0.22:
			# Recover towards the line when the shot has already passed our depth.
			var t := maxf(0,(my_pos.z-ball_pos.z)/v.z)
			var x := clampf(ball_pos.x+v.x*t+curve*t*t,-half_width,half_width)
			var height := maxf(BallController.BALL_RADIUS,ball_pos.y+v.y*t+0.5*BallController.GRAVITY*t*t)
			var gap := absf(x-my_pos.x)
			if t<=0:
				_desired_target = Vector3(at_goal,0,own_goal_z+attack_z*0.55)
				_want_sprint = true
				return
			_desired_target = Vector3(x,0,my_pos.z)
			_want_sprint = gap>1.2
			if height<2.8 and t<0.39:
				if gap>0.72 and gap>maxf(0,t-0.10)*4.1+0.48:
					player_ref.trigger_gk_dive(x,height)
				elif height>1.78 and t<0.29:
					player_ref.reach_high()
				if player_ref._has_keeper_motion():
					player_ref.anticipate_save(height,v.length(),t,x-my_pos.x)
				elif height<0.64 and t<0.24 and v.length()>8 and player_ref._football_left<=0:
					player_ref._start_football_clip("Low")
			return
	if player_ref.keeper_recovery > 0:
		_move_mode = "GK_HOLD"
		_desired_target = my_pos
		return
	# Meet crosses at their descending catch point inside the six-metre box.
	if ball_owner == null and ball_pos.y>1.4:
		var disc := v.y*v.y-2.0*BallController.GRAVITY*(ball_pos.y-2.0)
		if disc>=0:
			var arrival := (-v.y-sqrt(disc))/BallController.GRAVITY
			var landing := ball_pos + v*arrival
			var depth := (landing.z-own_goal_z)*attack_z
			landing.y = 0
			if arrival>=0 and arrival<0.9 and absf(landing.x)<3.6 and depth>0.35 and depth<5 and my_pos.distance_to(landing)<arrival*5+0.9:
				_move_mode = "GK_HOLD"
				_desired_target = landing
				if arrival<0.26:
					player_ref.reach_high()
					player_ref.anticipate_save(2.0,v.length(),arrival,landing.x-my_pos.x)
				return
		_move_mode = "GK_HOLD"
		_desired_target = Vector3(clampf(ball_pos.x*0.4,-2.3,2.3),0,own_goal_z+attack_z)
		return

	# Sweep a free ball only if we can beat the nearest attacker to it.
	if ball_owner==null and depth_now>0 and depth_now<7 and v.length()<10:
		var intercept := ball_pos+v*clampf(my_pos.distance_to(ball_pos)/7.0,0.08,0.48)
		intercept.y = 0
		var depth := (intercept.z-own_goal_z)*attack_z
		var travel := my_pos.distance_to(intercept)
		if depth>0.2 and depth<5.5 and absf(intercept.x)<4 and travel<5.6:
			var first := true
			for rival in tactical_brain.opponents:
				if rival.global_position.distance_to(intercept)+0.42<travel:
					first = false
					break
			if first:
				_desired_target = intercept
				_want_sprint = travel>1.4
				return

	var threat := ball_pos
	var attacker: bool = is_instance_valid(ball_owner) and ball_owner.get("team")==1-tactical_brain.team
	if attacker:
		threat += ball_owner.velocity.limit_length(6.0)*0.13
	elif ball_owner==null:
		threat += v.limit_length(9.0)*0.12
	var distance := maxf(0.1,(threat.z-own_goal_z)*attack_z)
	var open_lane := attacker and distance<11 and absf(threat.x)<4.2
	var centre := Vector3(0,0,own_goal_z)
	threat.y = 0
	if open_lane:
		for mate in tactical_brain.teammates:
			if mate==player_ref:
				continue
			var cover := Geometry3D.get_closest_point_to_segment(mate.global_position,centre,threat)
			if cover.distance_to(mate.global_position)<1.25 and cover.distance_to(threat)<4.5 and (threat.z-mate.global_position.z)*attack_z>0:
				open_lane = false
				break
	# Follow the bisector of the visible posts at a depth suited to the threat.
	var left := (centre-Vector3.RIGHT*half_width-threat).normalized()
	var right := (centre+Vector3.RIGHT*half_width-threat).normalized()
	var bisector := left+right
	var wide := smoothstep(2.5,5.0,absf(threat.x))*(1-smoothstep(4,13,distance))
	var compact := GameManager.team_size==5 and not NetworkManager.is_online()
	var advance := lerpf(1.25,2.65,smoothstep(10,30,distance))
	if compact:
		advance = lerpf(1.05,1.85,smoothstep(9,20,distance))
	if open_lane:
		advance = lerpf(advance,clampf(distance*0.42,1.0,2.55 if compact else 3.65),1-smoothstep(8,11,distance))
	advance = minf(lerpf(advance,0.62,wide),maxf(0.55,distance-0.55))
	var x_set := threat.x+bisector.x*(distance-advance)/maxf(0.01,absf(bisector.z))
	var limit := half_width-0.38
	x_set = lerpf(clampf(x_set,-limit,limit),signf(threat.x)*limit,wide)
	_desired_target = Vector3(x_set,0,own_goal_z+attack_z*advance)
	_want_sprint = my_pos.distance_to(_desired_target)>2.1
	if open_lane and distance<(3.4 if compact else 4.6) and absf(threat.x)<2.65:
		_desired_target = Vector3(threat.x,0,own_goal_z+attack_z*maxf(0.55,distance-0.38))
		_want_sprint = true
		if my_pos.distance_to(ball_pos)<1.55:
			_want_tackle = true
			_aim_dir = (ball_pos-my_pos).slide(Vector3.UP).normalized()

func _finish_target(origin: Vector3,goal: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var best_value := -INF
	var corner := 0.39
	# Use more of the goal mouth when a settled shooter has a clean approach.
	if GameManager.team_size >= 7 and not NetworkManager.is_online() and not GameManager.is_boss_duel:
		if absf(origin.x) < 4.5 and not _is_opponent_close(2.0):
			corner = 0.425
		if GameManager.team_size == 7 and origin.distance_to(goal) < 10.0:
			# Account for the inward aim blend at boot contact.
			corner = 0.455 if absf(origin.x) < 3.5 else 0.425
	for side in [-1.0,1.0]:
		var target: Vector3 = goal + Vector3.RIGHT*side*tactical_brain.get_attack_dir_z()*MatchRules.GOAL_WIDTH*corner
		var value := 0.0
		for opp in tactical_brain.opponents:
			var point: Vector3 = opp.global_position+opp.velocity*0.1
			var clearance := point.distance_to(Geometry3D.get_closest_point_to_segment(point,origin,target))
			if opp.role=="GK":
				value += minf(clearance,3.5)
			elif clearance<0.95:
				value -= (0.95-clearance)*5.0
		if value>best_value:
			best_value = value
			best = target
	return best


# Check the chosen corner at the expected crossing time of each defender.
func _screened_finish(origin: Vector3, target: Vector3) -> bool:
	var path := target - origin
	path.y = 0
	var length := path.length()
	if length < 0.1:
		return false
	var direction := path / length
	for defender in tactical_brain.opponents:
		if defender.role == "GK":
			continue
		var relative: Vector3 = defender.global_position - origin
		relative.y = 0
		var along := relative.dot(direction)
		if along <= 0.0 or along >= length:
			continue
		var projected := relative + Vector3(defender.velocity.x,0,defender.velocity.z)*minf(0.36,along/22.0)
		if projected.distance_to(direction*clampf(projected.dot(direction),0,length)) < 0.78:
			return true
	return false

# A nearby marker affects execution after the bot has chosen a clear lane.
# Evaluate once per decision, in pitch coordinates, with no global RNG draws.
func _pressured_target(origin: Vector3, target: Vector3) -> Vector3:
	if tactical_brain.teammates.size()!=5 or player_ref.is_human or GameManager.is_penalty_shootout or GameManager.is_practice_mode or NetworkManager.is_online():
		return target
	var shot := (target-origin).slide(Vector3.UP)
	var depth := absf(shot.z)
	if depth<=4.0:
		return target
	var direction := shot.normalized()
	var pressure := 0.0
	for defender in tactical_brain.opponents:
		if defender.role=="GK":
			continue
		var offset: Vector3 = (defender.global_position-origin).slide(Vector3.UP)
		var distance := offset.length()
		if distance>=2.6:
			continue
		var facing := offset.normalized().dot(direction)
		var weight := lerpf(0.48,1.0,smoothstep(-1.0,0.25,facing))
		pressure = maxf(pressure,weight*(1.0-smoothstep(0.65,2.6,distance)))
	if pressure<=0.0:
		return target
	# Identical shot sequences on mirrored teams get mirrored deviations.
	# Repeated evaluations during windup never roll a new aim.
	var local_slot := slot_index % 5
	var sample := hash(Vector3i(local_slot,player_ref.shot_attempts,ball_ref.strike_id))
	var error := (float(sample & 65535)/32767.5)-1.0
	var skill := clampf((float(player_ref.stats.shot)-1.0)/98.0,0.0,1.0)
	var spread := lerpf(2.0,1.12,skill)*smoothstep(4.0,9.0,depth)*pressure
	return target+Vector3.RIGHT*error*spread*tactical_brain.get_attack_dir_z()

# Close down a set keeper only when no defender can meet the next touch.
func _can_close_in(origin: Vector3, goal: Vector3) -> bool:
	var step := origin.move_toward(goal, 2.6)
	var keeper_set := false
	for rival in tactical_brain.opponents:
		var predicted: Vector3 = rival.position + rival.velocity.limit_length(6.0) * 0.3
		if rival.role == "GK":
			keeper_set = absf(predicted.z - goal.z) < 1.65 and absf(predicted.x) < 1.35
		elif predicted.distance_to(Geometry3D.get_closest_point_to_segment(predicted, origin, step)) < 2.1:
			return false
	return keeper_set


func _decide_with_ball(my_pos: Vector3) -> void:
	var opp_goal_pos: Vector3 = Vector3(0.0, 0.0, tactical_brain.get_opp_goal_z())
	var dist_to_goal: float = my_pos.distance_to(opp_goal_pos)

	var goal_depth := absf(opp_goal_pos.z - my_pos.z)
	var small := tactical_brain.teammates.size() == 5
	# Close the distance on an unopposed break before committing to a shot.
	var pressured := _is_opponent_close(2.6)
	var shooting_range := 10.5 if tactical_brain.teammates.size() == 7 else 12.0
	if tactical_brain.teammates.size()==7 and not NetworkManager.is_online() and not pressured and absf(my_pos.x)<3.5:
		# Reward an open central reception before the next defensive line closes.
		shooting_range = 11.8
	if small:
		shooting_range = 8.8
	if pressured:
		shooting_range += 1.6 if small else 2.0
	var shooting_lane := dist_to_goal < shooting_range and absf(my_pos.x) < goal_depth * 1.15 + 1.0
	_carry_lane = 0.0
	var offline:=not NetworkManager.is_online() and not GameManager.is_boss_duel
	var mate := tactical_brain.get_best_pass_target(player_ref)
	var requested := mate != null and mate == tactical_brain.pass_request_target
	if offline and not small and not requested and not pressured and absf(my_pos.x) < 4.2:
		var strike_distance := 7.4 if GameManager.team_size == 7 else 8.6
		if dist_to_goal > strike_distance and dist_to_goal < 12.0 and _can_close_in(my_pos, opp_goal_pos):
			_move_mode = "DRIBBLE"
			_want_sprint = false
			return
	var shot_target := opp_goal_pos
	var blocked := false
	if shooting_lane:
		shot_target = _finish_target(ball_ref.global_position,opp_goal_pos)
		if goal_depth > 4.0:
			blocked = _screened_finish(ball_ref.global_position,shot_target)
			if blocked and offline and not small:
				var opposite := Vector3(-shot_target.x, shot_target.y, shot_target.z)
				if not _screened_finish(ball_ref.global_position, opposite):
					shot_target = opposite
					blocked = false
			if blocked and (mate != null or not pressured):
				shooting_lane = false
	# Move the origin of a blocked return pass for a few decision ticks.
	var caller := tactical_brain.pass_request_target
	if caller and caller != player_ref and not requested and tactical_brain.request_probe > 0 and not NetworkManager.is_online():
		if not shooting_lane and not _is_opponent_close(1.65) and my_pos.distance_to(caller.global_position) < 30:
			var lane := my_pos.direction_to(caller.global_position)
			var across := Vector3(-lane.z,0,lane.x)
			if across.dot(my_pos) > 0:
				across = -across
			_move_mode = "OPEN_PASS"
			_desired_target = my_pos + across*1.4
			_want_sprint = false
			return
	# Carry into free space before recycling. Leave quick returns and finishes available.
	var carry_window := 0.58 if player_ref.role!="DEF" else 0.32
	if _control_time < carry_window and not requested and not shooting_lane and not _is_opponent_close(2.6) and goal_depth > 8.0 and tactical_brain.wall != player_ref:
		_move_mode = "DRIBBLE"
		_carry_lane = 0.0
		return
	if mate != null:
		var to_mate := mate.global_position - my_pos
		to_mate.y = 0
		var gain := to_mate.z * tactical_brain.get_attack_dir_z()
		var through := not small and mate == tactical_brain.runner and gain > 3.0 and gain < 18.0
		var forward_lane: bool = through or (gain > 4.5 and (player_ref.role != "FWD" or gain > 8.0))
		if not small and not NetworkManager.is_online() and not shooting_lane:
			var inside := absf(mate.position.x)<4.5 and goal_depth-gain < 13 and goal_depth-gain > 2
			if inside and absf(my_pos.x)>5 and gain > -4 and to_mate.length()<15:
				forward_lane = true
			elif player_ref.role == "MID" and gain>3 and gain<16 and not _is_opponent_close(1.2):
				forward_lane = true
		var recycle := _is_opponent_close(2.7) and gain > -5.0
		var square := small and goal_depth < 8.0 and absf(my_pos.x) > 4.0 and absf(mate.global_position.x) < 4.0 and gain > -3.0
		if not small and goal_depth < 11.0 and absf(my_pos.x) > 4.0:
			# A central cutback must beat the nearest defender.
			square = absf(mate.global_position.x) < 3.5 and gain > -3.5 and gain < goal_depth and to_mate.length() < 13.0
			if square:
				for opp in tactical_brain.opponents:
					var point: Vector3 = opp.global_position + opp.velocity * 0.18
					if point.distance_to(Geometry3D.get_closest_point_to_segment(point, my_pos, mate.global_position)) < 1.2:
						square = false
						break
		var should_pass: bool = forward_lane or recycle or (player_ref.role == "DEF" and gain > 0)
		if small:
			var breakaway: bool = gain > 4.0 and gain < 15.5 and (gain>7.0 or recycle or mate.role=="FWD")
			should_pass = breakaway or (recycle and gain > 0.7) or (player_ref.role == "DEF" and gain > 0)
			if player_ref.role == "FWD" and gain < 2.0 and goal_depth < 14.0:
				should_pass = false
		if not NetworkManager.is_online() and not shooting_lane and not requested:
			# A short outlet beats forcing a dribble against a double team.
			if gain>=-3.5 and gain<2.0 and to_mate.length()<10.0 and _is_opponent_close(1.9) and _control_time>0.24:
				should_pass = true
		var open_break := goal_depth < (13.0 if small else 15.0) and absf(my_pos.x)<5.5 and not _is_opponent_close(2.5)
		var pattern := tactical_brain.combination_score(player_ref, mate)
		var escape := blocked and gain > -4.0 and to_mate.length() < (10.0 if small else 14.0)
		# Only replace a speculative shot with a verified better option.
		if offline and shooting_lane and not requested and goal_depth>5.5:
			if GameManager.team_size == 7 and dist_to_goal > 9.0 and gain > 2.0 and absf(mate.position.x) < 4.0:
				square = square or tactical_brain._pivot_lane_open(my_pos, mate.global_position)
			elif GameManager.team_size==5 and pressured and dist_to_goal>8.8 and gain>1.5 and absf(mate.position.x)<3.5:
				square=square or tactical_brain._pivot_lane_open(my_pos,mate.global_position)
			elif GameManager.team_size==11 and absf(my_pos.x)>4 and absf(mate.position.x)<2.8 and goal_depth-gain>2 and goal_depth-gain<9 and to_mate.length()<12:
				square=square or tactical_brain._pivot_lane_open(my_pos,mate.global_position)
		var give_and_go := pattern>=8 and tactical_brain.wall==player_ref and tactical_brain.runs.has(mate) and not shooting_lane
		if requested or square or escape or give_and_go or (pattern >= 10 and not shooting_lane) or (not shooting_lane and not open_break and (should_pass or pattern > 0)):
			player_ref.pass_receiver = mate
			_aim_dir = to_mate.normalized()
			_want_pass = true
			_move_mode = "DRIBBLE"
			if offline and through and not requested and not square and not give_and_go and not mate.is_human:
				_want_through = mate.velocity.z * tactical_brain.get_attack_dir_z() > 1.0 and to_mate.length() < 18.0
			if requested and NetworkManager.is_online():
				tactical_brain.pass_request_target = null
			return

	# Keep the ball moving from acute angles. Aim across the keeper.
	var in_attacking_half: bool = (my_pos.z * tactical_brain.get_attack_dir_z()) > 1.5
	if in_attacking_half and shooting_lane:
		shot_target = _pressured_target(ball_ref.global_position,shot_target)
		var to_shot: Vector3 = shot_target - ball_ref.global_position
		to_shot.y = 0.0
		_aim_dir = to_shot.normalized()
		_want_shoot = true
		_move_mode = "DRIBBLE"
		_desired_target = opp_goal_pos
		return

	# 3. Check if pressured by an opponent OR near sideline/corner wall -> immediately pass or clear AWAY from opponent
	var closest_opp_dist: float = 99.0
	var closest_opp: Node3D = null
	for opp in tactical_brain.opponents:
		if opp != null and is_instance_valid(opp):
			var d: float = my_pos.distance_to(opp.global_position)
			if d < closest_opp_dist:
				closest_opp_dist = d
				closest_opp = opp

	var half_w: float = GameManager.get_pitch_width() * 0.5
	var half_len: float = GameManager.get_pitch_length() * 0.5
	var near_wall: bool = (absf(my_pos.x) > half_w - 2.0) or (absf(my_pos.z) > half_len - 2.0)

	var deep := my_pos.z * tactical_brain.get_attack_dir_z() < -half_len * 0.53
	if near_wall or (closest_opp_dist < 1.9 and (deep or not small)) or (small and closest_opp_dist < 2.1 and _control_time > 0.22 and mate != null):
		# Clear/kick at an angle AWAY from the nearest opponent and inward from the sideline
		var away_dir: Vector3 = Vector3(-signf(my_pos.x) * 0.5, 0.0, tactical_brain.get_attack_dir_z())
		if closest_opp != null:
			var away_from_opp: Vector3 = my_pos - closest_opp.global_position
			away_from_opp.y = 0.0
			if away_from_opp.length_squared() > 0.01:
				away_dir = (away_from_opp.normalized() + Vector3(-signf(my_pos.x) * 0.35, 0.0, tactical_brain.get_attack_dir_z() * 0.6))
		_aim_dir = away_dir.normalized() if away_dir.length_squared() > 0.01 else Vector3(0.0, 0.0, tactical_brain.get_attack_dir_z())
		if mate != null:
			player_ref.pass_receiver = mate
		_want_pass = true
		_move_mode = "DRIBBLE"
		_desired_target = opp_goal_pos
		return

	# Bend around the approaching defender instead of carrying straight into a tackle.
	if closest_opp != null and closest_opp_dist < 6.0:
		var gap: Vector3 = closest_opp.global_position - my_pos
		if gap.z * tactical_brain.get_attack_dir_z() > 0 and absf(gap.x) < 2.3:
			var side := -signf(gap.x) if absf(gap.x)>0.15 else (-signf(my_pos.x) if absf(my_pos.x)>0.2 else tactical_brain.get_attack_dir_z())
			_carry_lane = clampf(my_pos.x + side * 3.5, 1.0-half_w, half_w-1.0) - my_pos.x
	_move_mode = "DRIBBLE"
	_desired_target = opp_goal_pos
	_want_sprint = closest_opp_dist > 3.5 and player_ref.current_stamina > 35 and (small or goal_depth<24.0)
	var to_goal: Vector3 = opp_goal_pos - my_pos
	to_goal.y = 0.0
	if to_goal.length_squared() > 0.01:
		_aim_dir = to_goal.normalized()

func _is_opponent_close(radius: float) -> bool:
	if player_ref == null or tactical_brain == null:
		return false
	var my_pos: Vector3 = player_ref.global_position
	var r_sq: float = radius * radius
	for opp in tactical_brain.opponents:
		if opp != null and is_instance_valid(opp):
			if my_pos.distance_squared_to(opp.global_position) <= r_sq:
				return true
	return false
