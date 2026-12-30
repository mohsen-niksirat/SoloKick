class_name PlayerController
extends CharacterBody3D

const Studio = preload("res://core/PlayerStudio.gd")
const DEFAULT_MODEL_PATH: String = "res://assets/models/skins/striker_001.glb"
static var _shared_shadow_tex: ImageTexture = null
var _foul_cooldown := 0.0
var pressure_side := 0.0
var first_touch_left := 0.0
var crowd_pressure := 0.0
var _drag_dir := Vector3.ZERO
var _feint := false
var _cut := Vector3.ZERO
var _bank := 0.0

@export var team: int = 0
@export var role: String = "MID"
var sub_role: String = ""
@export var is_human: bool = false
@export var stats: PlayerStats = null

var kit_materials: Dictionary = {}
var spawn_models: Variant = null
var current_stamina: float = 100.0
var ball_ref: BallController = null
var all_players_ref: Array = []
var is_gk_holding: bool = false
var gk_hold_timer: float = 0.0
var is_on_fire: bool = false
var on_fire_timer: float = 0.0
var net_slot_id: int = -1
var peer_owner_id: int = 0
var is_remote_client: bool = false

var _tackle_timer: float = 0.0
var _tackle_cooldown: float = 0.0
var _tackle_dir: Vector3 = Vector3.FORWARD
var _call_pass_cooldown: float = 0.0
var _facing_dir: Vector3 = Vector3.FORWARD
var keeper_recovery := 0.0
var _high_reach := 0.0
var _jump_lock := 0.0
var _save_height := 0.8
var _save_point := Vector3.ZERO
var _throw_time := 0.0
var _throw_dir := Vector3.ZERO
var _gk_dive_timer: float = 0.0
var _gk_dive_cooldown: float = 0.0
var _gk_dive_dir_x: float = 0.0
var _gk_dive_target_x: float = 0.0
var _buffered_aim := Vector3.FORWARD
var _shoot_buffer_timer: float = 0.0
var _buffered_shoot_power: float = 1.0
var _skill_dash_timer: float = 0.0
var _skill_dash_cooldown: float = 0.0
var _net_age := 0.0
var _net_velocity := Vector3.ZERO
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_rot_y: float = 0.0
var _run_phase: float = 0.0
var _kick_anim_timer: float = 0.0
var _volley_anim_timer: float = 0.0
var _header_timer: float = 0.0
var _celebrate_timer: float = 0.0
var _motion := preload("res://entities/player/CelebrationMotion.gd").new()
var _prev_pos: Vector3 = Vector3.ZERO
var _appearance_applied: bool = false
var _loaded_model_path: String = ""
var _model_root: Node3D = null
var _anim_player: AnimationPlayer = null
var _anim_idle: String = ""
var _anim_walk: String = ""
var _anim_run: String = ""
var _anim_kick: String = ""
var _skeleton: Skeleton3D = null
var _head_attach: BoneAttachment3D = null
var _spine_attach: BoneAttachment3D = null
var _last_dna: Dictionary = {}
var _dust_particles: CPUParticles3D = null
var _pass_target_ring: MeshInstance3D = null

@onready var _visuals: Node3D = $VisualRoot
@onready var _torso: MeshInstance3D = $VisualRoot/Torso
@onready var _left_arm: Node3D = $VisualRoot/LeftArm
@onready var _right_arm: Node3D = $VisualRoot/RightArm
@onready var _left_leg: Node3D = $VisualRoot/LeftLeg
@onready var _right_leg: Node3D = $VisualRoot/RightLeg
@onready var _indicator_ring: MeshInstance3D = $IndicatorRing


func _ready() -> void:
	if stats == null:
		stats = PlayerStats.new()
	if not is_in_group("players"):
		add_to_group("players")
	_net_target_pos = global_position
	_net_target_rot_y = rotation.y
	_prev_pos = global_position
	_setup_dust_particles()
	_setup_pass_target_ring()
	apply_visual_setup()
	if not is_human and not _appearance_applied:
		apply_appearance(_generate_random_bot_dna())


func _setup_dust_particles() -> void:
	_dust_particles = CPUParticles3D.new()
	_dust_particles.name = "TurfDust"
	_dust_particles.position = Vector3(0.0, 0.08, 0.18)
	_dust_particles.emitting = false
	_dust_particles.amount = 8
	_dust_particles.lifetime = 0.28
	_dust_particles.direction = Vector3(0.0, 0.6, 1.0)
	_dust_particles.spread = 40.0
	_dust_particles.gravity = Vector3(0.0, -3.0, 0.0)
	_dust_particles.initial_velocity_min = 0.8
	_dust_particles.initial_velocity_max = 2.0
	var p_mesh := BoxMesh.new()
	p_mesh.size = Vector3(0.07, 0.07, 0.07)
	var p_mat := StandardMaterial3D.new()
	p_mat.albedo_color = Color(0.88, 0.96, 0.82, 0.65)
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mesh.material = p_mat
	_dust_particles.mesh = p_mesh
	add_child(_dust_particles)


func _setup_pass_target_ring() -> void:
	_pass_target_ring = MeshInstance3D.new()
	_pass_target_ring.name = "PassTargetRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.44
	torus.outer_radius = 0.54
	torus.rings = 16
	torus.ring_segments = 6
	_pass_target_ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 1.0, 0.25, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.45, 0.95, 0.15)
	mat.emission_energy_multiplier = 1.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pass_target_ring.material_override = mat
	_pass_target_ring.position = Vector3(0.0, 0.04, 0.0)
	_pass_target_ring.visible = false
	add_child(_pass_target_ring)


func set_pass_target_highlighted(active: bool) -> void:
	if _pass_target_ring != null:
		_pass_target_ring.visible = active and not is_human


func find_best_pass_target(aim_dir: Vector3) -> Node3D:
	var flat_aim := Vector3(aim_dir.x, 0.0, aim_dir.z)
	var pass_dir := flat_aim.normalized() if flat_aim.length_squared() > 0.05 else _facing_dir
	return _find_best_teammate(pass_dir)


const DistanceKit = preload("res://entities/player/DistanceKit.gd")
var _proxy: DistanceKit
var _simplified := false

func set_distant(enabled: bool) -> void:
	if enabled == _simplified:
		return
	if enabled and not _proxy:
		_proxy = DistanceKit.new()
		_visuals.add_child(_proxy)
		_proxy.setup(self)
	_simplified = enabled
	if enabled and _dust_particles:
		_dust_particles.emitting = false
	_proxy.visible = enabled
	_model_root.visible = not enabled
	_anim_player.active = not enabled
	if _boot:
		_boot.active = not enabled
	if enabled:
		_proxy.elapsed = 1.0

func _process(delta: float) -> void:
	update_detail(delta)


func update_detail(delta: float) -> void:
	if not _model_root or not _anim_player or not ball_ref:
		return
	var level := GameManager.graphics_level
	var use_proxy := level <= GameManager.Graphics.LOW and not is_human and not GameManager.replay_active and _celebrate_timer <= 0 and _gk_dive_timer <= 0 and not is_gk_holding
	if use_proxy:
		var cam := get_viewport().get_camera_3d()
		var limit := (7.0 if level == GameManager.Graphics.LITE else 16.0) + (0.0 if _simplified else 2.0)
		var reach := 2.3 if _simplified else 3.5
		use_proxy = cam != null and global_position.distance_squared_to(cam.global_position)>limit*limit and global_position.distance_squared_to(ball_ref.global_position)>reach*reach
	set_distant(use_proxy)
	if _simplified:
		_proxy.elapsed += delta
		if _proxy.elapsed >= 0.065:
			# Spread the first updates across the roster. Skip work outside the camera.
			_proxy.elapsed = (net_slot_id % 4)*0.016 if _proxy.elapsed >= 1.0 else fmod(_proxy.elapsed,0.065)
			var view := get_viewport().get_camera_3d()
			if _proxy._pose_id >= 0 and view and not view.is_position_in_frustum(global_position + Vector3.UP) and not view.is_position_in_frustum(global_position):
				return
			_proxy.pose(_boot.phase if _boot else _run_phase,velocity.length())

func _physics_process(delta: float) -> void:
	if is_remote_client:
		_net_age=minf(_net_age+delta,0.04)
		var target := _net_target_pos
		if NetworkManager.lan_playing and GameManager.is_match_active:
			target+=_net_velocity*_net_age
		global_position = global_position.lerp(target,1.0-exp(-24.0*delta))
		rotation.y = lerp_angle(rotation.y, _net_target_rot_y, clampf(18.0 * delta, 0.0, 1.0))

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_remote_client and delta > 0.0001:
		var disp := global_position - _prev_pos
		horiz_speed = Vector2(disp.x, disp.z).length() / delta
	_prev_pos = global_position
	_update_procedural_anim(delta, horiz_speed)


func trigger_celebration(duration: float = 1.4, style: String = "") -> void:
	if _visuals == null:
		return
	stop_celebration()
	if style.is_empty():
		style = str(ProfileManager.inventory.get("celebration", "SiuJump")) if is_human else "SiuJump"
	_motion.start(_visuals, _skeleton, _anim_player, style, duration)
	_celebrate_timer = _motion.duration


func stop_celebration() -> void:
	if _celebrate_timer > 0.0:
		_motion.finish(_visuals)
		_celebrate_timer = 0.0


var _football_clip := ""
var _football_left := 0.0

func _has_keeper_motion() -> bool:
	return role=="GK" and _anim_player!=null and _anim_player.has_animation_library("GK")

func _keeper_action(key: String, offset: float = 0.0) -> void:
	if _has_keeper_motion():
		_start_football_clip(key,offset,"GK/")

func anticipate_save(height: float, speed: float, arrival: float, lateral: float) -> void:
	if not _has_keeper_motion() or _gk_dive_timer>0 or is_gk_holding or keeper_recovery>0:
		return
	if _football_left>0 and _football_clip.begins_with("GK/"):
		return
	var key := "Chest"
	var contact := 0.15
	if height>1.72:
		key = "Punch" if speed>16 else "High"
		contact = 0.09 if key=="Punch" else 0.27
	elif height<0.76 and speed>16:
		key = "BlockL" if lateral*global_basis.x.x<0 else "BlockR"
		contact = 0.18
	elif height<0.48:
		key = "Gather"
		contact = 0.22
	elif height<1.05:
		key = "Waist"
		contact = 0.19
	if arrival<=contact+0.04:
		_keeper_action(key,maxf(0.0,contact-arrival))

func prepare_distribution(receiver: Node3D, until_release: float) -> void:
	if not _has_keeper_motion() or not is_gk_holding:
		return
	var key := "Punt" if receiver==null else ("Roll" if pass_route(receiver).length()<19 else "Throw")
	var release := 0.30 if key=="Punt" else 0.26
	if until_release<=release and (_football_clip!="GK/"+key or _football_left<=0):
		_keeper_action(key,maxf(0,release-until_release))

func keeper_hand_point(fallback: Vector3) -> Vector3:
	if not _has_keeper_motion() or not _anim_player.current_animation.begins_with("GK/") or not is_instance_valid(_boot) or _boot.arms.size()<2:
		return fallback
	var left := _skeleton.get_bone_global_pose(_boot.arms[0][2]).origin
	var right := _skeleton.get_bone_global_pose(_boot.arms[1][2]).origin
	var grip := (left+right)*0.5
	if _anim_player.current_animation in ["GK/Roll","GK/Throw"]:
		grip = right
	var centre := _skeleton.to_global(grip)-global_basis.z*0.085
	return centre if centre.is_finite() else fallback

func _start_football_clip(key: String, offset := 0.0, library := "SK/") -> void:
	_football_left = 0.0
	_football_clip = ""
	if not _anim_player or not _anim_player.has_animation(library+key):
		return
	_football_clip = library+key
	_football_left = _anim_player.get_animation(_football_clip).length-offset
	_anim_player.speed_scale = 1.0
	if _anim_player.current_animation!=_football_clip:
		_anim_player.play(_football_clip,0.055)
	_anim_player.seek(offset,true)

func _update_procedural_anim(delta: float, horiz_speed: float) -> void:
	_football_left = maxf(0,_football_left-delta)
	if _celebrate_timer>0 or (_throw_time>0 and not _football_clip.begins_with("GK/")) or (_football_clip=="SK/Scissor" and _football_left<0.65 and horiz_speed>2.0):
		_football_left = 0
	# For a hidden outfield rig, maintain the gait clock used by the proxy and replay.
	# Active strikes, traps, headers and tackles still advance on the full path.
	if _simplified and role != "GK" and _football_left <= 0 and _celebrate_timer <= 0 and _header_timer <= 0 and _kick_anim_timer <= 0 and _contact_time <= 0 and _volley_anim_timer <= 0 and _tackle_timer <= 0 and _skill_dash_timer <= 0 and _action == "" and is_instance_valid(_boot):
		_boot.phase += delta * clampf(horiz_speed*2.0,5.0,15.0)
		_boot.stride = lerpf(_boot.stride,clampf(horiz_speed/4.0,0,1),1-exp(-14*delta))
		_boot.brace = pressure_side
		_boot.lunge = 0
		_boot.strike = 0
		return
	var special := _football_left>0
	var native_keeper := _has_keeper_motion() and _celebrate_timer<=0
	var keeper_action := native_keeper and special and _football_clip.begins_with("GK/")
	var carry := horiz_speed>0.55 and ball_ref!=null and ball_ref.owner_player==self and not is_gk_holding
	var back := horiz_speed>0.65 and velocity.dot(global_basis.z)>horiz_speed*0.65
	var locomotion := ""
	if _anim_player and _anim_player.has_animation_library("SK") and _kick_anim_timer<=0 and _header_timer<=0 and _tackle_timer<=0 and not is_gk_holding:
		locomotion = "SK/Back" if back else ("SK/Carry" if carry else "")
	if native_keeper and not special and _action=="" and _kick_anim_timer<=0 and _tackle_timer<=0:
		var side_speed := velocity.dot(global_basis.x)
		if is_gk_holding:
			locomotion = "GK/Hold"
		elif horiz_speed<0.46:
			locomotion = "GK/Ready"
		elif absf(side_speed)>horiz_speed*0.60:
			locomotion = "GK/StepL" if side_speed<0 else "GK/StepR"
	if is_instance_valid(_boot):
		_boot.enabled_pose = not special and locomotion=="" and _celebrate_timer <= 0 and _gk_dive_timer <= 0 and not is_gk_holding
		_boot.phase += delta * clampf(horiz_speed*2.0,5.0,15.0)
		_boot.brace = pressure_side
		_boot.stride = lerpf(_boot.stride,clampf(horiz_speed/4.0,0,1),1-exp(-14*delta))
		_boot.lunge = clampf(_tackle_timer*6 + _skill_dash_timer*3,0,1)
		_boot.strike = _strike_strength*sin(PI*clampf(_kick_anim_timer/_strike_duration,0,1))
	if _contact_time > 0 and is_instance_valid(_boot):
		_contact_time = maxf(0, _contact_time - delta)
		_boot.weight = smoothstep(0.0, 0.085, _contact_time)
	if _kick_anim_timer > 0.0:
		_kick_anim_timer = maxf(0.0, _kick_anim_timer - delta)
	if _volley_anim_timer > 0.0:
		_volley_anim_timer = maxf(0.0, _volley_anim_timer - delta)
	if _header_timer > 0.0:
		_header_timer = maxf(0.0, _header_timer - delta)
		if _visuals != null:
			_visuals.position.y = sin((_header_timer / 0.35) * PI) * 0.42
			_visuals.rotation.x = -0.22 * sin((_header_timer / 0.35) * PI)

	if _dust_particles != null:
		_dust_particles.emitting = not _simplified and (horiz_speed > 6.6 or _skill_dash_timer > 0.0) and not is_remote_client
	if _simplified and role != "GK" and not special and _celebrate_timer <= 0 and _header_timer <= 0:
		return

	if _visuals == null:
		return

	if is_instance_valid(_boot):
		_boot.keeper = not keeper_action and not locomotion.begins_with("GK/") and role == "GK" and _celebrate_timer <= 0 and _action == "" and (_kick_anim_timer<=0 or _throw_time>0)
	if _celebrate_timer > 0.0:
		if delta >= _celebrate_timer:
			stop_celebration()
		else:
			_celebrate_timer -= delta
			_motion.pose(_visuals, 1.0 - _celebrate_timer / _motion.duration)
		return

	if role == "GK":
		_keeper_pose(delta)
	if _anim_player != null:
		if role != "GK":
			var target_z_tilt: float = deg_to_rad(42.0) if _volley_anim_timer > 0.0 and _football_left<=0 else _bank
			_visuals.rotation.z = lerpf(_visuals.rotation.z, target_z_tilt, clampf(delta * 16.0, 0.0, 1.0))
			var lean: float = -0.115*smoothstep(2.4,8.4,horiz_speed)
			if back:
				lean*= -0.42
			if carry:
				lean-=0.035
			_visuals.rotation.x = lerpf(_visuals.rotation.x, lean, 1.0-exp(-12.0*delta))

		var desired_anim: String = _anim_idle
		var desired_speed: float = 1.0
		if special:
			desired_anim = _football_clip
		elif locomotion!="":
			desired_anim = locomotion
			desired_speed = clampf(horiz_speed/(3.4 if back else 5.4),0.60,1.42)
			if locomotion.begins_with("GK/"):
				desired_speed = clampf(horiz_speed/2.36,0.62,1.65) if locomotion.begins_with("GK/Step") else 1.0
		elif _kick_anim_timer > 0.0 and _anim_kick != "" and _throw_time <= 0 and not is_gk_holding:
			desired_anim = _anim_kick
			desired_speed = 1.4
			if _is_pro() and _strike_strength > 0:
				desired_anim = _pro_clip
				desired_speed = _anim_player.get_animation(desired_anim).length / _strike_duration
			elif _is_striker() and _strike_strength > 0:
				desired_anim = _strike_clip
				desired_speed = _anim_player.get_animation(desired_anim).length / _strike_duration
		elif horiz_speed > (3.65 if _anim_player.current_animation == _anim_run else 4.35) and _anim_run != "":
			desired_anim = _anim_run
			desired_speed = clampf(horiz_speed / 5.5, 0.85, 1.5)
		elif horiz_speed > 0.35 and _anim_walk != "":
			desired_anim = _anim_walk
			desired_speed = clampf(horiz_speed / 2.6, 0.75, 1.85)
		elif horiz_speed > 0.35 and _anim_run != "":
			desired_anim = _anim_run
			desired_speed = clampf(horiz_speed / 4.5, 0.65, 1.4)
		elif desired_anim == "" and _anim_walk != "":
			desired_anim = _anim_walk
			desired_speed = 0.0

		if desired_anim != "" and _anim_player.current_animation != desired_anim:
			var impact:=_kick_anim_timer>0 or special
			var blend_time:=0.055 if impact else lerpf(0.19,0.105,smoothstep(1.0,7.0,horiz_speed))
			_anim_player.play(desired_anim,blend_time)
		_anim_player.speed_scale = 1.0 if special else lerpf(_anim_player.speed_scale, desired_speed, 1.0 - exp(-14.0 * delta))
		return

	# Static .glb fallback (e.g. mbappe_player.glb, low_poly_soccer_player.glb): lively procedural hop/lean/kick tilt
	if _model_root != null:
		var s_blend: float = clampf(delta * 16.0, 0.0, 1.0)
		if _gk_dive_timer > 0.0:
			_visuals.rotation.z = lerpf(_visuals.rotation.z, -_gk_dive_dir_x * deg_to_rad(65.0), s_blend)
			_visuals.rotation.x = lerpf(_visuals.rotation.x, 0.0, s_blend)
			_visuals.position.y = lerpf(_visuals.position.y, 0.0, s_blend)
		elif _kick_anim_timer > 0.0:
			_visuals.rotation.x = lerpf(_visuals.rotation.x, -0.26, s_blend)
			_visuals.position.y = lerpf(_visuals.position.y, 0.06, s_blend)
		elif _tackle_timer > 0.0:
			_visuals.rotation.x = lerpf(_visuals.rotation.x, 0.32, s_blend)
			_visuals.position.y = lerpf(_visuals.position.y, -0.18, s_blend)
		elif horiz_speed > 0.35:
			_run_phase += delta * (1.5 + horiz_speed * 1.25)
			_visuals.position.y = lerpf(_visuals.position.y, absf(sin(_run_phase)) * 0.08, s_blend)
			_visuals.rotation.x = lerpf(_visuals.rotation.x, -0.14 if horiz_speed > 6.5 else -0.07, s_blend)
			_visuals.rotation.z = lerpf(_visuals.rotation.z, sin(_run_phase) * 0.07, s_blend)
		else:
			var t_z: float = deg_to_rad(42.0) if _volley_anim_timer > 0.0 else 0.0
			_visuals.position.y = lerpf(_visuals.position.y, 0.0, s_blend)
			_visuals.rotation.x = lerpf(_visuals.rotation.x, 0.0, s_blend)
			_visuals.rotation.z = lerpf(_visuals.rotation.z, t_z, s_blend)
		return

	if _gk_dive_timer > 0.0:
		_visuals.rotation.z = lerpf(_visuals.rotation.z, -_gk_dive_dir_x * deg_to_rad(65.0), clampf(delta * 16.0, 0.0, 1.0))
		_visuals.rotation.x = lerpf(_visuals.rotation.x, 0.0, clampf(delta * 12.0, 0.0, 1.0))
		if _left_arm != null:
			_left_arm.rotation.z = lerpf(_left_arm.rotation.z, -1.2, clampf(delta * 16.0, 0.0, 1.0))
			_left_arm.rotation.x = lerpf(_left_arm.rotation.x, -1.1, clampf(delta * 16.0, 0.0, 1.0))
		if _right_arm != null:
			_right_arm.rotation.z = lerpf(_right_arm.rotation.z, 1.2, clampf(delta * 16.0, 0.0, 1.0))
			_right_arm.rotation.x = lerpf(_right_arm.rotation.x, -1.1, clampf(delta * 16.0, 0.0, 1.0))
		return

	var target_z_tilt: float = deg_to_rad(42.0) if _volley_anim_timer > 0.0 and _football_left<=0 else _bank
	_visuals.rotation.z = lerpf(_visuals.rotation.z, target_z_tilt, clampf(delta * 16.0, 0.0, 1.0))

	var target_lean: float = 0.0
	var leg_l_x: float = 0.0
	var leg_r_x: float = 0.0
	var arm_l_x: float = 0.0
	var arm_r_x: float = 0.0

	if horiz_speed > 0.35:
		_run_phase += delta * (1.2 + horiz_speed * 1.15)
		var swing: float = sin(_run_phase) * clampf(horiz_speed / 8.0, 0.18, 0.58)
		leg_l_x = swing
		leg_r_x = -swing
		arm_l_x = -swing * 0.75
		arm_r_x = swing * 0.75
		target_lean = -0.14 if horiz_speed > 6.8 else -0.06

	if _kick_anim_timer > 0.0:
		leg_r_x = 0.95
		arm_l_x = 0.45
		arm_r_x = -0.45

	var blend: float = clampf(delta * 18.0, 0.0, 1.0)
	var target_bob: float = absf(sin(_run_phase)) * 0.045 if horiz_speed > 0.35 else 0.0
	_visuals.position.y = lerpf(_visuals.position.y, target_bob, blend)
	_visuals.rotation.x = lerpf(_visuals.rotation.x, target_lean, blend)
	if _torso != null:
		var target_twist: float = sin(_run_phase) * 0.09 if horiz_speed > 0.35 else 0.0
		_torso.rotation.y = lerpf(_torso.rotation.y, target_twist, blend)
	if _left_leg != null:
		_left_leg.rotation.x = lerpf(_left_leg.rotation.x, leg_l_x, blend)
	if _right_leg != null:
		_right_leg.rotation.x = lerpf(_right_leg.rotation.x, leg_r_x, blend)
	if _left_arm != null:
		_left_arm.rotation.x = lerpf(_left_arm.rotation.x, arm_l_x, blend)
		_left_arm.rotation.z = lerpf(_left_arm.rotation.z, 0.0, blend)
	if _right_arm != null:
		_right_arm.rotation.x = lerpf(_right_arm.rotation.x, arm_r_x, blend)
		_right_arm.rotation.z = lerpf(_right_arm.rotation.z, 0.0, blend)


func get_net_state() -> Dictionary:
	return {
		"p": global_position,
		"ry": rotation.y,
		"v": velocity,
		"st": current_stamina,
		"gk": is_gk_holding,
	}


func apply_net_state(state: Dictionary) -> void:
	var target_pos: Vector3 = state.get("p", global_position)
	_net_target_pos = target_pos
	_net_age=0
	_net_velocity=state.get("v",Vector3.ZERO)
	_net_velocity.y=0
	_net_target_rot_y = float(state.get("ry", rotation.y))
	current_stamina = float(state.get("st", current_stamina))
	is_gk_holding = bool(state.get("gk", is_gk_holding))
	if global_position.distance_to(target_pos) > 4.0:
		global_position = target_pos
		rotation.y = _net_target_rot_y


static func _get_soft_shadow_texture() -> ImageTexture:
	if _shared_shadow_tex != null:
		return _shared_shadow_tex
	var size := 48
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var dx := (float(x) - size * 0.5) / (size * 0.5)
			var dy := (float(y) - size * 0.5) / (size * 0.5)
			var d := sqrt(dx * dx + dy * dy)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * 0.52
			img.set_pixel(x, y, Color(0.0, 0.0, 0.0, a))
	_shared_shadow_tex = ImageTexture.create_from_image(img)
	return _shared_shadow_tex


static func _pattern_to_mode(pattern_name: String) -> int:
	match pattern_name.to_lower():
		"stripes":
			return 1
		"hoops":
			return 2
		"sash":
			return 3
		"half":
			return 4
		_:
			return 0


func apply_visual_setup() -> void:
	var primary_col := Color(0.14, 0.44, 0.95)
	var secondary_col := Color(0.96, 0.96, 0.96)
	var shorts_col := Color(0.96, 0.96, 0.96)
	var socks_col := Color(0.96, 0.96, 0.96)
	var is_striped: bool = false
	var pattern_mode: int = 0

	if team == MatchRules.TEAM_BLUE:
		if role == "GK":
			primary_col = Color(0.10, 0.72, 0.85)
			shorts_col = Color(0.12, 0.16, 0.22)
		elif EconomyGateway:
			var pal: Dictionary = EconomyGateway.get_active_kit_palette() if EconomyGateway.has_method("get_active_kit_palette") else EconomyGateway.get_kit_palette(EconomyGateway.get_equipped_kit())
			primary_col = pal.get("primary", primary_col)
			secondary_col = pal.get("secondary", secondary_col)
			shorts_col = pal.get("shorts", shorts_col)
			socks_col = pal.get("socks", socks_col)
			is_striped = bool(pal.get("striped", false))
			pattern_mode = _pattern_to_mode(str(pal.get("pattern", "stripes" if is_striped else "solid")))
	else:
		primary_col = Color(0.95, 0.62, 0.12) if role == "GK" else Color(0.92, 0.22, 0.22)
		shorts_col = Color(0.14, 0.14, 0.18)
		socks_col = primary_col

	var mat := StandardMaterial3D.new()
	mat.albedo_color = primary_col
	mat.roughness = 0.68

	var torso_mat: Material = mat
	if ResourceLoader.exists("res://shaders/football_kit.gdshader"):
		var sh := load("res://shaders/football_kit.gdshader") as Shader
		if sh != null:
			var smat := ShaderMaterial.new()
			smat.shader = sh
			smat.set_shader_parameter("primary_color", primary_col)
			smat.set_shader_parameter("secondary_color", secondary_col)
			smat.set_shader_parameter("stripe_count", 6.0)
			smat.set_shader_parameter("is_striped", is_striped or pattern_mode > 0)
			smat.set_shader_parameter("pattern_mode", pattern_mode)
			torso_mat = smat

	if not kit_materials.is_empty():
		primary_col = kit_materials.gk_base.albedo_color if role == "GK" else kit_materials.primary.albedo_color
		shorts_col = kit_materials.gk_sec.albedo_color if role == "GK" else kit_materials.shorts.albedo_color
		socks_col = kit_materials.socks.albedo_color
		mat.albedo_color = primary_col
		torso_mat = mat
		is_striped = true
	if _torso != null:
		_torso.set_surface_override_material(0, torso_mat)
		var stripe := _torso.get_node_or_null("Stripe") as MeshInstance3D
		if stripe != null:
			stripe.visible = not is_striped
			var s_mat := StandardMaterial3D.new()
			s_mat.albedo_color = secondary_col
			s_mat.roughness = 0.68
			stripe.set_surface_override_material(0, s_mat)

	var left_sleeve := get_node_or_null("VisualRoot/LeftArm/Sleeve") as MeshInstance3D
	if left_sleeve != null:
		left_sleeve.set_surface_override_material(0, mat)
	var right_sleeve := get_node_or_null("VisualRoot/RightArm/Sleeve") as MeshInstance3D
	if right_sleeve != null:
		right_sleeve.set_surface_override_material(0, mat)

	var shorts_mat := StandardMaterial3D.new()
	shorts_mat.albedo_color = shorts_col
	shorts_mat.roughness = 0.72
	for path in ["VisualRoot/LeftLeg/Short", "VisualRoot/RightLeg/Short"]:
		var mi := get_node_or_null(path) as MeshInstance3D
		if mi != null:
			mi.set_surface_override_material(0, shorts_mat)

	var socks_mat := StandardMaterial3D.new()
	socks_mat.albedo_color = socks_col
	socks_mat.roughness = 0.72
	for path in ["VisualRoot/LeftLeg/Sock", "VisualRoot/RightLeg/Sock"]:
		var mi := get_node_or_null(path) as MeshInstance3D
		if mi != null:
			mi.set_surface_override_material(0, socks_mat)

	var shadow := get_node_or_null("Shadow") as MeshInstance3D
	if shadow != null:
		var sh_mat := StandardMaterial3D.new()
		sh_mat.albedo_texture = _get_soft_shadow_texture()
		sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shadow.set_surface_override_material(0, sh_mat)

	if _indicator_ring != null:
		_indicator_ring.visible = is_human
		if is_human:
			var ring_mat := StandardMaterial3D.new()
			ring_mat.albedo_color = Color(0.15, 0.95, 0.85)
			ring_mat.emission_enabled = true
			ring_mat.emission = Color(0.10, 0.85, 0.95)
			ring_mat.emission_energy_multiplier = 1.4
			ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_indicator_ring.set_surface_override_material(0, ring_mat)
			if _indicator_ring.get_node_or_null("AimChevron") == null:
				var chev := MeshInstance3D.new()
				chev.name = "AimChevron"
				var prism := PrismMesh.new()
				prism.size = Vector3(0.32, 0.36, 0.02)
				chev.mesh = prism
				var c_mat := StandardMaterial3D.new()
				c_mat.albedo_color = Color(0.25, 1.0, 0.90, 0.88)
				c_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				c_mat.emission_enabled = true
				c_mat.emission = Color(0.2, 0.95, 1.0)
				c_mat.emission_energy_multiplier = 1.6
				c_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				chev.material_override = c_mat
				chev.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
				chev.position = Vector3(0.0, 0.01, -0.78)
				_indicator_ring.add_child(chev)

	_apply_team_color_to_model()


const FaceScan = preload("res://core/FaceScan.gd")


func _apply_scanned_face(id: String) -> void:
	if _head_attach == null or not _loaded_model_path.contains("king_football"):
		return
	var old := _head_attach.get_node_or_null("ScannedFace")
	if old != null:
		if old.get_meta("face_id", "") == id:
			return
		_head_attach.remove_child(old)
		old.queue_free()
	var face := FaceScan.load_face(id)
	if face == null:
		return
	face.name = "ScannedFace"
	face.set_meta("face_id", id)
	var rest := _skeleton.get_bone_global_rest(_head_attach.bone_idx)
	face.transform = rest.affine_inverse() * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 1.655, -0.039))
	_head_attach.add_child(face)


func apply_appearance(dna: Dictionary) -> void:
	stop_celebration()
	_appearance_applied = true
	_last_dna = dna.duplicate(true)
	if _visuals == null:
		return

	var height_scale: float = clampf(float(dna.get("height_scale", 1.0)), 0.85, 1.15)
	var build_scale: float = clampf(float(dna.get("build_scale", 1.0)), 0.88, 1.15)
	_visuals.scale = Vector3(build_scale, height_scale, build_scale)

	var custom_id: String = str(dna.get("custom_model_id", ""))
	if custom_id == "" and not dna.has("face_fit") and not str(dna.get("face_id", "")).is_empty():
		custom_id = Studio.MODEL
	if custom_id == "":
		for dropin_path in [DEFAULT_MODEL_PATH, "res://assets/models/king_football_player.glb", "res://assets/models/mbappe_player.glb", "res://assets/models/low_poly_soccer_player.glb"]:
			if ResourceLoader.exists(dropin_path):
				custom_id = dropin_path
				break
	if custom_id != "" and _setup_glb_model(custom_id):
		_apply_team_color_to_model()
		_apply_scanned_face(str(dna.get("face_id", "")))
		var hair_col_glb := Color.html(str(dna.get("hair_color", "#1E1E1E")))
		if _head_attach != null and not _loaded_model_path.ends_with("atlas_fc.glb") and not _is_striker() and not _is_pro():
			_build_hair_on(_head_attach.get_node_or_null("HairRoot"), str(dna.get("hair_style", "short_fade")), hair_col_glb, true)
			_build_beard_on(_head_attach.get_node_or_null("BeardRoot"), str(dna.get("beard_style", "none")), hair_col_glb, true)
		if _spine_attach != null:
			var num_lbl := _spine_attach.get_node_or_null("JerseyNumber") as Label3D
			if num_lbl != null:
				num_lbl.text = str(dna.get("jersey_number", 10))
				var name_label := _spine_attach.get_node_or_null("JerseyName") as Label3D
				if name_label != null:
					name_label.text = str(dna.get("jersey_name", "")).strip_edges().left(12).to_upper()
		return

	_clear_glb_model()
	for child in _visuals.get_children():
		if child is Node3D:
			(child as Node3D).visible = true

	_update_procedural_jersey_number(str(dna.get("jersey_number", 10)))

	var skin_col := Color.html(str(dna.get("skin_tone", "#E0AC69")))
	var hair_col := Color.html(str(dna.get("hair_color", "#1E1E1E")))
	var boot_col := Color.html(str(dna.get("boot_color", "#FF3B30")))

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = skin_col
	skin_mat.roughness = 0.65

	for path in [
		"VisualRoot/Head/Skull",
		"VisualRoot/Head/LeftEar",
		"VisualRoot/Head/RightEar",
		"VisualRoot/LeftArm/Forearm",
		"VisualRoot/LeftArm/Hand",
		"VisualRoot/RightArm/Forearm",
		"VisualRoot/RightArm/Hand",
		"VisualRoot/LeftLeg/Knee",
		"VisualRoot/RightLeg/Knee",
	]:
		var mi := get_node_or_null(path) as MeshInstance3D
		if mi != null:
			mi.set_surface_override_material(0, skin_mat)

	var boot_mat := StandardMaterial3D.new()
	boot_mat.albedo_color = boot_col
	boot_mat.roughness = 0.4
	for path in ["VisualRoot/LeftLeg/Boot", "VisualRoot/RightLeg/Boot"]:
		var mi := get_node_or_null(path) as MeshInstance3D
		if mi != null:
			mi.set_surface_override_material(0, boot_mat)

	_build_hair(str(dna.get("hair_style", "short_fade")), hair_col)
	_build_beard(str(dna.get("beard_style", "none")), hair_col)


func _build_hair(style: String, hair_col: Color) -> void:
	_build_hair_on(get_node_or_null("VisualRoot/Head/HairRoot"), style, hair_col, false)


func _build_hair_on(hair_root: Node, style: String, hair_col: Color, is_skeletal: bool) -> void:
	if hair_root == null:
		return
	for c in hair_root.get_children():
		c.queue_free()
	if style == "bald":
		return

	var mat := StandardMaterial3D.new()
	mat.albedo_color = hair_col
	mat.roughness = 0.75
	var y_off: float = 0.08 if is_skeletal else 0.0
	var z_sign: float = -1.0 if is_skeletal else 1.0

	match style:
		"short_fade":
			var cap := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.14 if is_skeletal else 0.19
			sph.height = 0.16 if is_skeletal else 0.22
			sph.radial_segments = 12
			sph.rings = 5
			cap.mesh = sph
			cap.material_override = mat
			cap.position = Vector3(0.0, 0.08 + y_off, 0.015 * z_sign)
			hair_root.add_child(cap)
		"spiky":
			for offset in [
				Vector3(0.0, 0.16 + y_off, -0.02 * z_sign),
				Vector3(-0.07, 0.14 + y_off, 0.0),
				Vector3(0.07, 0.14 + y_off, 0.0),
				Vector3(0.0, 0.14 + y_off, 0.07 * z_sign),
			]:
				var spike := MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = 0.01
				cyl.bottom_radius = 0.055 if is_skeletal else 0.065
				cyl.height = 0.13
				cyl.radial_segments = 8
				spike.mesh = cyl
				spike.material_override = mat
				spike.position = offset
				hair_root.add_child(spike)
		"long_flow":
			var top := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.145 if is_skeletal else 0.195
			sph.height = 0.20 if is_skeletal else 0.26
			sph.radial_segments = 12
			sph.rings = 6
			top.mesh = sph
			top.material_override = mat
			top.position = Vector3(0.0, 0.07 + y_off, 0.02 * z_sign)
			hair_root.add_child(top)
			var back := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = 0.11 if is_skeletal else 0.14
			cap.height = 0.28 if is_skeletal else 0.34
			cap.radial_segments = 10
			cap.rings = 4
			back.mesh = cap
			back.material_override = mat
			back.position = Vector3(0.0, -0.02 + y_off, 0.10 * z_sign)
			hair_root.add_child(back)
		"afro":
			var puff := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.20 if is_skeletal else 0.255
			sph.height = 0.34 if is_skeletal else 0.44
			sph.radial_segments = 14
			sph.rings = 7
			puff.mesh = sph
			puff.material_override = mat
			puff.position = Vector3(0.0, 0.10 + y_off, 0.015 * z_sign)
			hair_root.add_child(puff)
		"mohawk":
			var crest := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = 0.045 if is_skeletal else 0.055
			cap.height = 0.24 if is_skeletal else 0.28
			cap.radial_segments = 8
			cap.rings = 4
			crest.mesh = cap
			crest.material_override = mat
			crest.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			crest.position = Vector3(0.0, 0.17 + y_off, 0.01 * z_sign)
			hair_root.add_child(crest)


func _build_beard(style: String, hair_col: Color) -> void:
	_build_beard_on(get_node_or_null("VisualRoot/Head/BeardRoot"), style, hair_col, false)


func _build_beard_on(beard_root: Node, style: String, hair_col: Color, is_skeletal: bool) -> void:
	if beard_root == null:
		return
	for c in beard_root.get_children():
		c.queue_free()
	if style == "none":
		return

	var mat := StandardMaterial3D.new()
	mat.albedo_color = hair_col.darkened(0.15)
	mat.roughness = 0.85
	var y_off: float = 0.04 if is_skeletal else 0.0
	var z_sign: float = -1.0 if is_skeletal else 1.0

	if style == "stubble":
		var jaw := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.115 if is_skeletal else 0.155
		sph.height = 0.11 if is_skeletal else 0.14
		sph.radial_segments = 10
		sph.rings = 4
		jaw.mesh = sph
		jaw.material_override = mat
		jaw.position = Vector3(0.0, -0.05 + y_off, -0.055 * z_sign)
		beard_root.add_child(jaw)
	elif style == "full_beard":
		var beard := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.11 if is_skeletal else 0.145
		cap.height = 0.19 if is_skeletal else 0.24
		cap.radial_segments = 10
		cap.rings = 4
		beard.mesh = cap
		beard.material_override = mat
		beard.position = Vector3(0.0, -0.07 + y_off, -0.065 * z_sign)
		beard_root.add_child(beard)


func _clear_distance_kit() -> void:
	if _proxy:
		set_distant(false)
		_proxy.hide()
		_proxy.queue_free()
		_proxy = null

func _clear_glb_model() -> void:
	_clear_distance_kit()
	if _visuals != null:
		var existing := _visuals.get_node_or_null("CustomModel")
		if existing != null:
			_visuals.remove_child(existing)
			existing.queue_free()
	_model_root = null
	_loaded_model_path = ""
	_anim_player = null
	_skeleton = null
	_head_attach = null
	_spine_attach = null


func _update_procedural_jersey_number(num_text: String) -> void:
	if _torso == null:
		return
	var num_lbl := _torso.get_node_or_null("JerseyNumber") as Label3D
	if num_lbl == null:
		num_lbl = Label3D.new()
		num_lbl.name = "JerseyNumber"
		num_lbl.font_size = 60
		num_lbl.pixel_size = 0.0038
		num_lbl.outline_size = 8
		num_lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)
		num_lbl.outline_modulate = Color(0.05, 0.08, 0.14, 1.0)
		num_lbl.position = Vector3(0.0, 0.02, 0.213)
		_torso.add_child(num_lbl)
	num_lbl.text = num_text


func _setup_glb_model(model_path: String) -> bool:
	if model_path == "" or not ResourceLoader.exists(model_path):
		return false
	if _loaded_model_path == model_path and _model_root != null and is_instance_valid(_model_root):
		return true

	_clear_distance_kit()
	var existing := _visuals.get_node_or_null("CustomModel")
	if existing != null:
		_visuals.remove_child(existing)
		existing.queue_free()

	var cached: Dictionary = spawn_models.get(model_path,{}) if spawn_models != null else {}
	var res: Resource = cached.scene if not cached.is_empty() else load(model_path)
	if not (res is PackedScene):
		return false

	for child in _visuals.get_children():
		if child is Node3D:
			(child as Node3D).visible = false

	var inst := (res as PackedScene).instantiate() as Node3D
	if inst == null:
		return false

	inst.name = "CustomModel"
	# Auto-normalize model height to 1.75m with feet flush on y = 0
	var aabb: AABB = cached.bounds if not cached.is_empty() else _compute_model_aabb(inst)
	if spawn_models != null and cached.is_empty():
		spawn_models[model_path] = {"scene":res,"bounds":aabb}
	if aabb.size.y > 0.01:
		var norm_s: float = 1.75 / aabb.size.y
		inst.scale = Vector3(norm_s, norm_s, norm_s)
		inst.position = Vector3(0.0, -aabb.position.y * norm_s, 0.0)
	else:
		inst.position = Vector3.ZERO
	# king_football_player.glb and cyber_alien.glb already face -Z; Mixamo models face +Z
	inst.rotation.y = 0.0 if (model_path.contains("cyber_alien") or model_path.contains("king_football")) else PI
	_visuals.add_child(inst)

	_model_root = inst
	_loaded_model_path = model_path
	_anim_player = _find_animation_player(inst)
	_skeleton = _find_skeleton(inst)
	_boot = null
	if _skeleton:
		_boot = Boot.new()
		_skeleton.add_child(_boot)
		_boot.bind(_skeleton,self)
	_head_attach = null
	_spine_attach = null
	_setup_skeleton_attachments()
	_anim_idle = ""
	_anim_walk = ""
	_anim_run = ""
	_anim_kick = ""

	if _anim_player != null:
		_football_left = 0
		var rig_name := "studio" if model_path==Studio.MODEL else ("striker" if _is_striker() else "")
		var library_path := "res://assets/local_training/"+rig_name+"_motion.res"
		if rig_name!="" and ResourceLoader.exists(library_path):
			_anim_player.add_animation_library("SK",load(library_path))
		var keeper_path := "res://assets/local_training/"+rig_name+"_keeper.res"
		if role=="GK" and rig_name!="" and ResourceLoader.exists(keeper_path):
			_anim_player.add_animation_library("GK",load(keeper_path))
		var first_anim: String = ""
		for anim_name in _anim_player.get_animation_list():
			if anim_name.begins_with("GK/") or anim_name.begins_with("SK/"):
				continue
			var low: String = anim_name.to_lower()
			if low == "reset":
				continue
			if first_anim == "":
				first_anim = anim_name
			var anim: Animation = _anim_player.get_animation(anim_name)
			if _is_striker() or _is_pro():
				match anim_name:
					"Idle", "Anim_Idle": _anim_idle = anim_name
					"Jog", "Anim_Jog_Forward": _anim_walk = anim_name
					"Sprint", "Anim_Running_Forward": _anim_run = anim_name
					"Shoot_Right", "Anim_Shot": _anim_kick = anim_name
					_: continue
				anim.loop_mode = Animation.LOOP_NONE if anim_name == _anim_kick else Animation.LOOP_LINEAR
				continue
			if low.contains("idle"):
				_anim_idle = anim_name
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
			elif low.contains("run"):
				_anim_run = anim_name
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
			elif low.contains("walk"):
				_anim_walk = anim_name
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
			elif low.contains("kick"):
				_anim_kick = anim_name
				if anim != null:
					anim.loop_mode = Animation.LOOP_NONE
		if _anim_walk == "" and _anim_run == "" and first_anim != "":
			_anim_walk = first_anim
			var fallback_anim: Animation = _anim_player.get_animation(first_anim)
			if fallback_anim != null:
				fallback_anim.loop_mode = Animation.LOOP_LINEAR
		if _anim_idle != "":
			_anim_player.play(_anim_idle)
		elif _anim_walk != "":
			_anim_player.play(_anim_walk)
			_anim_player.speed_scale = 0.0

	return true


func _compute_model_aabb(node: Node) -> AABB:
	var result := AABB()
	var has_any: bool = false
	var stack: Array[Node] = [node]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var local_aabb := mi.get_aabb()
			if local_aabb.size.length_squared() > 0.0001:
				var xf := Transform3D.IDENTITY
				var p: Node = mi
				while p != null and p != node:
					if p is Node3D:
						xf = (p as Node3D).transform * xf
					p = p.get_parent()
				var transformed := xf * local_aabb
				result = transformed if not has_any else result.merge(transformed)
				has_any = true
		for c in cur.get_children():
			stack.append(c)
	return result


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := _find_animation_player(c)
		if found != null:
			return found
	return null


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null


func _setup_skeleton_attachments() -> void:
	if _skeleton == null:
		return
	var head_idx: int = -1
	var spine_idx: int = -1
	for i in range(_skeleton.get_bone_count()):
		var bname: String = _skeleton.get_bone_name(i).to_lower()
		if head_idx == -1 and bname.contains("head") and not bname.contains("top") and not bname.contains("end"):
			head_idx = i
		if bname == "chest" or bname.contains("spine2") or bname == "spine_03":
			spine_idx = i
		elif spine_idx == -1 and bname.contains("spine1"):
			spine_idx = i
		elif spine_idx == -1 and bname.contains("spine"):
			spine_idx = i

	var is_neg_z_rig: bool = _loaded_model_path.contains("king_football") or _loaded_model_path.contains("cyber_alien")

	if head_idx != -1:
		_head_attach = BoneAttachment3D.new()
		_head_attach.name = "HeadAttachment"
		_head_attach.bone_idx = head_idx
		_skeleton.add_child(_head_attach)
		var hair_root := Node3D.new()
		hair_root.name = "HairRoot"
		if is_neg_z_rig:
			hair_root.rotation.y = PI
			hair_root.position = Vector3(0.0, -0.035, 0.0)
		if _loaded_model_path.contains("king_football"):
			var head_rest := _skeleton.get_bone_global_rest(head_idx).affine_inverse()
			hair_root.transform = head_rest * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.75), Vector3(0, 1.64, 0))
		_head_attach.add_child(hair_root)
		var beard_root := Node3D.new()
		beard_root.name = "BeardRoot"
		if is_neg_z_rig:
			beard_root.rotation.y = PI
			beard_root.position = Vector3(0.0, 0.065, -0.02)
		_head_attach.add_child(beard_root)

	if spine_idx != -1:
		_spine_attach = BoneAttachment3D.new()
		_spine_attach.name = "SpineAttachment"
		_spine_attach.bone_idx = spine_idx
		_skeleton.add_child(_spine_attach)
		var num_lbl := Label3D.new()
		num_lbl.name = "JerseyNumber"
		num_lbl.text = str(_last_dna.get("jersey_number", 10))
		num_lbl.font_size = 72
		num_lbl.pixel_size = 0.0045
		num_lbl.outline_size = 12
		num_lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)
		num_lbl.outline_modulate = Color(0.05, 0.08, 0.14, 1.0)
		if is_neg_z_rig:
			num_lbl.position = Vector3(0.0, 0.06, 0.06)
			num_lbl.rotation_degrees = Vector3(0.0, 0.0, 0.0)
		else:
			num_lbl.position = Vector3(0.0, 0.06, -0.115)
			num_lbl.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		_spine_attach.add_child(num_lbl)
		var name_label := Label3D.new()
		name_label.name = "JerseyName"
		name_label.font_size = 32
		name_label.pixel_size = 0.001
		name_label.outline_size = 5
		name_label.rotation = num_lbl.rotation
		name_label.position = num_lbl.position + Vector3.UP * 0.14
		_spine_attach.add_child(name_label)
		for lettering in [name_label,num_lbl]:
			lettering.add_to_group("kit_lettering")
			lettering.visible = GameManager.graphics_level > GameManager.Graphics.LITE
		if _loaded_model_path.contains("king_football"):
			# Convert model-space lettering to the bind pose of this rig's single spine.
			var offset := _skeleton.get_bone_global_rest(spine_idx).affine_inverse()
			num_lbl.transform = offset * Transform3D(Basis.IDENTITY, Vector3(0, 1.205, 0.128))
			num_lbl.pixel_size = 0.0027
			name_label.transform = offset * Transform3D(Basis.IDENTITY, Vector3(0, 1.36, 0.125))
		elif _loaded_model_path.ends_with("atlas_fc.glb") or _is_striker() or _is_pro():
			var offset := _skeleton.get_bone_global_rest(spine_idx).affine_inverse()
			num_lbl.transform = offset * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 1.265, -0.158))
			num_lbl.pixel_size = 0.0025
			name_label.transform = offset * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 1.41, -0.164))


func _is_pro() -> bool:
	return _loaded_model_path == Studio.MODEL or _loaded_model_path.ends_with("/pro_001.glb")


func _is_striker() -> bool:
	return _loaded_model_path.ends_with("/striker_001.glb")


func _apply_team_color_to_model() -> void:
	if _model_root == null or not is_instance_valid(_model_root):
		return
	if not kit_materials.is_empty() and (_is_striker() or _loaded_model_path.contains("king_football") or _loaded_model_path.ends_with("atlas_fc.glb")):
		_apply_baked_kit(_model_root)
		return
	# Preserve authentic baked cartoon/realistic textures on Mbappe, Man Player, and Elshenawy
	if _loaded_model_path.contains("mbappe") or _loaded_model_path.contains("man_player") or _loaded_model_path.contains("elshenawy"):
		if team == MatchRules.TEAM_RED:
			var red_tint := Color(1.0, 0.55, 0.55) if role != "GK" else Color(1.0, 0.82, 0.45)
			_tint_textured_torso_only(_model_root, red_tint)
		return
	var primary_col := Color(0.14, 0.44, 0.95)
	var secondary_col := Color(0.96, 0.96, 0.96)
	var shorts_col := Color(0.96, 0.96, 0.96)
	var socks_col := Color(0.96, 0.96, 0.96)
	var is_striped: bool = false
	var pattern_mode: int = 0

	if team == MatchRules.TEAM_BLUE:
		if role == "GK":
			primary_col = Color(0.10, 0.72, 0.85)
			shorts_col = Color(0.12, 0.16, 0.22)
		elif EconomyGateway:
			var pal: Dictionary = EconomyGateway.get_active_kit_palette() if EconomyGateway.has_method("get_active_kit_palette") else EconomyGateway.get_kit_palette(EconomyGateway.get_equipped_kit())
			primary_col = pal.get("primary", primary_col)
			secondary_col = pal.get("secondary", secondary_col)
			shorts_col = pal.get("shorts", shorts_col)
			socks_col = pal.get("socks", socks_col)
			is_striped = bool(pal.get("striped", false))
			pattern_mode = _pattern_to_mode(str(pal.get("pattern", "stripes" if is_striped else "solid")))
	else:
		primary_col = Color(0.95, 0.62, 0.12) if role == "GK" else Color(0.92, 0.22, 0.22)
		shorts_col = Color(0.14, 0.14, 0.18)
		socks_col = primary_col

	if _loaded_model_path == Studio.MODEL:
		Studio.apply(_model_root, _last_dna, primary_col, not kit_materials.is_empty())
		if not kit_materials.is_empty():
			_apply_baked_kit(_model_root)
		return
	if _is_striker() or _is_pro():
		for mesh in _model_root.find_children("*", "MeshInstance3D", true, false):
			for i in mesh.mesh.get_surface_count():
				var mat := mesh.mesh.surface_get_material(i) as StandardMaterial3D
				if mat and mat.resource_name in ["M_Clothes", "Mat_Kit_Jersey", "Mat_Kit_Shorts", "Mat_Kit_Socks"]:
					var uniform := mat.duplicate() as StandardMaterial3D
					uniform.albedo_color = {"M_Clothes": primary_col, "Mat_Kit_Jersey": primary_col, "Mat_Kit_Shorts": shorts_col, "Mat_Kit_Socks": socks_col}[mat.resource_name]
					mesh.set_surface_override_material(i, uniform)
		return

	var jersey_mat: Material
	if ResourceLoader.exists("res://shaders/football_kit.gdshader"):
		var sh := load("res://shaders/football_kit.gdshader") as Shader
		if sh != null:
			var smat := ShaderMaterial.new()
			smat.shader = sh
			smat.set_shader_parameter("primary_color", primary_col)
			smat.set_shader_parameter("secondary_color", secondary_col)
			smat.set_shader_parameter("stripe_count", 6.0)
			smat.set_shader_parameter("is_striped", is_striped or pattern_mode > 0)
			smat.set_shader_parameter("pattern_mode", pattern_mode)
			jersey_mat = smat
	if jersey_mat == null:
		var std := StandardMaterial3D.new()
		std.albedo_color = primary_col
		std.roughness = 0.65
		jersey_mat = std

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color.html(str(_last_dna.get("skin_tone", "#E0AC69")))
	skin_mat.roughness = 0.68

	var shorts_mat := StandardMaterial3D.new()
	shorts_mat.albedo_color = shorts_col
	shorts_mat.roughness = 0.72

	var socks_mat := StandardMaterial3D.new()
	socks_mat.albedo_color = socks_col
	socks_mat.roughness = 0.72

	var boot_mat := StandardMaterial3D.new()
	boot_mat.albedo_color = Color.html(str(_last_dna.get("boot_color", "#FF3B30")))
	boot_mat.roughness = 0.4

	_tint_meshes_recursive(_model_root, jersey_mat, skin_mat, shorts_mat, socks_mat, boot_mat)


func _apply_baked_kit(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var keeper := role == "GK"
		for i in node.mesh.get_surface_count():
			var original: Material = node.mesh.surface_get_material(i)
			if original == null:
				continue
			match original.resource_name:
				"P_Skin", "P_Boots", "P_Hair":
					if original.resource_name == "P_Hair" and node.mesh.get_surface_count() == 1 and node.get_aabb().size.y > 0.05:
						node.visible = _last_dna.get("hair_style", "short_fade") != "bald"
					var detail := StandardMaterial3D.new()
					match original.resource_name:
						"P_Skin":
							detail.albedo_color = Color.from_string(_last_dna.get("skin_tone", "#E0AC69"), Color.TAN)
						"P_Hair":
							detail.albedo_color = Color.from_string(_last_dna.get("hair_color", "#1E1E1E"), Color.BLACK)
						"P_Boots":
							detail.albedo_color = Color.from_string(_last_dna.get("boot_color", "#FF3B30"), Color.RED)
					node.set_surface_override_material(i, detail)
				"P_Jersey", "Mat_Kit_Jersey":
					var jersey: ShaderMaterial = kit_materials.jersey
					if not keeper and (_is_striker() or _loaded_model_path == Studio.MODEL or _loaded_model_path.ends_with("atlas_fc.glb")):
						if not kit_materials.has("atlas_jersey"):
							var adapted := jersey.duplicate() as ShaderMaterial
							adapted.set_shader_parameter("faces_positive_z", true)
							kit_materials.atlas_jersey = adapted
						jersey = kit_materials.atlas_jersey
					node.set_surface_override_material(i, kit_materials.gk_base if keeper else jersey)
				"P_Trim":
					node.set_surface_override_material(i, kit_materials.gk_sec if keeper else kit_materials.trim)
				"P_Shorts", "Mat_Kit_Shorts":
					node.set_surface_override_material(i, kit_materials.gk_sec if keeper else kit_materials.shorts)
				"P_Socks", "Mat_Kit_Socks":
					node.set_surface_override_material(i, kit_materials.gk_base if keeper else kit_materials.socks)
				"P_Number":
					node.visible = _spine_attach == null
	for child in node.get_children():
		_apply_baked_kit(child)


func _tint_textured_torso_only(node: Node, tint_col: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var m_name: String = mi.name.to_lower()
		if not (m_name.contains("head") or m_name.contains("face") or m_name.contains("hair") or m_name.contains("eye")):
			var base_mat: Material = mi.get_active_material(0)
			if base_mat is StandardMaterial3D:
				var dup := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				dup.albedo_color = tint_col
				mi.material_override = dup
	for c in node.get_children():
		_tint_textured_torso_only(c, tint_col)


func _tint_meshes_recursive(node: Node, jersey_mat: Material, skin_mat: Material, shorts_mat: Material, socks_mat: Material, boot_mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var m_name: String = mi.name.to_lower()
		var aabb := mi.get_aabb()
		var center_y: float = aabb.get_center().y
		var top_y: float = aabb.position.y + aabb.size.y
		if m_name.contains("joint") or m_name.contains("head") or m_name.contains("face") or m_name.contains("skin") or m_name.contains("eye") or m_name.contains("brow") or m_name.contains("nose") or m_name.contains("mouth") or m_name.contains("ear") or m_name.contains("hand") or m_name.contains("arm") or m_name.contains("neck"):
			mi.material_override = skin_mat
		elif m_name.contains("shoe") or m_name.contains("boot") or m_name.contains("foot") or m_name.contains("cleat"):
			mi.material_override = boot_mat
		elif m_name.contains("short") or m_name.contains("pant") or m_name.contains("hip"):
			mi.material_override = shorts_mat
		elif m_name.contains("sock"):
			mi.material_override = socks_mat
		elif m_name.contains("shirt") or m_name.contains("torso") or m_name.contains("jersey") or m_name.contains("chest"):
			mi.material_override = jersey_mat
		else:
			# Fallback by vertical body region (ensure head/face meshes NEVER get jersey color)
			if center_y > 1.32 or top_y > 1.52:
				mi.material_override = skin_mat
			elif center_y > 0.85:
				mi.material_override = jersey_mat
			elif center_y > 0.52:
				mi.material_override = shorts_mat
			elif center_y > 0.20:
				mi.material_override = socks_mat
			else:
				mi.material_override = boot_mat
	for c in node.get_children():
		_tint_meshes_recursive(c, jersey_mat, skin_mat, shorts_mat, socks_mat, boot_mat)


func _generate_random_bot_dna() -> Dictionary:
	var skins := ["#F5CBA7", "#E0AC69", "#C68642", "#8D5524", "#5C3A21"]
	var hairs := ["#1E1E1E", "#4A3123", "#B58143", "#7A2E1D", "#D9D9D9"]
	var styles := ["bald", "short_fade", "spiky", "long_flow", "afro", "mohawk"]
	var beards := ["none", "none", "stubble", "full_beard"]
	var boots := ["#FF3B30", "#00E5FF", "#FFD60A", "#34C759", "#AF52DE", "#FFFFFF"]
	return {
		# Match opposing roles physically. Cosmetic RNG must not change reach.
		"height_scale": 1.0,
		"build_scale": 1.0,
		"skin_tone": skins[randi() % skins.size()],
		"hair_style": styles[randi() % styles.size()],
		"hair_color": hairs[randi() % hairs.size()],
		"beard_style": beards[randi() % beards.size()],
		"boot_color": boots[randi() % boots.size()],
		"jersey_number": randi_range(1, 99),
		"custom_model_id": "",
	}


const Boot = preload("res://entities/player/BootContact.gd")
var _pro_clip := "Anim_Shot"
var _strike_clip := "Shoot_Right"
var _strike_duration := 0.24
var _strike_strength := 0.0
var _boot: Boot
var _contact_time := 0.0
var _action := ""
var _windup := 0.0
var _strike_aim := Vector3.ZERO
var _spin := 0.0
var _buffered_spin := 0.0
var _buffered_chip := false
var _chip := false
var _through := false
var _return_left := 0.0
var _return_dir := Vector3.ZERO

func queue_first_pass(direction: Vector3) -> void:
	_return_left = 0.45
	_return_dir = direction

var _shot_power := 1.0
var pass_receiver: Node3D
var touches := 0
var shot_attempts := 0
var passes_played := 0

func is_winding_up() -> bool:
	return not _action.is_empty()


var _receive_delay := 0.0

# Step into the rolling ball's path. Possession still requires boot contact.
func _cut_clearance(side: Vector3) -> float:
	var end := global_position-global_basis.z*1.2+side*1.25
	if absf(end.x)>_get_pitch_width()*0.5-0.55 or absf(end.z)>_get_pitch_length()*0.5-0.55:
		return -1.0
	var space := 6.25
	for other in all_players_ref:
		if not is_instance_valid(other) or other==self:
			continue
		var nearest := Geometry3D.get_closest_point_to_segment(other.global_position,global_position,end)
		space = minf(space,nearest.distance_squared_to(other.global_position))
	return space


func _receive_step(stick: Vector3) -> Vector3:
	if not ball_ref or ball_ref.owner_player or ball_ref.goal_locked or ball_ref.restart_frozen or role == "GK" or NetworkManager.is_online():
		return stick
	if ball_ref.last_kicker == self and ball_ref.pickup_cooldown > 0:
		return stick
	var gap := ball_ref.global_position - global_position
	if gap.y > 0.48 or gap.y < -0.1:
		return stick
	gap.y = 0
	var roll := ball_ref.velocity
	roll.y = 0
	var targeted := ball_ref.intended_receiver == self
	var range_m := 3.6 if targeted else 2.25
	if gap.length() > range_m or roll.length() > (22.0 if targeted else 15.0):
		return stick
	var toward := gap.normalized()
	if stick.dot(toward) < -0.38 or (roll.dot(toward) > 1.0 and gap.length() > 1.25):
		return stick
	# Meet a marked pass before a defender arriving from behind. Keep a manual exit.
	var contested := false
	if targeted and stick.length()<0.55 and roll.dot(toward)<-1.0:
		for marker in all_players_ref:
			if is_instance_valid(marker) and marker.team!=team and marker.global_position.distance_squared_to(global_position)<5.76:
				contested = true
				break
	var time := clampf(-gap.dot(roll)/maxf(roll.length_squared(),0.01),0,0.115 if contested else 0.18)
	var intercept := gap + roll*time
	if not targeted and roll.length()>5 and intercept.length()>1.15:
		return stick
	_facing_dir = toward
	var step := (intercept - toward*0.32)*1.9
	if intercept.dot(toward)<0.32 and roll.length()>2:
		step -= toward*step.dot(toward)
	return stick.lerp(step.limit_length(0.88 if contested else 0.78),clampf(1.0-stick.length()*0.76,0,1))


func touch_boot() -> bool:
	var relative := to_local(ball_ref.global_position)
	if relative.z > 0.19 or relative.z < -0.66 or absf(relative.x) > 0.43 or relative.y > 1.16:
		return false
	var forward := -global_basis.z.normalized()
	if is_instance_valid(_boot) and _boot.chains.size() >= 2:
		if not _boot.target(ball_ref.global_position, forward, ball_ref.BALL_RADIUS):
			return false
		_boot.weight = 1.0
		_contact_time = 0.105
	else:
		# Non-skeletal legacy models use two local boot volumes.
		var toe := Vector3(signf(relative.x)*0.13, 0.105, -0.16)
		if relative.distance_to(toe) > ball_ref.BALL_RADIUS + 0.12:
			return false
	touches += 1
	return true


func set_throw_pose(active: bool) -> void:
	if is_instance_valid(_boot):
		_boot.throwing = active
		_boot.glove_target = global_position+Vector3.UP*1.87-global_basis.z*0.1
		_boot.glove_right = global_basis.x

func reset_for_kickoff() -> void:
	_receive_delay = 0.0
	set_throw_pose(false)
	_football_left = 0
	_action = ""
	_facing_dir = Vector3(0,0,GameManager.get_attack_dir_z(team))
	rotation.y = 0.0 if _facing_dir.z < 0 else PI
	pass_receiver = null
	_contact_time = 0.0
	if is_instance_valid(_boot):
		_boot.weight = 0.0
	stop_celebration()
	velocity = Vector3.ZERO
	_shoot_buffer_timer = 0.0
	_tackle_timer = 0.0
	_gk_dive_timer = 0.0
	_gk_dive_cooldown = 0
	_high_reach = 0
	_jump_lock = 0
	_throw_time = 0
	_kick_anim_timer = 0
	_volley_anim_timer = 0
	_header_timer = 0
	keeper_recovery = 0
	_skill_dash_timer = 0.0
	_drag_dir = Vector3.ZERO
	_feint = false
	_skill_dash_cooldown = 0.0
	pressure_side = 0
	first_touch_left = 0
	_return_left = 0
	_through = false
	_chip = false
	crowd_pressure = 0
	_bank = 0
	_cut = Vector3.ZERO
	gk_hold_timer = 0.0
	is_gk_holding = false
	_prev_pos = global_position


var _pending_command: PlayerCommand
var _pending_tackle := false
var _pending_distribution := false
var contact_distance := 0.0

func apply_command(cmd: PlayerCommand, delta: float, staged := false, snapshot := false) -> void:
	_pending_tackle = false
	_pending_distribution = false
	first_touch_left = maxf(0,first_touch_left-delta)
	if cmd == null:
		return
	if stats == null:
		stats = PlayerStats.new()

	if _tackle_cooldown > 0.0:
		_tackle_cooldown = maxf(0.0, _tackle_cooldown - delta)
	if _call_pass_cooldown > 0.0:
		_call_pass_cooldown = maxf(0.0, _call_pass_cooldown - delta)
	keeper_recovery = maxf(0,keeper_recovery-delta)
	_high_reach = maxf(0,_high_reach-delta)
	_jump_lock = maxf(0,_jump_lock-delta)
	_throw_time = maxf(0,_throw_time-delta)
	if _gk_dive_cooldown > 0.0:
		_gk_dive_cooldown = maxf(0.0, _gk_dive_cooldown - delta)
	if _shoot_buffer_timer > 0.0:
		_shoot_buffer_timer = maxf(0.0, _shoot_buffer_timer - delta)
	if _skill_dash_timer > 0.0:
		_skill_dash_timer = maxf(0.0, _skill_dash_timer - delta)
	if _skill_dash_cooldown > 0.0:
		_skill_dash_cooldown = maxf(0.0, _skill_dash_cooldown - delta)
	if is_on_fire:
		on_fire_timer = maxf(0.0, on_fire_timer - delta)
		current_stamina = 100.0
		if on_fire_timer <= 0.0:
			is_on_fire = false
			_restore_indicator_ring_color()
	if cmd.kick_shoot:
		_shoot_buffer_timer = 0.25
		_buffered_shoot_power = cmd.shoot_power
		_buffered_aim = cmd.aim_dir
		_buffered_spin = cmd.curve_input
		_buffered_chip = cmd.chip_shot
	_return_left = maxf(0.0,_return_left-delta)
	if _return_left>0 and (cmd.kick_shoot or cmd.kick_cross or ball_ref==null or (ball_ref.owner_player!=self and ball_ref.intended_receiver!=self)):
		_return_left = 0

	var owns_ball: bool = ball_ref != null and ball_ref.owner_player == self
	_foul_cooldown = maxf(0,_foul_cooldown-delta)
	var local_carry := is_human and owns_ball and not is_gk_holding and not NetworkManager.is_online()
	var pressing := _nearest_pressure() if owns_ball and not is_gk_holding and not local_carry else Vector3.ZERO
	var crowded := 0.0
	if local_carry:
		var nearest := 2.15
		var nearby := 0
		var pressure := Vector3.ZERO
		for defender in all_players_ref:
			if not is_instance_valid(defender) or defender.team == team:
				continue
			var gap: Vector3 = defender.global_position-global_position
			var distance := gap.length()
			if distance < nearest:
				nearest = distance
				pressing = gap
			if distance < 2.65:
				nearby += 1
				pressure += gap.normalized()*(1.0-smoothstep(0.65,2.65,distance))
		if nearby >= 2:
			crowded = 1.0 if GameManager.team_size == 7 else 0.7
			# Opposite pressure cancels: keep the ball central instead of swapping feet.
			pressing = pressure.limit_length(0.9)
	crowd_pressure = lerpf(crowd_pressure,crowded,1.0-exp(-12*delta)) if local_carry else 0.0
	var side := global_basis.x.dot(pressing)
	var shielding := clampf(side*2.0,-1,1)*(1.0-smoothstep(0.85,2.15,pressing.length()))
	if local_carry and not pressing.is_zero_approx() and cmd.move_dir.length() < 0.35:
		# Keep the shoulders between the nearest defender and the ball at walking speed.
		# Brace through the hips and outside foot. Do not turn the player's aim.
		if pressing.length_squared()>0.025:
			_facing_dir = -global_basis.z
	pressure_side = lerpf(pressure_side,shielding,1.0-exp(-14*delta))
	if not owns_ball or is_gk_holding:
		_skill_dash_timer = 0
	if _skill_dash_timer<=0:
		_drag_dir=Vector3.ZERO
		_feint=false
	if cmd.skill_dash and owns_ball and not is_gk_holding and current_stamina >= 18.0 and _skill_dash_cooldown <= 0.0:
		current_stamina = maxf(0.0, current_stamina - 18.0)
		_skill_dash_cooldown = 1.6
		_skill_dash_timer = 0.35
		_cut = Vector3.ZERO
		var stick := Vector3(cmd.move_dir.x,0,cmd.move_dir.y)
		var lateral := stick.normalized().dot(global_basis.x) if local_carry else cmd.aim_dir.dot(global_basis.x)
		var reverse := local_carry and stick.length()>0.45 and stick.normalized().dot(global_basis.z)>0.76
		if reverse:
			var exit := global_position+stick.normalized()*1.45
			if absf(exit.x)<_get_pitch_width()*0.5-0.45 and absf(exit.z)<_get_pitch_length()*0.5-0.45:
				_drag_dir=stick.normalized()
		var directed := local_carry and cmd.move_dir.length()>0.35 and absf(lateral)>0.45
		if _drag_dir.is_zero_approx() and (directed or not pressing.is_zero_approx() or crowd_pressure>0.25):
			var away := signf(lateral) if directed else (-signf(side) if absf(side)>0.10 else 1.0)
			if local_carry and not directed and crowd_pressure>0.25:
				var left := _cut_clearance(-global_basis.x)
				var right := _cut_clearance(global_basis.x)
				if absf(left-right)>0.04:
					away = signf(right-left)
				elif absf(side)<0.10:
					away = 0.0
			_cut = global_basis.x*away
			if absf(global_position.x+_cut.x*2)>_get_pitch_width()*0.5-0.6:
				_cut = -_cut
		_feint=directed and not _cut.is_zero_approx()
		if is_human:
			var label := "DRAG BACK!" if not _drag_dir.is_zero_approx() else ("BODY FEINT!" if _feint else "SKILL DASH!")
			EventBus.match_event.emit(label, Color(0.2, 0.95, 1.0))
		if AudioManager:
			AudioManager.play_tackle()
	if is_gk_holding:
		if not owns_ball or not _is_in_own_penalty_box():
			is_gk_holding = false
			gk_hold_timer = 0.0
		else:
			gk_hold_timer = maxf(0.0, gk_hold_timer - delta)
			if gk_hold_timer <= 0.0:
				if staged:
					_pending_distribution = true
				else:
					_perform_pass(Vector3(0.0, 0.0, GameManager.get_attack_dir_z(team)))
					owns_ball = false

	# Movement, GK dive, or active tackle lunge
	if _gk_dive_timer > 0.0:
		_gk_dive_timer = maxf(0.0, _gk_dive_timer - delta)
		# Leave space for the torso and outstretched hands beyond the hips.
		var reach := minf(0.64,absf(_gk_dive_target_x-global_position.x)*0.58)
		var rem_x: float = _gk_dive_target_x - global_position.x - _gk_dive_dir_x*reach
		var dive_speed: float = clampf(absf(rem_x) * 10.0, 0.0, clampf(8.0 + float(stats.speed) * 0.015, 8.0, 9.5))
		velocity = Vector3(signf(rem_x) * dive_speed if absf(rem_x) > 0.05 else 0.0, 0.0, 0.0)
	elif _tackle_timer > 0.0:
		_tackle_timer = maxf(0.0, _tackle_timer - delta)
		var lunge_speed: float = stats.get_max_speed() * 1.65
		velocity = Vector3(_tackle_dir.x * lunge_speed, 0.0, _tackle_dir.z * lunge_speed)
		if staged:
			_pending_tackle = true
		else:
			_try_steal_ball()
		if _visuals != null:
			var target_z_tilt: float = deg_to_rad(42.0) if _volley_anim_timer > 0.0 and _football_left<=0 else _bank
			_visuals.rotation.z = lerpf(_visuals.rotation.z, target_z_tilt, clampf(delta * 16.0, 0.0, 1.0))
	else:
		if _visuals != null:
			var target_z_tilt: float = deg_to_rad(42.0) if _volley_anim_timer > 0.0 and _football_left<=0 else _bank
			_visuals.rotation.z = lerpf(_visuals.rotation.z, target_z_tilt, clampf(delta * 16.0, 0.0, 1.0))
		var move_vec := Vector3(cmd.move_dir.x, 0.0, cmd.move_dir.y)
		_receive_delay = maxf(0, _receive_delay-delta)
		if cmd.kick_shoot or cmd.kick_cross or cmd.kick_pass or _action != "":
			_receive_delay = 0.16
		var assist := is_human and not owns_ball and _skill_dash_timer <= 0 and _receive_delay <= 0
		var original := move_vec
		var meeting := ball_ref != null and ball_ref.reception_planned and ball_ref.intended_receiver == self and not owns_ball and not NetworkManager.is_online() and (not is_human or move_vec.length()<0.35)
		if meeting:
			var to_mark := ball_ref.reception_point-global_position
			to_mark.y = 0
			move_vec = (to_mark*2.2).limit_length(1.0)
			var incoming := (ball_ref.global_position-global_position).slide(Vector3.UP)
			if incoming.length_squared() > 0.01:
				_facing_dir = incoming.normalized()
		elif assist:
			move_vec = _receive_step(move_vec)
		if not _drag_dir.is_zero_approx():
			# Keep facing the defender while rolling backwards, then release the stick.
			move_vec=_drag_dir*(0.34+0.36*sin(PI*_skill_dash_timer/0.35))
		elif _skill_dash_timer>0 and not _cut.is_zero_approx():
			var drive := move_vec.normalized() if move_vec.length()>0.1 else -global_basis.z
			var burst := sin(PI*clampf((0.35-_skill_dash_timer)/0.27,0,1))
			if _feint:
				var exit_weight := smoothstep(0.0,0.09,0.35-_skill_dash_timer)
				move_vec=(drive*0.42+_cut*0.58).normalized()*lerpf(0.26,1.0,exit_weight)
			else:
				move_vec = (drive+_cut*burst*0.82).normalized()
		var move_len := move_vec.length()
		if move_len > 1.0:
			move_vec /= move_len
			move_len = 1.0

		var wants_sprint: bool = cmd.sprint and move_len > 0.1 and current_stamina > 5.0
		if wants_sprint:
			current_stamina = maxf(0.0, current_stamina - stats.get_stamina_drain_rate() * delta)
		else:
			current_stamina = minf(100.0, current_stamina + stats.get_stamina_regen_rate() * delta)

		var target_speed: float = stats.get_max_speed()
		if not is_human:
			target_speed *= GameManager.get_ai_difficulty_speed_mult()
			if role!="GK" and not NetworkManager.is_online():
				target_speed *= 0.87 if GameManager.team_size==5 else (0.89 if GameManager.team_size==7 else 0.92)
		if wants_sprint:
			target_speed *= stats.get_sprint_multiplier()
		if owns_ball:
			target_speed *= 0.88
			if first_touch_left > 0 and not cmd.skill_dash:
				target_speed *= 1.0-0.34*first_touch_left/0.32
		if not _drag_dir.is_zero_approx():
			target_speed=minf(target_speed,5.0)
		elif _skill_dash_timer > 0.0:
			target_speed *= 1.20 if not _cut.is_zero_approx() else 1.34
		if is_on_fire:
			target_speed *= 1.12

		if owns_ball and not is_gk_holding:
			if not wants_sprint and _skill_dash_timer <= 0:
				target_speed *= 1.0-0.19*crowd_pressure
			# Plant before pivoting so the next step does not leave the ball behind.
			var alignment := (-global_basis.z).dot(move_vec.normalized())
			if _drag_dir.is_zero_approx():
				target_speed *= smoothstep(0.0,0.9,alignment)
		var target_vel := move_vec * target_speed
		var accel: float = 14.0 if move_len > 0.05 else 18.0
		var step := maxf(82.0 if owns_ball else 0.0, accel * target_speed) * delta
		velocity.x = move_toward(velocity.x, target_vel.x, step)
		velocity.z = move_toward(velocity.z, target_vel.z, step)
		velocity.y = 0.0

		if not _drag_dir.is_zero_approx():
			_facing_dir=-global_basis.z
		elif meeting or (local_carry and move_len < 0.18 and pressing.length_squared()>0.025):
			pass
		elif role == "GK" and not is_human and _is_in_own_penalty_box() and ball_ref != null:
			var attack := float(GameManager.get_attack_dir_z(team))
			var across := clampf((ball_ref.global_position.x-global_position.x)*0.13,-0.62,0.62)
			_facing_dir = Vector3(across,0,attack).normalized()
		elif move_len > 0.05 and (not assist or move_vec == original):
			_facing_dir = move_vec.normalized()
		elif not is_human and not owns_ball and ball_ref != null:
			var look := ball_ref.global_position - global_position
			look.y = 0.0
			if look.length_squared() > 0.025:
				_facing_dir = look.normalized()

	var lean := -global_basis.x.dot(velocity.limit_length(8))*0.035-pressure_side*0.115
	if _feint:
		lean+=global_basis.x.dot(_cut)*0.27*smoothstep(0.21,0.33,_skill_dash_timer)
	_bank = lerpf(_bank,lean,1-exp(-12*delta))
	if not snapshot or not close_players.is_empty():
		_apply_player_separation(delta,snapshot)
	if staged:
		_pending_command = cmd
		return
	commit_motion(delta)
	_resolve_command(cmd,delta)


func commit_motion(delta: float, flat_bounds := Vector2.ZERO) -> void:
	# Offline team pitches only have layer-1 obstacles on the perimeter.
	# Player-player contact uses the shared separation snapshot on layer 2.
	var start := global_position
	var end := start + velocity * delta
	if start.y == 0 and end.y == 0 and maxf(absf(start.x),absf(end.x)) < flat_bounds.x and maxf(absf(start.z),absf(end.z)) < flat_bounds.y:
		if start != end:
			global_position = end
	else:
		move_and_slide()
		_clamp_to_pitch()
	_update_facing(delta)

func needs_contact() -> bool:
	# Horizontal keep-out includes keeper dives, first touches and headers.
	# Always finish actions and requests, including those away from the ball.
	if contact_distance <= 2.5*2.5 or ball_ref.owner_player == self or _pending_tackle or _pending_distribution or _action != "":
		return true
	if _pending_command and (_pending_command.call_pass or _pending_command.tackle):
		return true
	_pending_command = null
	return false


func commit_contact(delta: float) -> void:
	if _pending_distribution and ball_ref.owner_player == self:
		_perform_pass(Vector3(0,0,GameManager.get_attack_dir_z(team)))
	if _pending_tackle:
		_try_steal_ball()
	_resolve_command(_pending_command,delta)
	_pending_command = null


func _resolve_command(cmd: PlayerCommand, delta: float) -> void:
	var owns_ball: bool = ball_ref != null and ball_ref.owner_player == self
	# Auto-pickup loose ball (with GK catch/parry in own penalty box)
	if ball_ref != null and ball_ref.owner_player == null and not ball_ref.goal_locked and not (ball_ref.last_kicker == self and ball_ref.pickup_cooldown > 0.0):
		var to_ball := ball_ref.global_position - global_position
		var horiz_dist := Vector2(to_ball.x, to_ball.z).length()
		if role == "GK" and _is_in_own_penalty_box():
			var ball_speed: float = ball_ref.velocity.length()
			var gk_reach: float = (1.08 if _gk_dive_timer > 0.0 else 0.78) * GameManager.get_gk_reach_mult()
			if ball_speed > 26.0:
				gk_reach = minf(gk_reach, 0.62)
			var top := 2.07 + 0.52*sin(PI*_high_reach/0.46)
			if _gk_dive_timer>0:
				top = clampf(_save_height+0.72,1.05,2.46)
			if keeper_recovery>0:
				gk_reach *= 0.78
			if horiz_dist < gk_reach and ball_ref.global_position.y < top:
				anticipate_save(ball_ref.global_position.y,ball_speed,0.0,to_ball.x)
				if ball_speed > 16.0:
					AudioManager.play_contact("glove",ball_speed)
					# Parry hard shot outward away from goal
					var out_z: float = GameManager.get_attack_dir_z(team)
					var side_x: float = signf(to_ball.x) if absf(to_ball.x) > 0.1 else (1.0 if global_position.x >= 0.0 else -1.0)
					if absf(global_position.x)>0.7:
						side_x = signf(global_position.x)
					var deflect_dir := Vector3(side_x, 0.22, out_z * 0.55).normalized()
					_save_point = ball_ref.global_position
					keeper_recovery = 0.26
					_gk_dive_timer = minf(_gk_dive_timer,0.16)
					_gk_dive_cooldown = minf(_gk_dive_cooldown,0.43)
					ball_ref.kick(deflect_dir * (ball_speed * 0.55), self)
					ball_ref.pickup_cooldown = 0.35
					EventBus.match_event.emit("GREAT SAVE!", Color(0.2, 0.9, 1.0))
				elif ball_ref.claim(self):
					if ball_speed > 3.0:
						AudioManager.play_contact("glove",ball_speed)
					owns_ball = true
					is_gk_holding = true
					gk_hold_timer = 2.0
					ball_ref.steal_immunity = 2.2
					if ball_speed > 10.0:
						EventBus.match_event.emit("GREAT SAVE!", Color(0.2, 0.9, 1.0))
		elif horiz_dist < 0.75 and ball_ref.global_position.y < (0.64 if ball_ref.intended_receiver == self and ball_ref.velocity.y < 0 else 0.4):
			var contact := touch_boot()
			if ball_ref.intended_receiver == self:
				ball_ref.record_trap(self,contact)
			if contact and ball_ref.claim(self):
				owns_ball = true

	# Buffer the requested action through the backswing. Recheck possession
	# and the boot collision at impact, even for first-time attempts.
	if ball_ref == null or ball_ref.goal_locked:
		_action = ""
		return
	if _action != "" and ball_ref.owner_player != null and not owns_ball:
		_football_left = 0
		_action = ""
		pass_receiver = null
	var height := ball_ref.global_position.y
	var distance := global_position.distance_to(ball_ref.global_position)
	if not owns_ball and ball_ref.owner_player == null and height >= 1.2 and height <= 2.25 and distance < 2.4 and Vector2(ball_ref.position.x-position.x, ball_ref.position.z-position.z).length() < 0.52 and (_shoot_buffer_timer > 0 or cmd.kick_pass):
		_shoot_buffer_timer = 0
		_action = ""
		_perform_header(cmd.aim_dir)
		return
	if owns_ball and _return_left>0 and _action=="":
		_return_left = 0
		cmd.kick_pass = true
		cmd.aim_dir = _return_dir
	if _action == "" and (owns_ball or (ball_ref.owner_player == null and distance < 1.25)):
		if _shoot_buffer_timer > 0 or cmd.kick_cross or cmd.kick_pass:
			_action = "shot" if _shoot_buffer_timer > 0 else ("cross" if cmd.kick_cross else "pass")
			_shoot_buffer_timer = 0
			_windup = 0.085 if _action == "shot" else 0.055
			_kick_anim_timer = 0.27
			_strike_strength = 0.0
			_strike_aim = _buffered_aim if _action == "shot" else cmd.aim_dir
			_football_left = 0
			if is_gk_holding and _action in ["pass","shot"]:
				prepare_distribution(pass_receiver if _action=="pass" else null,_windup)
			elif _action=="pass" and not is_gk_holding:
				_start_football_clip("Pass",0.08-_windup)
			elif _action=="shot" and role!="GK" and height>=0.84 and height<=1.16:
				_start_football_clip("Scissor",0.165-_windup)
			if is_human and _action == "pass":
				pass_receiver = find_best_pass_target(_strike_aim)
			_spin = _buffered_spin if _action=="shot" else cmd.curve_input
			_chip = _action=="shot" and _buffered_chip
			_through = _action=="pass" and cmd.through_pass
			_shot_power = _buffered_shoot_power
	if _action != "":
		_windup -= delta
		if _windup <= 0 and (is_gk_holding or touch_boot()):
			_shoot_buffer_timer = 0.0
			var action := _action
			if action != "pass":
				pass_receiver = null
			_action = ""
			match action:
				"shot": _perform_shoot(_strike_aim, _shot_power, _spin, height > 0.5 and not is_gk_holding)
				"cross": _perform_cross(_strike_aim, _spin)
				"pass": _perform_pass(_strike_aim)
			return
		if _windup < -0.20:
			_football_left = 0
			pass_receiver = null
			_action = ""
	if not owns_ball:
		if cmd.tackle and _tackle_cooldown <= 0.0 and _tackle_timer <= 0.0:
			_start_tackle(cmd.aim_dir)
		if cmd.call_pass and _call_pass_cooldown <= 0.0:
			_call_pass_cooldown = 0.75
			EventBus.pass_requested.emit(self)


func _nearest_pressure() -> Vector3:
	var best := 2.15*2.15
	var nearest := Vector3.ZERO
	for opponent in all_players_ref:
		if not is_instance_valid(opponent) or opponent.team==team:
			continue
		var gap: Vector3 = opponent.global_position-global_position
		gap.y = 0
		if gap.length_squared()<best:
			best = gap.length_squared()
			nearest = gap
	return nearest


func blocks_tackle_from(challenger: Vector3) -> bool:
	# A boot cannot travel straight through the carrier to reach the ball.
	var end := ball_ref.global_position
	end.y = global_position.y
	challenger.y = global_position.y
	if (end-global_position).dot(challenger-global_position)>=0:
		return false
	var closest := Geometry3D.get_closest_point_to_segment(global_position,challenger,end)
	var radius := 0.22
	if is_human and not NetworkManager.is_online():
		var planted := 1.0-smoothstep(2.0,6.5,velocity.length())
		radius += planted*(0.060+absf(pressure_side)*0.085+crowd_pressure*0.075+0.04*first_touch_left/0.32)
	return closest.distance_squared_to(global_position)<radius*radius


var close_players: Array[PlayerController] = []

func _apply_player_separation(delta: float, snapshot := false) -> void:
	var sep := Vector3.ZERO
	var candidates: Array = close_players if snapshot else all_players_ref
	for node in candidates:
		if node == self or not is_instance_valid(node) or not (node is PlayerController):
			continue
		var other: PlayerController = node as PlayerController
		var diff := global_position - other.global_position
		diff.y = 0.0
		var dist_sq := diff.length_squared()
		if dist_sq >= 0.85*0.85:
			continue
		var dist := sqrt(dist_sq)
		var normal := diff/dist if dist>0.001 else Vector3.RIGHT*(1 if net_slot_id>other.net_slot_id else -1)
		var approach := minf(0.0,velocity.dot(normal))
		var compression := 1.0-smoothstep(0.47,0.85,dist)
		# Absorb inward motion, preserving the tangential part of a shoulder run.
		var yield_factor := 1.0
		if is_human and ball_ref and ball_ref.owner_player == self and other.team != team and not NetworkManager.is_online():
			if blocks_tackle_from(other.global_position):
				yield_factor = lerpf(0.35,1.0,smoothstep(1.5,5.5,velocity.length()))
		sep += normal*((0.85-dist)*7.0*yield_factor-approach*compression)
	velocity += sep.limit_length(10.0)*minf(1.0,delta*60)


func _get_pitch_length() -> float:
	if GameManager and GameManager.has_method("get_pitch_length"):
		return GameManager.get_pitch_length()
	return MatchRules.PITCH_LENGTH


func _get_pitch_width() -> float:
	if GameManager and GameManager.has_method("get_pitch_width"):
		return GameManager.get_pitch_width()
	return MatchRules.PITCH_WIDTH


func _clamp_to_pitch() -> void:
	var half_w: float = _get_pitch_width() * 0.5 - 0.5
	var half_l: float = _get_pitch_length() * 0.5 - 0.55
	var pos := global_position
	if pos.y != 0 or absf(pos.x) > half_w or absf(pos.z) > half_l:
		global_position = Vector3(clampf(pos.x,-half_w,half_w),0,clampf(pos.z,-half_l,half_l))


func ignite_on_fire(duration: float = 12.0) -> void:
	is_on_fire = true
	on_fire_timer = duration
	current_stamina = 100.0
	if _indicator_ring != null:
		_indicator_ring.visible = true
		var fire_mat := StandardMaterial3D.new()
		fire_mat.albedo_color = Color(1.0, 0.58, 0.12)
		fire_mat.emission_enabled = true
		fire_mat.emission = Color(1.0, 0.35, 0.05)
		fire_mat.emission_energy_multiplier = 2.4
		fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_indicator_ring.set_surface_override_material(0, fire_mat)
	EventBus.match_event.emit("ON FIRE! +12% BOOST", Color(1.0, 0.45, 0.1))


func _restore_indicator_ring_color() -> void:
	if _indicator_ring == null:
		return
	_indicator_ring.visible = is_human
	if is_human:
		var ring_mat := StandardMaterial3D.new()
		ring_mat.albedo_color = Color(0.15, 0.95, 0.85)
		ring_mat.emission_enabled = true
		ring_mat.emission = Color(0.10, 0.85, 0.95)
		ring_mat.emission_energy_multiplier = 1.4
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_indicator_ring.set_surface_override_material(0, ring_mat)


func _update_facing(delta: float) -> void:
	if _facing_dir.length_squared() < 0.001:
		return
	var target_yaw: float = atan2(-_facing_dir.x, -_facing_dir.z)
	if ball_ref != null and ball_ref.owner_player == self and not is_gk_holding:
		rotation.y = rotate_toward(rotation.y,target_yaw,7.5*delta)
	else:
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-16.0 * delta))


func reach_high() -> void:
	if role == "GK" and _jump_lock <= 0 and _gk_dive_timer <= 0 and not is_gk_holding:
		_high_reach = 0.46
		_jump_lock = 0.75


func _keeper_pose(delta: float) -> void:
	var phase := 1.0-_gk_dive_timer/0.45
	var dive := smoothstep(0,0.42,phase)*(1.0-smoothstep(0.68,1,phase))
	var leap := sin(PI*_high_reach/0.46)
	var local_side := global_basis.x.dot(Vector3.RIGHT)*_gk_dive_dir_x
	var tilt := 0.0 if _football_left>0 else -local_side*dive*lerpf(1.23,0.48,clampf(_save_height/2.3,0,1))
	var lift := leap*0.38 + dive*maxf(0.0,_save_height-1.6)*0.34
	var follow := sin(PI*_throw_time/0.36)
	var authored := _has_keeper_motion() and _anim_player.current_animation.begins_with("GK/")
	if authored:
		lift = 0.0
		follow = 0.0
	var blend := 1-exp(-20*delta)
	_visuals.rotation.z = lerpf(_visuals.rotation.z,tilt,blend)
	_visuals.rotation.x = lerpf(_visuals.rotation.x,0.0 if authored else -0.12-0.20*follow,blend)
	_visuals.position.y = lerpf(_visuals.position.y,lift,blend)
	if not is_instance_valid(_boot):
		return
	var front := -global_basis.z
	var hands := global_position + front*0.55 + Vector3.UP*0.96
	if is_gk_holding:
		hands = ball_ref.global_position
	elif _throw_time>0:
		hands += _throw_dir*follow*0.65 + Vector3.UP*0.3
	elif keeper_recovery > 0.10:
		hands = _save_point
	elif _gk_dive_timer>0:
		hands.x = _gk_dive_target_x + _gk_dive_dir_x*0.26
		hands.y = maxf(0.18,_save_height)
	elif leap>0:
		hands += Vector3.UP*leap*1.68
	elif ball_ref != null and ball_ref.global_position.distance_to(global_position)<2.4:
		hands = ball_ref.global_position
	_boot.glove_target = hands
	_boot.glove_width = 0.13 if is_gk_holding else lerpf(0.52,0.17,maxf(leap,dive))
	_boot.glove_right = global_basis.x


func trigger_gk_dive(target_x: float, height: float = 0.8) -> void:
	if role != "GK" or _gk_dive_cooldown > 0.0 or _gk_dive_timer > 0.0 or is_gk_holding:
		return
	var max_goal_x: float = MatchRules.GOAL_WIDTH * 0.46
	var clamped_x: float = clampf(target_x, -max_goal_x, max_goal_x)
	var lunge_target: float = clampf(clamped_x, global_position.x - 2.15, global_position.x + 2.15)
	_gk_dive_target_x = clampf(lunge_target, -max_goal_x, max_goal_x)
	var dx: float = _gk_dive_target_x - global_position.x
	if absf(dx) < 0.15:
		if _has_keeper_motion():
			anticipate_save(height,0,0.1,dx)
		elif height<0.65 and _football_left<=0:
			_start_football_clip("Low")
		return
	_save_height = height
	_gk_dive_dir_x = signf(dx)
	_gk_dive_timer = 0.45
	if _has_keeper_motion():
		var side := "L" if global_basis.x.x*dx<0 else "R"
		_keeper_action(("Block" if height<0.65 and absf(dx)<1.1 else "Save")+side)
	elif height<0.65 and absf(dx)<0.90:
		_start_football_clip("Low")
	else:
		_start_football_clip("DiveL" if global_basis.x.x*dx<0 else "DiveR")
	_gk_dive_cooldown = 0.85


func _is_in_own_penalty_box() -> bool:
	var length := _get_pitch_length()
	var box: Vector2 = MatchRules.markings(length).box
	var depth := length*0.5 + global_position.z*GameManager.get_attack_dir_z(team)
	return absf(global_position.x) <= box.x*0.5 and depth >= 0.0 and depth <= box.y


func _perform_cross(aim_dir: Vector3, curve_spin: float = 0.0) -> void:
	if ball_ref == null:
		return
	var target_goal_z: float = GameManager.get_attack_dir_z(team) * _get_pitch_length() * 0.5
	var box_target := Vector3(0.0, 0.0, target_goal_z * 0.72)
	var to_box := box_target - global_position
	to_box.y = 0.0
	var cross_dir := to_box.normalized() if to_box.length_squared() > 0.01 else _facing_dir
	var flat_aim := Vector3(aim_dir.x, 0.0, aim_dir.z)
	if flat_aim.length_squared() > 0.05:
		cross_dir = cross_dir.lerp(flat_aim.normalized(), 0.45).normalized()
	var horiz_speed: float = lerpf(15.0, 19.0, clampf(float(stats.pass_stat - 1) / 98.0, 0.0, 1.0))
	var vert_loft: float = randf_range(9.0, 10.5)
	var impulse := Vector3(cross_dir.x * horiz_speed, vert_loft, cross_dir.z * horiz_speed)
	var spin: float = curve_spin if absf(curve_spin) > 0.1 else (-0.45 * signf(global_position.x))
	ball_ref.kick(impulse, self, false, spin)
	_football_left = 0
	_strike_clip = "Shoot_Right"
	_pro_clip = "Anim_Cross"
	_strike_duration = 0.40
	_strike_strength = 0.9
	_kick_anim_timer = _strike_duration
	if AudioManager:
		AudioManager.play_kick(1.05,"cross")


func _perform_header(aim_dir: Vector3) -> void:
	if ball_ref == null:
		return
	var target_goal_z: float = GameManager.get_attack_dir_z(team) * _get_pitch_length() * 0.5
	var to_goal := Vector3(0.0, 0.0, target_goal_z) - global_position
	to_goal.y = 0.0
	var head_dir := to_goal.normalized() if to_goal.length_squared() > 0.01 else _facing_dir
	var flat_aim := Vector3(aim_dir.x, 0.0, aim_dir.z)
	if flat_aim.length_squared() > 0.05:
		head_dir = flat_aim.normalized() if is_human else head_dir.lerp(flat_aim.normalized(), 0.5).normalized()
	var height_scale: float = clampf(float(_last_dna.get("height_scale", 1.0)), 0.85, 1.15)
	var horiz_speed: float = 24.0 * height_scale
	var impulse := Vector3(head_dir.x * horiz_speed, 1.2, head_dir.z * horiz_speed)
	if not GameManager.is_penalty_shootout:
		shot_attempts += 1
	ball_ref.kick(impulse, self, true, 0.0, true)
	_header_timer = 0.35
	if AudioManager:
		AudioManager.play_kick(1.2)
	EventBus.match_event.emit("Ã¢Å¡Â¡ HEADER!", Color(0.3, 0.95, 1.0))


func _perform_shoot(aim_dir: Vector3, shoot_power: float = 1.0, curve_spin: float = 0.0, is_volley: bool = false) -> void:
	if ball_ref == null:
		return
	var was_gk_holding: bool = is_gk_holding
	is_gk_holding = false
	gk_hold_timer = 0.0
	var target_goal_z: float = GameManager.get_attack_dir_z(team) * _get_pitch_length() * 0.5
	var goal_pos := Vector3(0.0, 0.0, target_goal_z)
	var to_goal := goal_pos - global_position
	to_goal.y = 0.0
	var shoot_dir := to_goal.normalized() if to_goal.length_squared() > 0.01 else _facing_dir

	var flat_aim := Vector3(aim_dir.x, 0.0, aim_dir.z)
	if flat_aim.length_squared() > 0.05:
		shoot_dir = flat_aim.normalized() if is_human else shoot_dir.lerp(flat_aim.normalized(), 0.88).normalized()

	var power_mult: float = clampf(shoot_power, 0.85, 2.0)
	var charge_t: float = clampf((power_mult - 0.95) / 1.0, 0.0, 1.0)
	var stat_bonus: float = lerpf(0.90, 1.15, clampf(float(stats.shot - 1) / 98.0, 0.0, 1.0))
	var horiz_speed: float = lerpf(19.0, 31.0, charge_t) * stat_bonus
	if is_on_fire:
		horiz_speed *= 1.12
	if is_volley:
		horiz_speed *= 1.18
	var vert_loft: float = lerpf(3.5, 6.8, charge_t) + (1.2 if was_gk_holding else 0.0)
	if _chip:
		horiz_speed *= 0.65
		vert_loft = lerpf(7.6,10.4,charge_t)
		curve_spin = 0
		_chip = false
	elif absf(curve_spin)>0.1 and is_human:
		horiz_speed *= 0.92
	var impulse := Vector3(shoot_dir.x * horiz_speed, vert_loft, shoot_dir.z * horiz_speed)
	var is_power_shot: bool = power_mult >= 1.35 or is_volley
	if not GameManager.is_penalty_shootout:
		shot_attempts += 1
	ball_ref.kick(impulse, self, is_power_shot, curve_spin, true)
	_football_left = 0
	_strike_clip = "Shoot_Right"
	_pro_clip = "Anim_Shot"
	if was_gk_holding:
		_keeper_action("Punt",0.30)
	_strike_duration = 0.36
	_strike_strength = 1.0
	_kick_anim_timer = _strike_duration
	if is_volley:
		_volley_anim_timer = 0.3
		if ball_ref.global_position.y>=0.84 and role!="GK":
			_start_football_clip("Scissor",0.165)
		if AudioManager:
			AudioManager.play_kick(1.8)
		EventBus.match_event.emit("Ã¢Å¡Â¡ VOLLEY SHOT!", Color(1.0, 0.35, 0.85))
		EventBus.camera_shake_requested.emit(0.32, 0.22)
	else:
		if AudioManager:
			AudioManager.play_kick(power_mult)
		if is_power_shot:
			EventBus.match_event.emit("POWER SHOT!", Color(1.0, 0.65, 0.15))
			EventBus.camera_shake_requested.emit(0.28, 0.18)


func pass_route(mate: Node3D) -> Vector3:
	var offset := mate.global_position - ball_ref.global_position
	offset.y = 0
	var run: Vector3 = mate.velocity
	run.y = 0
	var time := clampf(offset.length()/15.0,0.22,1.05)
	var route := offset + (run*time*0.65).limit_length(3.0)
	# Rolling resistance removes roughly 0.91 m/s per metre at pass speed.
	var pace := clampf(5.0 + route.length()*0.97,7.0,35.0)
	return route.normalized()*pace


func _perform_pass(aim_dir: Vector3) -> void:
	var allow_lead := GameManager.team_size >= 7 and not NetworkManager.is_online() and not GameManager.is_boss_duel
	var through := _through and not is_gk_holding and (is_human or allow_lead)
	var arrival := 0.0
	_through = false
	var space := Vector3.ZERO
	if ball_ref == null:
		return
	var was_gk_holding: bool = is_gk_holding
	is_gk_holding = false
	gk_hold_timer = 0.0
	var flat_aim := Vector3(aim_dir.x, 0.0, aim_dir.z)
	var pass_dir := flat_aim.normalized() if flat_aim.length_squared() > 0.05 else _facing_dir

	var best_teammate: PlayerController = pass_receiver as PlayerController
	pass_receiver = null
	if is_human and best_teammate == null:
		best_teammate = _find_best_teammate(pass_dir)
	var power: float = stats.get_pass_power()

	if best_teammate != null:
		var route := pass_route(best_teammate)
		if through and not is_human:
			# Recheck the run at contact. Keep the normal pass if the gap closed.
			var attack := GameManager.get_attack_dir_z(team)
			var run_speed := best_teammate.velocity.z * attack
			var distance := global_position.distance_to(best_teammate.global_position)
			var lead_time := clampf(distance / maxf(route.length(), 1.0), 0.4, 0.75)
			space = best_teammate.position + Vector3(clampf(best_teammate.velocity.x * 0.35,-1.2,1.2),0,attack*clampf(run_speed*lead_time,1.5,3.4))
			through = run_speed > 1.0 and space.z*attack < _get_pitch_length()*0.5-4.5 and absf(space.x) < _get_pitch_width()*0.5-1.5
			if through:
				for rival in all_players_ref:
					if rival.team == team:
						continue
					var nearest := Geometry3D.get_closest_point_to_segment(rival.position,ball_ref.position,space)
					var time_to_lane := ball_ref.position.distance_to(nearest) / maxf(route.length(), 1.0)
					var point: Vector3 = rival.position + rival.velocity * minf(time_to_lane, 0.45)
					if point.distance_to(space) < 2.6 or point.distance_to(Geometry3D.get_closest_point_to_segment(point,ball_ref.position,space)) < 1.25 + time_to_lane * 0.9:
						through = false
						break
		if through and is_human:
			space = best_teammate.position + Vector3(0,0,GameManager.get_attack_dir_z(team))*clampf(_get_pitch_length()*0.07,2.5,5.0)
			space.x = clampf(space.x,1-_get_pitch_width()*0.5,_get_pitch_width()*0.5-1)
			space.z = clampf(space.z,1-_get_pitch_length()*0.5,_get_pitch_length()*0.5-1)
		if through:
			var lead := (space-ball_ref.position).slide(Vector3.UP)
			var pace := clampf(4.0+lead.length()*0.91,7.0,35.0)
			if not is_human:
				# Match the reception window to the rolling ball, including the lead.
				pace = clampf(6.0 + lead.length()*0.97, 7.0, 35.0)
				arrival = -log(maxf(0.05,1.0-0.91*lead.length()/pace))/0.91
			route = lead.normalized()*pace
		power = route.length()
		pass_dir = route.normalized()

	if was_gk_holding:
		_throw_time = 0.36
		_throw_dir = pass_dir
	var lift: float = (0.035 if power<19 and best_teammate!=null else 0.20) if was_gk_holding else 0.008
	var impulse := (pass_dir + Vector3(0.0, lift, 0.0)).normalized() * power
	passes_played += 1
	ball_ref.kick(impulse, self)
	if best_teammate != null:
		if through:
			ball_ref.plan_reception(best_teammate,space)
		else:
			ball_ref.intended_receiver = best_teammate
		ball_ref.pass_window = clampf(global_position.distance_to(best_teammate.global_position) / power * 1.6 + 0.22, 0.45, 2.0)
		if arrival > 0.0:
			ball_ref.pass_window = clampf(arrival + 0.35, 0.6, 2.4)
	if was_gk_holding:
		var key := "Punt" if best_teammate==null else ("Roll" if power<19 else "Throw")
		_keeper_action(key,0.30 if key=="Punt" else 0.26)
	else:
		_start_football_clip("Pass",0.08)
	_strike_clip = "Pass_Right"
	_pro_clip = "Anim_Pass"
	_strike_duration = 0.28
	_strike_strength = 0.62
	_kick_anim_timer = _strike_duration
	if AudioManager:
		AudioManager.play_kick(0.85,"pass")


func _find_best_teammate(aim_dir: Vector3) -> PlayerController:
	var best: PlayerController = null
	var best_score: float = -1.0
	for node in all_players_ref:
		if not is_instance_valid(node) or not (node is PlayerController):
			continue
		var p: PlayerController = node as PlayerController
		if p == self or p.team != team:
			continue
		var to_p := p.global_position - global_position
		to_p.y = 0.0
		var dist := to_p.length()
		if dist < 1.5 or dist > 30.0:
			continue
		var alignment := aim_dir.dot(to_p / dist)
		if alignment <= 0.45:
			continue
		var score := alignment * 7.0 - dist / 32.0
		if crowd_pressure > 0.15 and ball_ref and ball_ref.owner_player == self:
			var origin := ball_ref.global_position
			var end := origin + pass_route(p).normalized()*dist
			for defender in all_players_ref:
				if not is_instance_valid(defender) or defender.team == team:
					continue
				var q: Vector3 = defender.global_position + defender.velocity*0.13
				if q.distance_to(Geometry3D.get_closest_point_to_segment(q,origin,end)) < 0.85:
					score -= 2.2*crowd_pressure
					break
		if score > best_score:
			best_score = score
			best = p
	return best


func _start_tackle(aim_dir: Vector3) -> void:
	var flat_aim := Vector3(aim_dir.x, 0.0, aim_dir.z)
	if flat_aim.length_squared() > 0.05:
		_tackle_dir = flat_aim.normalized()
	elif ball_ref != null:
		var to_ball := ball_ref.global_position - global_position
		to_ball.y = 0.0
		_tackle_dir = to_ball.normalized() if to_ball.length_squared() > 0.01 else _facing_dir
	else:
		_tackle_dir = _facing_dir

	_facing_dir = _tackle_dir
	_tackle_timer = 0.22
	_tackle_cooldown = 0.85
	if AudioManager:
		AudioManager.play_tackle()
	_try_steal_ball()


func _try_steal_ball() -> void:
	if ball_ref == null or ball_ref.owner_player == null:
		return
	if ball_ref.owner_player == self or ball_ref.steal_immunity > 0.0:
		return
	if ball_ref.owner_player.get("is_gk_holding") == true:
		return
	if ball_ref.owner_player is PlayerController:
		var carrier: PlayerController = ball_ref.owner_player as PlayerController
		if carrier.team==team or carrier.is_gk_holding:
			return
		var shielded := carrier.blocks_tackle_from(global_position)
		if not NetworkManager.is_online() and not GameManager.is_practice_mode and not GameManager.is_boss_duel and not GameManager.is_penalty_shootout:
			if not GameManager.is_match_active:
				return
			var severity := tackle_contact(carrier,shielded)
			if severity>0:
				if _foul_cooldown<=0:
					_foul_cooldown=0.9
					_tackle_timer=0
					EventBus.foul_committed.emit(self,carrier.team,carrier.global_position,severity==2)
				return
		if shielded:
			return
	var dist := Vector2(
		ball_ref.global_position.x - global_position.x,
		ball_ref.global_position.z - global_position.z
	).length()
	var effective_reach: float = stats.get_tackle_reach() if is_human else 1.35
	if dist <= effective_reach and touch_boot():
		if ball_ref.force_claim(self):
			_tackle_timer = 0.0


# 0 clean or missed, 1 careless, 2 reckless. Compare the lunge path to the ball and body.
func tackle_contact(carrier:PlayerController,shielded:bool) -> int:
	var body := (carrier.global_position-global_position).slide(Vector3.UP)
	var distance := body.length()
	if distance>1.08 or distance<0.01 or _tackle_dir.dot(body.normalized())<0.78:
		return 0
	var to_ball:Vector3=(ball_ref.global_position-global_position).slide(Vector3.UP)
	var behind := body.normalized().dot(-carrier.global_basis.z)>0.62
	var body_first := body.dot(_tackle_dir)+0.06<to_ball.dot(_tackle_dir)
	if not body_first and not shielded:
		return 0
	if behind and body_first and distance<0.92:
		return 2
	return 1 if distance<0.78 or (behind and shielded) else 0
