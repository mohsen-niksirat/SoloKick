class_name BallController
extends Node3D

signal shot_released(shooter: Node3D, detail: Dictionary)
var _flight: Dictionary = {}

func _finish_flight(result: String) -> void:
	if not _flight.is_empty():
		_flight["outcome"] = result
		_flight = {}

signal defensive_stop(team:int, saved:bool)
signal net_contact(point: Vector3, speed: float)

const GRAVITY: float = -18.0
const BALL_RADIUS: float = 0.11
const GROUND_FRICTION: float = 2.6
const AIR_DRAG: float = 0.25
const BOUNCE_DAMPING: float = 0.58
const WALL_BOUNCE_DAMPING: float = 0.72
const GOAL_NET_DEPTH: float = 2.0

var velocity: Vector3 = Vector3.ZERO
var owner_player: Node3D = null
signal reception_event(receiver: Node3D, event: String)
var _first_attempt := false
var _tracked_pass := false
var reception_planned := false
var reception_point := Vector3.ZERO
var intended_receiver: Node3D:
	set(value):
		if value == intended_receiver:
			return
		reception_planned = false
		intended_receiver = value
		_first_attempt = false
		_tracked_pass = value is PlayerController and last_kicker is PlayerController and last_kicker.team == value.team and value != last_kicker
		if _tracked_pass:
			reception_event.emit(value,"targeted")

func plan_reception(player: Node3D, point: Vector3) -> void:
	intended_receiver = player
	reception_point = point.slide(Vector3.UP)
	reception_planned = true


func deliver_lob(sender: Node3D, receiver: Node3D, throwing: bool) -> void:
	# Solve the discrete drag and gravity steps that move the live ball.
	var dt := get_physics_process_delta_time()
	if dt <= 0:
		dt = 1.0/60.0
	var target := receiver.global_position.slide(Vector3.UP)
	var route := (target-global_position).slide(Vector3.UP)
	var span := maxf(0.1,route.length()-0.33)
	var duration := maxf(0.62 if throwing else 0.70,span/(12.5 if throwing else 17.0))
	var steps := maxi(1,ceili(duration/dt))
	var flight := steps*dt
	var drag := 1.0-AIR_DRAG*dt
	var travel := drag*(1.0-pow(drag,steps))/AIR_DRAG
	var lift := (BALL_RADIUS+0.04-global_position.y)/flight-GRAVITY*(flight+dt)*0.5
	kick(route.normalized()*(span/travel)+Vector3.UP*lift,sender)
	plan_reception(receiver,target)
	pass_window = flight+0.55


func record_trap(player: Node3D, contact: bool) -> void:
	if not _tracked_pass or player != intended_receiver or _first_attempt:
		return
	_first_attempt = true
	reception_event.emit(player,"reached")
	if contact:
		reception_event.emit(player,"first")

func _record_receiver(player: Node3D) -> void:
	if not _tracked_pass or not is_instance_valid(intended_receiver):
		return
	if player == intended_receiver:
		reception_event.emit(player,"controlled")
	elif player is PlayerController and player.team != intended_receiver.team:
		reception_event.emit(intended_receiver,"cut")

var pass_window := 0.0
var strike_id := 0
var shot_totals := {"on_target":[0,0],"blocks":[0,0],"saves":[0,0]}
var _shot_team := -1

func reset_shot_totals() -> void:
	_finish_flight("reset")
	_shot_team = -1
	for key in shot_totals:
		shot_totals[key] = [0,0]

# Estimate the remaining flight only at an interception. Never advance the live ball.
func _headed_in() -> bool:
	var direction: float = GameManager.get_attack_dir_z(_shot_team)
	var line := _get_pitch_length()*0.5
	var point := global_position
	var speed := velocity
	var spin := curve_spin
	var dt := 1.0/60.0
	if point.z*direction>line:
		return _crossing.z*direction>0 and MatchRules.inside_goal_plane(_crossing)
	for step in 240:
		if speed.z*direction<=0.01:
			return false
		if point.y<=BALL_RADIUS+0.001 and absf(speed.y)<0.25:
			speed.y = 0
			speed = speed.move_toward(Vector3.ZERO,GROUND_FRICTION*dt*maxf(1,speed.length()*0.35))
		else:
			speed.y += GRAVITY*dt
			speed.x *= 1-AIR_DRAG*dt
			speed.z *= 1-AIR_DRAG*dt
		if absf(spin)>0.01:
			var side := Vector3(speed.z,0,-speed.x)
			if side.length_squared()>9:
				speed += side.normalized()*spin*9.5*dt
			spin = move_toward(spin,0,1.4*dt)
		var next := point+speed*dt
		if next.z*direction>=line:
			var hit := point.lerp(next,(direction*line-point.z)/(next.z-point.z))
			var clearance := BALL_RADIUS+MatchRules.POST_RADIUS
			return absf(hit.x)<MatchRules.GOAL_WIDTH*0.5-clearance and hit.y<MatchRules.GOAL_HEIGHT-clearance
		if next.y<BALL_RADIUS:
			next.y = BALL_RADIUS
			speed.y = -speed.y*BOUNCE_DAMPING if speed.y< -1.2 else 0.0
		point = next
	return false

func _resolve_touch(player: Node3D) -> void:
	if _shot_team<0:
		return
	if is_instance_valid(player) and player.get("team")==1-_shot_team and not GameManager.is_penalty_shootout:
		if player.get("role")=="GK" and player._is_in_own_penalty_box():
			if _headed_in():
				_finish_flight("save")
				shot_totals.saves[player.team]+=1
				defensive_stop.emit(player.team,true)
				shot_totals.on_target[_shot_team]+=1
		elif velocity.length_squared()>4.0 and velocity.z*GameManager.get_attack_dir_z(_shot_team)>0:
			_finish_flight("block")
			shot_totals.blocks[player.team]+=1
			defensive_stop.emit(player.team,false)
	_finish_flight("touch")
	_shot_team = -1

var last_kicker: Node3D = null
var last_touch_player: Node3D = null
var all_players_ref: Array = []
var pickup_cooldown: float = 0.0
var steal_immunity: float = 0.0
var curve_spin: float = 0.0
var restart_frozen := false
var goal_locked: bool = false
var _crossing := Vector3.ZERO
var _scored_inside := false
var is_remote_client: bool = false
var last_goal_speed_kmh: int = 0
var last_scorer_name: String = ""

var _net_age := 0.0
var _net_velocity := Vector3.ZERO
var _net_target_pos: Vector3 = Vector3(0.0, BALL_RADIUS, 0.0)
var _power_flash_timer: float = 0.0
var _drop_ring: MeshInstance3D = null

@onready var _mesh: MeshInstance3D = $Mesh
@onready var _shadow: MeshInstance3D = $Shadow
@onready var _kick_particles: CPUParticles3D = $KickParticles


func _ready() -> void:
	if not EventBus.kickoff_reset.is_connected(reset_to_center):
		EventBus.kickoff_reset.connect(reset_to_center)
	_setup_drop_ring()
	_apply_ball_cosmetic()
	reset_to_center()


func _setup_drop_ring() -> void:
	_drop_ring = MeshInstance3D.new()
	_drop_ring.name = "DropRing"
	var torus := TorusMesh.new()
	torus.inner_radius = BALL_RADIUS + 0.045
	torus.outer_radius = BALL_RADIUS + 0.09
	torus.rings = 16
	torus.ring_segments = 6
	_drop_ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.65)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_drop_ring.material_override = mat
	_drop_ring.visible = false
	add_child(_drop_ring)


func _get_pitch_length() -> float:
	if GameManager and GameManager.has_method("get_pitch_length"):
		return GameManager.get_pitch_length()
	return MatchRules.PITCH_LENGTH


func _get_pitch_width() -> float:
	if GameManager and GameManager.has_method("get_pitch_width"):
		return GameManager.get_pitch_width()
	return MatchRules.PITCH_WIDTH


func _apply_ball_cosmetic() -> void:
	if _mesh == null:
		return
	var ball_id: String = "classic"
	if EconomyGateway:
		ball_id = EconomyGateway.get_equipped_ball()

	var existing_fifa := _mesh.get_node_or_null("FifaBallModel")
	if existing_fifa != null:
		_mesh.remove_child(existing_fifa)
		existing_fifa.queue_free()

	if ball_id == "classic" and ResourceLoader.exists("res://assets/models/fifa_world_cup_ball.glb"):
		var res := load("res://assets/models/fifa_world_cup_ball.glb")
		if res is PackedScene:
			var inst := (res as PackedScene).instantiate() as Node3D
			if inst != null:
				inst.name = "FifaBallModel"
				var aabb := _compute_ball_aabb(inst)
				var max_dim: float = maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
				if max_dim > 0.0001 and max_dim < 10000.0:
					var s: float = (BALL_RADIUS * 2.0) / max_dim
					inst.scale = Vector3(s, s, s)
					inst.position = -aabb.get_center() * s
					_mesh.mesh = null
					_mesh.add_child(inst)
					return
				inst.queue_free()

	if _mesh.mesh == null:
		var sph := SphereMesh.new()
		sph.radius = BALL_RADIUS
		sph.height = BALL_RADIUS * 2.0
		sph.radial_segments = 16
		sph.rings = 8
		_mesh.mesh = sph

	var style_idx: int = 0
	if ball_id == "gold_pro":
		style_idx = 1
	elif ball_id == "neon_cyber":
		style_idx = 2

	if ResourceLoader.exists("res://shaders/soccer_ball.gdshader"):
		var sh := load("res://shaders/soccer_ball.gdshader") as Shader
		if sh != null:
			var smat := ShaderMaterial.new()
			smat.shader = sh
			smat.set_shader_parameter("ball_style", style_idx)
			_mesh.set_surface_override_material(0, smat)
			return

	var mat := StandardMaterial3D.new()
	match ball_id:
		"gold_pro":
			mat.albedo_color = Color(1.0, 0.82, 0.15)
			mat.metallic = 0.7
			mat.roughness = 0.25
		"neon_cyber":
			mat.albedo_color = Color(0.1, 0.95, 1.0)
			mat.roughness = 0.2
			mat.emission_enabled = true
			mat.emission = Color(0.0, 0.8, 1.0)
			mat.emission_energy_multiplier = 1.4
		_:
			mat.albedo_color = Color(0.96, 0.96, 0.94)
			mat.roughness = 0.35
	_mesh.set_surface_override_material(0, mat)


func _compute_ball_aabb(node: Node) -> AABB:
	var result := AABB()
	var has_any: bool = false
	var stack: Array[Node] = [node]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var local_aabb := mi.get_aabb()
			if local_aabb.size.length_squared() > 0.000001:
				var xf := Transform3D.IDENTITY
				var p: Node = mi
				while p != null and p != node:
					if p is Node3D:
						xf = (p as Node3D).transform * xf
					p = p.get_parent()
				var world_aabb := xf * local_aabb
				result = world_aabb if not has_any else result.merge(world_aabb)
				has_any = true
		for c in cur.get_children():
			stack.append(c)
	return result


func _flash_ball(material: Material) -> void:
	if _mesh.mesh!=null:
		_mesh.material_overlay = material
	else:
		for part in _mesh.find_children("*","MeshInstance3D",true,false):
			part.material_overlay = material


func _physics_process(delta: float) -> void:
	if restart_frozen:
		return
	if _power_flash_timer > 0.0:
		_power_flash_timer = maxf(0.0, _power_flash_timer - delta)
		if _power_flash_timer <= 0.0:
			_flash_ball(null)

	if is_remote_client:
		_net_age=minf(_net_age+delta,0.04)
		var target := _net_target_pos
		if NetworkManager.lan_playing and GameManager.is_match_active:
			target+=_net_velocity*_net_age
		global_position = global_position.lerp(target,1.0-exp(-24.0*delta))
		_update_visuals(delta)
		return

	if pass_window > 0:
		pass_window = maxf(0.0, pass_window - delta)
		if pass_window <= 0:
			intended_receiver = null
	if pickup_cooldown > 0.0:
		pickup_cooldown = maxf(0.0, pickup_cooldown - delta)
	if steal_immunity > 0.0:
		steal_immunity = maxf(0.0, steal_immunity - delta)

	if owner_player != null:
		if not is_instance_valid(owner_player):
			owner_player = null
		else:
			if owner_player.is_gk_holding:
				var held := owner_player.global_position - owner_player.global_basis.z * 0.52
				held.y = 1.15
				global_position = global_position.lerp(held, 1.0 - exp(-20.0 * delta))
				_update_visuals(delta)
				return
			_update_dribble(delta)

	# Hybrid Kinematic-Ballistic physics
	# Resolve resting contact before gravity so rolling friction works at every tick rate.
	if global_position.y <= BALL_RADIUS + 0.001 and absf(velocity.y) < 0.25:
		global_position.y = BALL_RADIUS
		velocity.y = 0.0
		var horiz := Vector2(velocity.x, velocity.z)
		var speed := horiz.length()
		if speed > 0.001:
			var drop := GROUND_FRICTION * delta
			var new_speed := maxf(0.0, speed - drop * maxf(1.0, speed * 0.35))
			horiz = horiz * (new_speed / speed)
			velocity.x = horiz.x
			velocity.z = horiz.y
		else:
			velocity.x = 0.0
			velocity.z = 0.0
	else:
		velocity.y += GRAVITY * delta
		var drag_factor := maxf(0.0, 1.0 - AIR_DRAG * delta)
		velocity.x *= drag_factor
		velocity.z *= drag_factor

	# Magnus curved shot spin acceleration
	if absf(curve_spin) > 0.01:
		var vel_xz := Vector3(velocity.x, 0.0, velocity.z)
		if vel_xz.length_squared() > 9.0:
			var side := Vector3(-vel_xz.z, 0.0, vel_xz.x).normalized()
			velocity += side * curve_spin * 9.5 * delta
		curve_spin = move_toward(curve_spin, 0.0, 1.4 * delta)

	var before := global_position
	_move_past_frame(delta)
	if _check_throw_in(before):
		return

	# Ground bounce
	if global_position.y < BALL_RADIUS:
		global_position.y = BALL_RADIUS
		if velocity.y < -1.2:
			velocity.y = -velocity.y * BOUNCE_DAMPING
		else:
			velocity.y = 0.0

	_check_goal_scored()
	_apply_cage_wall_bounce()
	_update_visuals(delta)


# Sweep the ball centre against the three bars expanded by the ball radius.
# A fast shot may traverse the entire diameter in one physics step.
func _track_line(start: Vector3, end: Vector3, line: float) -> void:
	if absf(end.z) <= line:
		_crossing = Vector3.ZERO
	elif absf(start.z) <= line:
		var z := signf(end.z)*line
		_crossing = start.lerp(end,(z-start.z)/(end.z-start.z))

func _move_past_frame(delta: float) -> void:
	var start := global_position
	var travel := velocity * delta
	var end := start + travel
	var line := _get_pitch_length()*0.5
	var radius := BALL_RADIUS + MatchRules.POST_RADIUS
	if absf(start.z)<=line:
		_crossing = Vector3.ZERO
	if goal_locked or maxf(absf(start.z),absf(end.z)) < line-radius:
		global_position = end
		return
	var z := signf(end.z)*line
	var width := MatchRules.GOAL_WIDTH*0.5
	var height := MatchRules.GOAL_HEIGHT
	var first := 2.0
	var normal := Vector3.ZERO
	var push := 0.0
	for bar in 3:
		var top := bar==2
		var axis := Vector3.RIGHT if top else Vector3.UP
		var base := Vector3(0,height,z) if top else Vector3(width if bar==0 else -width,0,z)
		var diff := (start-base).slide(axis)
		var step := travel.slide(axis)
		var a := step.length_squared()
		var b := diff.dot(step)
		var disc := b*b-a*(diff.length_squared()-radius*radius)
		if a<0.0000001 or b>=0 or disc<0:
			continue
		var t := maxf(0,(-b-sqrt(disc))/a)
		if t>1 or t>=first:
			continue
		var point := start+travel*t
		if (top and absf(point.x)>width+MatchRules.POST_RADIUS) or (not top and point.y>height+MatchRules.POST_RADIUS):
			continue
		var separation := diff+step*t
		first = t
		normal = separation.normalized()
		push = maxf(0,radius-separation.length())+0.001
	if first>1:
		_track_line(start,end,line)
		global_position = end
		return
	_finish_flight("frame")
	_shot_team = -1 # A rebound off the frame is a separate phase.
	var impact := -velocity.dot(normal)
	velocity += normal * (1.72*impact)
	var contact := start+travel*first
	_track_line(start,contact,line)
	global_position = contact+normal*push+velocity*delta*(1-first)
	_track_line(contact,global_position,line)
	if impact>1.0:
		release()
		intended_receiver = null
		pass_window = 0
		AudioManager.play_contact("post",impact)


func _check_goal_scored() -> void:
	if goal_locked:
		return
	var half_l := _get_pitch_length()*0.5
	if absf(global_position.z) <= half_l:
		_crossing = Vector3.ZERO
		_scored_inside = false
		return
	# Wait for the trailing edge. Use the actual crossing, never the end
	# of a fast diagonal step or the first point after a post deflection.
	if absf(global_position.z) >= half_l+BALL_RADIUS:
		var point := global_position
		if _crossing.z*global_position.z>0 and is_equal_approx(absf(_crossing.z),half_l):
			point = _crossing
		_scored_inside = MatchRules.inside_goal_plane(point)
		_crossing = Vector3.ZERO
		if _scored_inside and _shot_team==GameManager.get_scoring_team_for_goal_z(signf(global_position.z)) and not GameManager.is_penalty_shootout:
			_finish_flight("goal")
			shot_totals.on_target[_shot_team]+=1
		_finish_flight("wide")
		_shot_team = -1
		if _scored_inside:
			_record_goal_telemetry()
			goal_locked = true
			release()
			EventBus.goal_scored.emit(GameManager.get_scoring_team_for_goal_z(signf(global_position.z)))
			return
		# Crossed end-line outside goal mouth -> Corner Kick or Goal Kick (NEVER a goal!)
		goal_locked = true
		release()
		var z_sign: float = signf(global_position.z)
		var attacking_team: int = GameManager.get_scoring_team_for_goal_z(z_sign)
		var defending_team: int = MatchRules.TEAM_RED if attacking_team == MatchRules.TEAM_BLUE else MatchRules.TEAM_BLUE
		var last_team: int = -1
		if last_touch_player != null and is_instance_valid(last_touch_player) and "team" in last_touch_player:
			last_team = int(last_touch_player.team)
		if last_team == defending_team:
			var x_sign: float = 1.0 if global_position.x >= 0.0 else -1.0
			var corner_spot := Vector3(x_sign * (_get_pitch_width() * 0.5 - 0.6), BALL_RADIUS, z_sign * (half_l - 0.6))
			EventBus.set_piece_triggered.emit("CORNER", attacking_team, corner_spot)
		else:
			var gk_spot := Vector3(0.0, BALL_RADIUS, z_sign * (half_l - MatchRules.markings(half_l*2).goal_area.y + 0.25))
			EventBus.set_piece_triggered.emit("GOAL_KICK", defending_team, gk_spot)


func _record_goal_telemetry() -> void:
	last_goal_speed_kmh = clampi(roundi(velocity.length() * 3.6), 25, 145)
	if last_touch_player != null and is_instance_valid(last_touch_player):
		if last_touch_player.get("is_human") == true and ProfileManager:
			last_scorer_name = str(ProfileManager.get_active_profile().get("name", last_touch_player.name))
		else:
			last_scorer_name = str(last_touch_player.name)
	else:
		last_scorer_name = ""


# Possession is a short priority window. Between contacts the normal
# rolling, wall and drag integrator is the only thing moving the ball.
var _next_touch := 0.0
var _since_touch := 0.0

func _update_dribble(delta: float) -> void:
	var player := owner_player as PlayerController
	if player == null:
		release()
		return
	_next_touch -= delta
	_since_touch += delta
	var offset := global_position - player.global_position
	offset.y = 0
	if offset.length() > 0.94 or _since_touch > 0.52 and offset.length() > 0.64:
		release()
		return
	var speed := player.velocity.length()
	var forward := -player.global_basis.z
	var control := player.stats.get_dribble_control()
	var shield := player.pressure_side
	# Keep the ball inside the turn while the planted foot changes direction.
	var turn := clampf(1.0 - forward.dot(player._facing_dir.normalized()),0.0,1.0)
	var tight := maxf(turn,absf(shield))
	# Keep a rolling touch inside boot reach even when the stick is released at speed.
	var close_control := player.is_human and not NetworkManager.is_online()
	var finesse := close_control and speed < 5.0
	var settle := clampf(player.first_touch_left/0.32,0.0,1.0)
	var stride := 0.006 if close_control else 0.012
	var lead := forward * (0.32 + minf(speed,9.0)*stride - tight*0.055)
	lead += (player._facing_dir-forward).limit_length(1.0)*turn*control*0.04
	var reach := 0.19
	if close_control:
		# Roll to the outside foot while bracing, taper at sprint speed.
		reach += 0.065*(1.0-smoothstep(2,7,speed))
	if finesse:
		reach += 0.045*absf(shield)
		lead *= 1.0-0.08*tight
	lead -= player.global_basis.x*shield*reach*control
	lead *= 1.0-0.12*settle
	if player.crowd_pressure > 0.01:
		# Shorten forward touches without pulling the protected foot toward a marker.
		lead -= forward*lead.dot(forward)*player.crowd_pressure*(0.20+0.07*turn)
	if close_control:
		# Cushion the first step of a cut and roll with the sole during a drag.
		if not player._drag_dir.is_zero_approx():
			lead-=forward*0.09
		elif player._feint:
			lead+=player._cut*0.085*smoothstep(0.0,0.11,0.35-player._skill_dash_timer)
		elif speed<4.0:
			lead-=forward*0.035*maxf(turn,player.crowd_pressure)
	var error := lead - offset
	var urgent := (velocity-player.velocity).length() > 2.0 or error.length()>0.17
	if speed < 0.08 and velocity.length()<0.08 and error.length()<(0.055 if absf(shield)>0.3 else 0.14):
		return
	if _next_touch > 0 and not urgent:
		return
	if not player.touch_boot():
		if _since_touch > 0.48:
			release()
		return
	_since_touch = 0
	_next_touch = clampf(0.145-speed*0.007-tight*0.025,0.08,0.145)
	_next_touch *= 1.0-0.40*player.crowd_pressure
	if close_control and player._skill_dash_timer>0:
		_next_touch=minf(_next_touch,0.075)
	if finesse:
		_next_touch *= 1.0-0.24*maxf(tight,settle)
	# Each contact sets a rolling velocity. The ball remains free between steps.
	var follow := lerpf(1.018 if close_control else 1.055,0.97,turn*control)
	velocity = player.velocity * follow + (error*lerpf(13.0,10.0,turn)).limit_length(4.0)
	if speed < 0.08 and error.length()<(0.055 if absf(shield)>0.3 else 0.15):
		velocity = Vector3.ZERO
	velocity.y = 0.0


func _open_touchlines() -> bool:
	return GameManager.team_size>7 and not GameManager.is_practice_mode and not GameManager.is_penalty_shootout and not NetworkManager.is_online()

func _check_throw_in(before: Vector3) -> bool:
	var width := _get_pitch_width()*0.5
	if goal_locked or absf(global_position.x)<width+BALL_RADIUS or not _open_touchlines():
		return false
	var sign_x := signf(global_position.x)
	var dx := global_position.x-before.x
	var t := clampf((sign_x*(width+BALL_RADIUS)-before.x)/dx,0,1) if absf(dx)>0.00001 else 1.0
	var hit := before.lerp(global_position,t)
	var length := _get_pitch_length()*0.5
	if absf(hit.z)>=length+BALL_RADIUS:
		return false
	var last_team := int(last_touch_player.team) if is_instance_valid(last_touch_player) else (int(last_kicker.team) if is_instance_valid(last_kicker) else 1)
	goal_locked = true
	_finish_flight("wide")
	_shot_team = -1
	velocity = Vector3.ZERO
	release()
	EventBus.set_piece_triggered.emit("THROW_IN",1-last_team,Vector3(sign_x*width,BALL_RADIUS,clampf(hit.z,-length+0.6,length-0.6)))
	return true

func _apply_cage_wall_bounce() -> void:
	var half_w: float = _get_pitch_width() * 0.5 - 0.3
	var half_l: float = _get_pitch_length() * 0.5
	var half_goal_w: float = MatchRules.GOAL_WIDTH * 0.5

	var in_goal_mouth := _scored_inside if goal_locked else MatchRules.inside_goal_plane(global_position)

	var bounced_wall: bool = false
	# Side walls (X) - ONLY clamp to goal net width if ball is actually inside the goal mouth!
	if absf(global_position.z) > half_l and in_goal_mouth and goal_locked:
		if global_position.y>MatchRules.GOAL_HEIGHT-BALL_RADIUS:
			global_position.y = MatchRules.GOAL_HEIGHT-BALL_RADIUS
			velocity.y = -absf(velocity.y)*0.35
		var net_half_w: float = half_goal_w - BALL_RADIUS
		if global_position.x > net_half_w:
			global_position.x = net_half_w
			velocity.x = -absf(velocity.x) * 0.35
		elif global_position.x < -net_half_w:
			global_position.x = -net_half_w
			velocity.x = absf(velocity.x) * 0.35
	elif not _open_touchlines():
		if global_position.x >= half_w:
			global_position.x = half_w - 0.05
			if absf(velocity.x) > 2.0:
				bounced_wall = true
			velocity.x = -maxf(absf(velocity.x) * WALL_BOUNCE_DAMPING, 1.6)
		elif global_position.x <= -half_w:
			global_position.x = -half_w + 0.05
			if absf(velocity.x) > 2.0:
				bounced_wall = true
			velocity.x = maxf(absf(velocity.x) * WALL_BOUNCE_DAMPING, 1.6)

	# End-line open for Corners / Goal Kicks; clamp only at goal net back or far apron
	if in_goal_mouth:
		var max_z: float = _get_pitch_length() * 0.5 + GOAL_NET_DEPTH
		if absf(global_position.z)>max_z and velocity.z*global_position.z>0 and absf(velocity.z)>1.0:
			var hit := Vector3(global_position.x,global_position.y,signf(global_position.z)*max_z)
			net_contact.emit(hit,absf(velocity.z))
			AudioManager.play_contact("net",absf(velocity.z))
		if global_position.z > max_z:
			global_position.z = max_z
			velocity.z = -absf(velocity.z) * 0.2
			velocity.x *= 0.4
		elif global_position.z < -max_z:
			global_position.z = -max_z
			velocity.z = absf(velocity.z) * 0.2
			velocity.x *= 0.4
	else:
		var apron_z: float = _get_pitch_length() * 0.5 + 3.0
		if global_position.z > apron_z:
			global_position.z = apron_z
			velocity.z = -absf(velocity.z) * 0.2
		elif global_position.z < -apron_z:
			global_position.z = -apron_z
			velocity.z = absf(velocity.z) * 0.2

	if bounced_wall and AudioManager:
		AudioManager.play_bounce()


func _update_visuals(delta: float) -> void:
	if _mesh != null:
		# Follow the gloves visually without feeding animation timing into the simulation.
		_mesh.position = Vector3.ZERO
		if is_instance_valid(owner_player) and owner_player.is_gk_holding and owner_player.has_method("keeper_hand_point"):
			_mesh.global_position = owner_player.keeper_hand_point(global_position)
		var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
		var speed := horiz_vel.length()
		if speed > 0.05:
			var roll_axis := Vector3.UP.cross(horiz_vel).normalized()
			if roll_axis.length_squared() > 0.01:
				var angle := (speed * delta) / BALL_RADIUS
				_mesh.rotate(roll_axis, angle)

	if _shadow != null:
		var height := maxf(0.0, global_position.y - BALL_RADIUS)
		_shadow.position = Vector3(0.0, 0.02 - global_position.y, 0.0)
		var s := clampf(1.0 - height * 0.12, 0.45, 1.0)
		_shadow.scale = Vector3(s, 1.0, s)

	if _drop_ring != null:
		if global_position.y > 0.6:
			_drop_ring.visible = true
			_drop_ring.position = Vector3(0.0, 0.03 - global_position.y, 0.0)
			var r_scale := clampf(1.0 + (global_position.y - 0.6) * 0.22, 1.0, 2.2)
			_drop_ring.scale = Vector3(r_scale, 1.0, r_scale)
		else:
			_drop_ring.visible = false


func kick(impulse: Vector3, kicker: Node3D = null, is_power_shot: bool = false, spin: float = 0.0, shot: bool = false) -> void:
	_resolve_touch(kicker)
	if shot and is_instance_valid(kicker) and not GameManager.is_penalty_shootout:
		_shot_team = kicker.team
	strike_id += 1
	if _mesh: _mesh.position = Vector3.ZERO
	intended_receiver = null
	owner_player = null
	steal_immunity = 0.0
	last_kicker = kicker
	if kicker != null:
		last_touch_player = kicker
	pickup_cooldown = 0.22
	curve_spin = clampf(spin, -1.0, 1.0)
	velocity = impulse
	if _shot_team >= 0 and shot_released.has_connections():
		_flight = {"outcome":"unresolved"}
		shot_released.emit(kicker,_flight)
	if is_power_shot:
		_power_flash_timer = 0.45
		if _mesh != null:
			var glow_mat := StandardMaterial3D.new()
			glow_mat.albedo_color = Color(1.0, 0.72, 0.2)
			glow_mat.emission_enabled = true
			glow_mat.emission = Color(1.0, 0.45, 0.05)
			glow_mat.emission_energy_multiplier = 2.2
			glow_mat.roughness = 0.2
			_flash_ball(glow_mat)
		if _kick_particles != null:
			_kick_particles.initial_velocity_min = 4.5
			_kick_particles.initial_velocity_max = 9.0
			_kick_particles.restart()
			_kick_particles.emitting = true
	elif _kick_particles != null:
		_kick_particles.initial_velocity_min = 2.5
		_kick_particles.initial_velocity_max = 5.5
		_kick_particles.restart()
		_kick_particles.emitting = true


func claim(player: Node3D) -> bool:
	if player == null:
		return false
	if owner_player != null and owner_player != player and owner_player.get("is_gk_holding") == true:
		return false
	if pickup_cooldown > 0.0 and player == last_kicker:
		return false
	if owner_player != null and owner_player != player:
		return false

	# A received teammate pass gets one settling window, never renewed by dribble touches.
	var reception: bool = owner_player == null and player is PlayerController and player.is_human and player.role != "GK" and last_touch_player == last_kicker and last_kicker is PlayerController and last_kicker != player and last_kicker.team == player.team and not NetworkManager.is_online()
	_record_receiver(player)
	intended_receiver = null
	_resolve_touch(player)
	owner_player = player
	last_touch_player = player
	steal_immunity = 0.65
	if reception:
		player.first_touch_left = 0.32
		steal_immunity = 1.15 if GameManager.team_size <= 5 else (1.0 if GameManager.team_size == 7 else 0.80)
	curve_spin = 0.0
	_next_touch = 0.0
	_since_touch = 0.0
	velocity = Vector3.ZERO
	if player is PlayerController and not (player.role == "GK" and player._is_in_own_penalty_box()):
		velocity = player.velocity * (0.72 if reception else 0.92)
		_next_touch = 0.02 if reception else 0.05

	return true


func force_claim(player: Node3D) -> bool:
	if player == null or steal_immunity > 0.0:
		return false
	if owner_player != null and owner_player != player and owner_player.get("is_gk_holding") == true:
		return false
	_record_receiver(player)
	intended_receiver = null
	_resolve_touch(player)
	owner_player = player
	_next_touch = 0.0
	_since_touch = 0.0
	last_kicker = player
	last_touch_player = player
	pickup_cooldown = 0.25
	steal_immunity = 0.65
	curve_spin = 0.0
	velocity = Vector3.ZERO
	return true


func release() -> void:
	owner_player = null


func reset_to_center() -> void:
	_finish_flight("reset")
	restart_frozen = false
	_shot_team = -1
	if _mesh: _mesh.position = Vector3.ZERO
	intended_receiver = null
	owner_player = null
	last_kicker = null
	last_touch_player = null
	pickup_cooldown = 0.0
	steal_immunity = 0.0
	curve_spin = 0.0
	goal_locked = false
	_crossing = Vector3.ZERO
	_scored_inside = false
	velocity = Vector3.ZERO
	global_position = Vector3(0.0, BALL_RADIUS, 0.0)
	_net_target_pos = global_position


func get_net_state() -> Dictionary:
	var owner_slot: int = -1
	if owner_player != null and is_instance_valid(owner_player) and "net_slot_id" in owner_player:
		owner_slot = int(owner_player.net_slot_id)
	return {
		"p": global_position,
		"v": velocity,
		"o": owner_slot,
	}


func apply_net_state(state: Dictionary) -> void:
	var target_pos: Vector3 = state.get("p", global_position)
	_net_target_pos = target_pos
	_net_age=0
	_net_velocity=state.get("v",Vector3.ZERO)
	_net_velocity.y=0
	velocity = state.get("v", Vector3.ZERO)
	if global_position.distance_to(target_pos) > 4.0:
		global_position = target_pos
