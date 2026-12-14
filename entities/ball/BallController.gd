class_name BallController
extends Node3D

const GRAVITY: float = -18.0
const BALL_RADIUS: float = 0.13
const GROUND_FRICTION: float = 2.6
const AIR_DRAG: float = 0.25
const BOUNCE_DAMPING: float = 0.58
const WALL_BOUNCE_DAMPING: float = 0.72
const GOAL_NET_DEPTH: float = 2.0

var velocity: Vector3 = Vector3.ZERO
var owner_player: Node3D = null
var last_kicker: Node3D = null
var last_touch_player: Node3D = null
var all_players_ref: Array = []
var pickup_cooldown: float = 0.0
var steal_immunity: float = 0.0
var curve_spin: float = 0.0
var goal_locked: bool = false
var is_remote_client: bool = false
var last_goal_speed_kmh: int = 0
var last_scorer_name: String = ""

var _dribble_phase: float = 0.0
var _stall_timer: float = 0.0
var _stall_anchor: Vector3 = Vector3.ZERO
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


func _physics_process(delta: float) -> void:
	if _power_flash_timer > 0.0:
		_power_flash_timer = maxf(0.0, _power_flash_timer - delta)
		if _power_flash_timer <= 0.0:
			_apply_ball_cosmetic()

	if is_remote_client:
		global_position = global_position.lerp(_net_target_pos, clampf(18.0 * delta, 0.0, 1.0))
		_update_visuals(delta)
		return

	if pickup_cooldown > 0.0:
		pickup_cooldown = maxf(0.0, pickup_cooldown - delta)
	if steal_immunity > 0.0:
		steal_immunity = maxf(0.0, steal_immunity - delta)

	if owner_player != null:
		if not is_instance_valid(owner_player):
			owner_player = null
		else:
			_update_dribble(delta)
			_check_goal_scored()
			_check_deadlock_failsafe(delta)
			_update_visuals(delta)
			return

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

	global_position += velocity * delta

	# Ground bounce
	if global_position.y < BALL_RADIUS:
		global_position.y = BALL_RADIUS
		if velocity.y < -1.2:
			velocity.y = -velocity.y * BOUNCE_DAMPING
		else:
			velocity.y = 0.0

	_check_goal_scored()
	_apply_cage_wall_bounce()
	_check_deadlock_failsafe(delta)
	_update_visuals(delta)


func _check_goal_scored() -> void:
	if goal_locked:
		return
	var strict_goal_half_w: float = MatchRules.GOAL_WIDTH * 0.5 - BALL_RADIUS
	var half_l: float = _get_pitch_length() * 0.5
	if absf(global_position.z) > half_l:
		if absf(global_position.x) < strict_goal_half_w and global_position.y < MatchRules.GOAL_HEIGHT:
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
			var gk_spot := Vector3(0.0, BALL_RADIUS, z_sign * (half_l - 3.5))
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


func _check_deadlock_failsafe(delta: float) -> void:
	if goal_locked or not GameManager.is_match_active:
		_stall_timer = 0.0
		_stall_anchor = global_position
		return
	if owner_player != null and owner_player is PlayerController and (owner_player as PlayerController).is_gk_holding:
		_stall_timer = 0.0
		_stall_anchor = global_position
		return

	var moved := Vector2(global_position.x - _stall_anchor.x, global_position.z - _stall_anchor.z).length()
	if moved >= 0.4:
		_stall_anchor = global_position
		_stall_timer = 0.0
		return

	_stall_timer += delta
	if _stall_timer < 1.0:
		return

	var has_blue: bool = false
	var has_red: bool = false
	var owner_team: int = -1
	if owner_player != null and owner_player is PlayerController:
		owner_team = (owner_player as PlayerController).team

	var opponent_nearby: bool = false
	for node in all_players_ref:
		if not is_instance_valid(node) or not (node is PlayerController):
			continue
		var p: PlayerController = node as PlayerController
		var d := Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length()
		if d <= 1.6:
			if p.team == MatchRules.TEAM_BLUE:
				has_blue = true
			else:
				has_red = true
			if owner_team != -1 and p.team != owner_team:
				opponent_nearby = true

	if opponent_nearby or (has_blue and has_red):
		var to_center := Vector3(-global_position.x, 0.0, -global_position.z)
		if to_center.length_squared() < 0.01:
			to_center = Vector3(1.0, 0.0, 0.0)
		release()
		kick(to_center.normalized() * 6.0 + Vector3(0.0, 1.0, 0.0), null)
		pickup_cooldown = 0.25
		_stall_timer = 0.0
		_stall_anchor = global_position


func _update_dribble(delta: float) -> void:
	var forward: Vector3 = -owner_player.global_transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = Vector3.FORWARD
	else:
		forward = forward.normalized()

	var owner_speed: float = 0.0
	if owner_player is CharacterBody3D:
		var body_vel: Vector3 = (owner_player as CharacterBody3D).velocity
		owner_speed = Vector2(body_vel.x, body_vel.z).length()

	var is_held_by_gk: bool = owner_player is PlayerController and (owner_player as PlayerController).is_gk_holding
	var target_pos: Vector3
	if is_held_by_gk:
		target_pos = owner_player.global_position + forward * 0.52
		target_pos.y = 1.15
	else:
		_dribble_phase += delta * (4.0 + owner_speed * 2.2)
		var bob_offset: float = absf(sin(_dribble_phase)) * 0.045 * clampf(owner_speed / 5.0, 0.0, 1.0)
		target_pos = owner_player.global_position + forward * 0.56
		var max_dribble_x: float = _get_pitch_width() * 0.5 - 0.8
		var max_dribble_z: float = _get_pitch_length() * 0.5 - 0.8
		target_pos.x = clampf(target_pos.x, -max_dribble_x, max_dribble_x)
		if absf(target_pos.x) >= MatchRules.GOAL_WIDTH * 0.5:
			target_pos.z = clampf(target_pos.z, -max_dribble_z, max_dribble_z)
		else:
			target_pos.z = clampf(target_pos.z, -(_get_pitch_length() * 0.5 + 0.5), _get_pitch_length() * 0.5 + 0.5)
		target_pos.y = BALL_RADIUS + bob_offset

	var prev_pos: Vector3 = global_position
	global_position = global_position.lerp(target_pos, clampf(delta * 20.0, 0.0, 1.0))
	if delta > 0.0001:
		velocity = (global_position - prev_pos) / delta


func _apply_cage_wall_bounce() -> void:
	var half_w: float = _get_pitch_width() * 0.5 - 0.3
	var half_l: float = _get_pitch_length() * 0.5
	var half_goal_w: float = MatchRules.GOAL_WIDTH * 0.5

	var in_goal_mouth: bool = absf(global_position.x) < half_goal_w and global_position.y < MatchRules.GOAL_HEIGHT

	var bounced_wall: bool = false
	# Side walls (X) — ONLY clamp to goal net width if ball is actually inside the goal mouth!
	if absf(global_position.z) > half_l and in_goal_mouth:
		var net_half_w: float = half_goal_w - BALL_RADIUS
		if global_position.x > net_half_w:
			global_position.x = net_half_w
			velocity.x = -absf(velocity.x) * 0.35
		elif global_position.x < -net_half_w:
			global_position.x = -net_half_w
			velocity.x = absf(velocity.x) * 0.35
	else:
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


func kick(impulse: Vector3, kicker: Node3D = null, is_power_shot: bool = false, spin: float = 0.0) -> void:
	owner_player = null
	last_kicker = kicker
	if kicker != null:
		last_touch_player = kicker
	pickup_cooldown = 0.22
	curve_spin = clampf(spin, -1.0, 1.0)
	velocity = impulse
	if is_power_shot:
		_power_flash_timer = 0.45
		if _mesh != null:
			var glow_mat := StandardMaterial3D.new()
			glow_mat.albedo_color = Color(1.0, 0.72, 0.2)
			glow_mat.emission_enabled = true
			glow_mat.emission = Color(1.0, 0.45, 0.05)
			glow_mat.emission_energy_multiplier = 2.2
			glow_mat.roughness = 0.2
			_mesh.set_surface_override_material(0, glow_mat)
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
	var incoming_speed: float = velocity.length()
	owner_player = player
	last_touch_player = player
	steal_immunity = 0.65
	curve_spin = 0.0
	if incoming_speed > 10.0 and player is PlayerController and not (player.role == "GK" and player._is_in_own_penalty_box()):
		var p: PlayerController = player as PlayerController
		var drib_norm: float = clampf(float(p.stats.dribble - 1) / 98.0, 0.0, 1.0) if p.stats != null else 0.5
		var cushion_dist: float = lerpf(0.62, 0.24, drib_norm)
		var fwd := -p.global_transform.basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.01:
			global_position += fwd.normalized() * cushion_dist
	velocity = Vector3.ZERO
	return true


func force_claim(player: Node3D) -> bool:
	if player == null or steal_immunity > 0.0:
		return false
	if owner_player != null and owner_player != player and owner_player.get("is_gk_holding") == true:
		return false
	owner_player = player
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
	owner_player = null
	last_kicker = null
	last_touch_player = null
	pickup_cooldown = 0.0
	steal_immunity = 0.0
	curve_spin = 0.0
	goal_locked = false
	_stall_timer = 0.0
	velocity = Vector3.ZERO
	global_position = Vector3(0.0, BALL_RADIUS, 0.0)
	_stall_anchor = global_position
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
	velocity = state.get("v", Vector3.ZERO)
	if global_position.distance_to(target_pos) > 4.0:
		global_position = target_pos
