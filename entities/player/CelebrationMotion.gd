extends RefCounted
## Poses are relative to the bind pose, in the rig's own model space.
const PRICES := {"SiuJump": 0, "KneeSlide": 180, "HeartHands": 240, "Backflip": 320}
const TITLES := {"SiuJump": "Siu Jump", "KneeSlide": "Knee Slide", "Backflip": "Backflip", "HeartHands": "Heart Hands"}

var rig: Skeleton3D
var animation: AnimationPlayer
var parts: Array[Dictionary] = []
var forward := Vector3.FORWARD
var style := "SiuJump"
var base: Transform3D
var duration: float


func start(visuals: Node3D, skeleton: Skeleton3D, animator: AnimationPlayer, choice: String, seconds: float) -> void:
	style = choice if PRICES.has(choice) or choice=="TeamCheer" else "SiuJump"
	base = visuals.transform
	duration = maxf(seconds, 0.1)
	rig = skeleton
	animation = animator
	parts.clear()
	if rig == null:
		return
	var atlas := rig.find_bone("upperarm_l") >= 0
	if not atlas and rig.find_bone("UpperArm_L_4") < 0:
		return
	if animation != null:
		animation.pause()
	rig.reset_bone_poses()
	forward = Vector3.BACK if atlas else Vector3.FORWARD
	for right in [false, true]:
		var names: Array
		if atlas:
			var suffix := "_r" if right else "_l"
			names = ["upperarm", "lowerarm", "hand", "thigh", "calf", "foot"]
			for i in names.size():
				names[i] += suffix
		elif right:
			names = ["UpperArm_R_7", "LowerArm_R_6", "Hand_R_5", "UpperLeg_R_15", "LowerLeg_R_14", "Foot_R_13"]
		else:
			names = ["UpperArm_L_4", "LowerArm_L_3", "Hand_L_2", "UpperLeg_L_12", "LowerLeg_L_11", "Foot_L_10"]
		var bones: Array[int] = []
		for label in names:
			bones.append(rig.find_bone(label))
		if -1 not in bones:
			parts.append({"bones": bones, "out": Vector3.RIGHT * signf(rig.get_bone_global_rest(bones[0]).origin.x)})


func _aim(index: int, child: int, direction: Vector3) -> void:
	var parent := rig.get_bone_parent(index)
	var parent_rotation := rig.get_bone_global_pose(parent).basis.orthonormalized()
	var local_dir := parent_rotation.inverse() * direction.normalized()
	var rest := rig.get_bone_rest(index).basis.orthonormalized()
	var source := (rest * rig.get_bone_rest(child).origin).normalized()
	rig.set_bone_pose_rotation(index, Quaternion(source, local_dir) * rest.get_rotation_quaternion())


func pose(visuals: Node3D, t: float) -> void:
	var weight := smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.81, 1.0, t))
	var flight := clampf((t - 0.1) / 0.65, 0.0, 1.0)
	var arc := 4.0 * flight * (1.0 - flight)
	var offset := Vector3.ZERO
	var pitch := 0.0
	var yaw := 0.0
	match style:
		"TeamCheer":
			var pulse:=sin(TAU*2.0*t)
			yaw=0.14*pulse*weight
			offset.y=0.045*(1.0-pow(pulse,2))*weight
		"SiuJump":
			var plant:=0.085*sin(PI*clampf(t/0.10,0.0,1.0))
			var landing:=0.095*sin(PI*clampf((t-0.75)/0.20,0.0,1.0))
			offset.y = arc * 0.59-plant-landing
			pitch=-1.2*(plant+landing)
			yaw = TAU * smoothstep(0.0, 1.0, flight)
		"KneeSlide":
			offset = Vector3(0.0, -0.46 * weight, -0.85 * weight * (1.0 - pow(1.0 - t, 4)))
			pitch = 0.21 * weight
		"Backflip":
			offset.y = arc * 0.83
			pitch = TAU * smoothstep(0.0, 1.0, flight)
		"HeartHands":
			yaw = 0.18 * sin(t * TAU) * weight
	# Rotate around the pelvis rather than the feet.
	var pivot := Vector3.UP * 0.92
	var spin := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	visuals.transform = Transform3D(spin * base.basis, base.origin + offset + pivot - spin * pivot)
	for part in parts:
		var bones: Array = part.bones
		var side: Vector3 = part.out
		var upper := Vector3.DOWN + side * 0.2
		var lower := Vector3.DOWN + forward * 0.12
		var thigh := Vector3.DOWN
		var calf := Vector3.DOWN
		match style:
			"TeamCheer":
				var pump:=0.5+0.5*sin(t*TAU*2+side.x*0.65)
				upper=side*0.64+Vector3.UP*(0.28+pump*0.60)+forward*0.18
				lower=Vector3.UP+forward*0.25-side*(0.16+0.34*pump)
			"SiuJump":
				upper = side * 0.7 + Vector3.UP * lerpf(1.3, -0.8, smoothstep(0.5, 0.9, flight))
				lower = upper - side * 0.25
				thigh += side * 0.25
				calf += side * 0.18
			"KneeSlide":
				upper = side + Vector3.UP * 0.3
				lower = side + forward * 0.24
				thigh += forward * 0.28 + side * 0.18
				calf = -forward + Vector3.DOWN * 0.09
			"Backflip":
				upper = forward + Vector3.DOWN * 0.5
				lower = -side + forward
				thigh = Vector3.DOWN.lerp(forward + Vector3.UP * 0.65, arc)
				calf = Vector3.DOWN.lerp(-forward + Vector3.DOWN * 0.55, arc)
			"HeartHands":
				upper = forward * 0.83 + Vector3.DOWN * 0.54
				lower = -side + Vector3.UP * 0.4 + forward * 0.3
		_aim(bones[0], bones[1], Vector3.DOWN.lerp(upper.normalized(), weight))
		_aim(bones[1], bones[2], Vector3.DOWN.lerp(lower.normalized(), weight))
		_aim(bones[3], bones[4], Vector3.DOWN.lerp(thigh.normalized(), weight))
		_aim(bones[4], bones[5], Vector3.DOWN.lerp(calf.normalized(), weight))


func finish(visuals: Node3D) -> void:
	visuals.transform = base
	if is_instance_valid(rig) and not parts.is_empty():
		rig.reset_bone_poses()
		if is_instance_valid(animation):
			animation.play()
	parts.clear()
