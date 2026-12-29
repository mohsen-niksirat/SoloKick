class_name CameraRig
extends Node3D

enum CameraMode {
	THIRD_PERSON,
	BROADCAST,
	PRO_HIGH,
	TOP_DOWN
}

const MODE_NAMES: Array[String] = [
	"THIRD_PERSON",
	"BROADCAST",
	"PRO_HIGH",
	"TOP_DOWN"
]

@export var current_mode: CameraMode = CameraMode.THIRD_PERSON
@export var follow_speed: float = 7.0
@export var look_speed: float = 10.0

var target_player: Node3D = null
var ball_ref: Node3D = null

@onready var camera: Camera3D = $Camera3D

var _current_look_target: Vector3 = Vector3.ZERO
var _shake_intensity: float = 0.0
var _shake_timer: float = 0.0
var _shake_duration: float = 0.2
var _base_fov: float = 55.0
var _goal_zoom_timer: float = 0.0

func trigger_goal_zoom(duration: float = 1.1) -> void:
	_goal_zoom_timer = maxf(duration, 0.1)

func add_shake(intensity: float = 0.25, duration: float = 0.2) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_duration = maxf(duration, 0.05)
	_shake_timer = _shake_duration

func _ready() -> void:
	if GameManager != null:
		var saved_cam: int = clampi(int(GameManager.get("selected_camera_mode")), 0, MODE_NAMES.size() - 1)
		current_mode = saved_cam as CameraMode
	if camera != null:
		camera.current = true
		_base_fov = camera.fov
	if EventBus.has_signal("camera_mode_changed"):
		EventBus.camera_mode_changed.emit(get_mode_name())
	if EventBus.has_signal("camera_shake_requested"):
		EventBus.camera_shake_requested.connect(add_shake)

func setup(p_player: Node3D, p_ball: Node3D) -> void:
	target_player = p_player
	ball_ref = p_ball
	if target_player != null:
		_current_look_target = target_player.global_position
		_snap_camera()

func get_mode_name() -> String:
	return MODE_NAMES[int(current_mode)]

func cycle_camera() -> void:
	current_mode = ((int(current_mode) + 1) % MODE_NAMES.size()) as CameraMode
	if EventBus.has_signal("camera_mode_changed"):
		EventBus.camera_mode_changed.emit(get_mode_name())

func _snap_camera() -> void:
	if camera == null or target_player == null:
		return
	var desired: Dictionary = _compute_camera_pose()
	camera.global_position = desired["pos"]
	_current_look_target = desired["look"]
	camera.look_at(_current_look_target, Vector3.UP)

func _physics_process(delta: float) -> void:
	if camera == null or target_player == null or not is_instance_valid(target_player):
		return

	var desired: Dictionary = _compute_camera_pose()
	var desired_pos: Vector3 = desired["pos"]
	var desired_look: Vector3 = desired["look"]

	var t_pos: float = clampf(follow_speed * delta, 0.0, 1.0)
	var t_look: float = clampf(look_speed * delta, 0.0, 1.0)

	camera.global_position = camera.global_position.lerp(desired_pos, t_pos)
	_current_look_target = _current_look_target.lerp(desired_look, t_look)

	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		var falloff: float = _shake_timer / maxf(_shake_duration, 0.01)
		var mag: float = _shake_intensity * falloff
		camera.global_position += Vector3(randf_range(-mag, mag), randf_range(-mag, mag), 0.0)
		if _shake_timer <= 0.0:
			_shake_intensity = 0.0

	if _goal_zoom_timer > 0.0:
		_goal_zoom_timer = maxf(0.0, _goal_zoom_timer - delta)
		camera.fov = lerpf(camera.fov, 42.0, clampf(8.0 * delta, 0.0, 1.0))
	elif absf(camera.fov - _base_fov) > 0.05:
		camera.fov = lerpf(camera.fov, _base_fov, clampf(5.0 * delta, 0.0, 1.0))

	if camera.global_position.distance_squared_to(_current_look_target) > 0.01:
		var up_vec: Vector3 = Vector3.UP
		if current_mode == CameraMode.TOP_DOWN:
			up_vec = Vector3(0.0, 0.0, -1.0)
		camera.look_at(_current_look_target, up_vec)

func _compute_camera_pose() -> Dictionary:
	var p_pos: Vector3 = target_player.global_position
	var b_pos: Vector3 = ball_ref.global_position if (ball_ref != null and is_instance_valid(ball_ref)) else p_pos
	var focus: Vector3 = p_pos.lerp(b_pos, 0.25)

	var attack_z: float = -1.0
	if GameManager != null and GameManager.has_method("get_attack_dir_z"):
		attack_z = float(GameManager.get_attack_dir_z(target_player.team if target_player is PlayerController else MatchRules.TEAM_BLUE))

	match current_mode:
		CameraMode.THIRD_PERSON:
			# Behind player relative to Blue's current attack direction
			return {
				"pos": p_pos + Vector3(0.0, 6.0, -attack_z * 9.5),
				"look": focus + Vector3(0.0, 1.0, attack_z * 2.0)
			}
		CameraMode.BROADCAST:
			# Angled side view
			return {
				"pos": Vector3(18.0, 14.0, focus.z * 0.65 - attack_z * 4.0),
				"look": focus + Vector3(0.0, 0.5, 0.0)
			}
		CameraMode.PRO_HIGH:
			# High behind player
			return {
				"pos": p_pos + Vector3(0.0, 12.5, -attack_z * 13.5),
				"look": focus + Vector3(0.0, 0.5, attack_z * 3.0)
			}
		CameraMode.TOP_DOWN:
			# Near top-down view
			return {
				"pos": focus + Vector3(0.0, 24.0, 1.5),
				"look": focus
			}

	return {
		"pos": p_pos + Vector3(0.0, 6.0, 9.5),
		"look": focus
	}

func project_input_to_world_xz(input_2d: Vector2) -> Vector2:
	if input_2d.length_squared() < 0.0001:
		return Vector2.ZERO
	if camera == null:
		return input_2d.normalized()

	var cam_basis: Basis = camera.global_transform.basis
	var forward: Vector3 = -cam_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		# Top-down fallback: camera's local +Y points toward top of screen
		forward = cam_basis.y
		forward.y = 0.0
	forward = forward.normalized()

	var right: Vector3 = cam_basis.x
	right.y = 0.0
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	else:
		right = right.normalized()

	# input_2d.y is -1 for up/forward, +1 for down/back
	var world_dir: Vector3 = right * input_2d.x + forward * (-input_2d.y)
	var result: Vector2 = Vector2(world_dir.x, world_dir.z)
	if result.length_squared() > 1.0:
		result = result.normalized()
	return result
