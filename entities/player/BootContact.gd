extends SkeletonModifier3D
## Physics uses the same reachable ankle and toe sphere as the pose solver.
const BOOT := 0.085
var chains: Array = []
var leg := 0
var ankle := Vector3.ZERO
var weight := 0.0
var reach_error := INF
var forward := Vector3.FORWARD

var arms: Array = []
var phase := 0.0
var rest_variation := 0.0
var brace := 0.0
var stride := 0.0
var strike := 0.0
var lunge := 0.0
var enabled_pose := true
var _player: Node3D

func bind(rig: Skeleton3D, player: Node3D) -> void:
	_player = player
	rest_variation = float(rig.get_instance_id() % 17) / 16.0
	for names in [["UpperArm_L_4","LowerArm_L_3","Hand_L_2"],["UpperArm_R_7","LowerArm_R_6","Hand_R_5"],
			["UpperArm_L","LowerArm_L","Hand_L"],["UpperArm_R","LowerArm_R","Hand_R"],
			["upperarm_l","lowerarm_l","hand_l"],["upperarm_r","lowerarm_r","hand_r"],
			["mixamorig_LeftArm","mixamorig_LeftForeArm","mixamorig_LeftHand"],["mixamorig_RightArm","mixamorig_RightForeArm","mixamorig_RightHand"]]:
		var indices := [rig.find_bone(names[0]),rig.find_bone(names[1]),rig.find_bone(names[2])]
		if -1 not in indices:
			arms.append(indices)
	for name in ["Foot_L","Foot_R","Foot_L_10", "Foot_R_13", "foot_l", "foot_r", "mixamorig_LeftFoot", "mixamorig_RightFoot"]:
		var foot := rig.find_bone(name)
		if foot < 0:
			continue
		var knee := rig.get_bone_parent(foot)
		if knee < 0:
			continue
		var hip := rig.get_bone_parent(knee)
		if hip >= 0:
			chains.append([hip, knee, foot])

func target(ball: Vector3, direction: Vector3, radius: float) -> bool:
	var rig := get_skeleton()
	if chains.size() < 2:
		return false
	forward = direction.normalized()
	var goal := ball - forward * (radius + BOOT + 0.105)
	goal.y = maxf(0.09, ball.y - 0.025)
	var best := INF
	for i in chains.size():
		var chain: Array = chains[i]
		var hip := rig.to_global(rig.get_bone_global_pose(chain[0]).origin)
		var length := (rig.get_bone_rest(chain[1]).origin.length() + rig.get_bone_rest(chain[2]).origin.length()) * rig.global_basis.x.length()
		var candidate := hip + (goal - hip).limit_length(length * 0.999)
		var error := candidate.distance_to(goal)
		var cost := error * 10.0 + hip.distance_to(goal)
		if cost < best:
			leg = i
			best = cost
			ankle = candidate
			reach_error = error
	var toe := ankle + forward * 0.105
	return toe.distance_to(ball) <= radius + BOOT + 0.018

func _aim(rig: Skeleton3D, bone: int, child: int, point: Vector3, blend: float = -1.0) -> void:
	var pose := rig.get_bone_global_pose(bone)
	var axis := rig.get_bone_global_pose(child).origin - pose.origin
	if axis.length_squared() < 0.000001 or pose.origin.is_equal_approx(point):
		return
	var turn := Quaternion(axis.normalized(), (point - pose.origin).normalized())
	pose.basis = Basis(Quaternion.IDENTITY.slerp(turn, weight if blend < 0 else blend)) * pose.basis
	rig.set_bone_global_pose(bone, pose)

func _balance(rig: Skeleton3D) -> void:
	var inverse := rig.global_basis.inverse()
	# The club turntable rotates even while player physics is disabled.
	var front := (inverse * -_player.global_basis.z).normalized()
	var up := (inverse*Vector3.UP).normalized()
	var right := front.cross(up)
	for i in arms.size():
		var arm: Array = arms[i]
		var side := -1.0 if i == 0 else 1.0
		var swing := sin(phase)*stride*side
		var shoulder := rig.get_bone_global_pose(arm[0]).origin
		var spread := 0.10 + rest_variation * 0.08 + maxf(0,brace*side)*0.78 + strike*0.95 + lunge*0.65
		var elbow := shoulder - up + right*spread*side + front*(swing*0.78-side*strike*0.6-lunge*0.5)
		var blend := clampf(0.82+strike+lunge+absf(brace),0,1)
		_aim(rig,arm[0],arm[1],elbow,blend)
		var forearm := front*(0.10+rest_variation*0.12+stride*0.62+swing*0.18) + up*(swing*0.28-0.65+stride*0.36) + right*side*spread
		_aim(rig,arm[1],arm[2],rig.get_bone_global_pose(arm[1]).origin+forearm,blend)
	if strike > 0 and not chains.is_empty() and weight < 0.75:
		var chain: Array = chains[leg]
		var hip := rig.get_bone_global_pose(chain[0]).origin
		_aim(rig,chain[0],chain[1],hip+front-up*0.45,strike*(1.0-weight))

var throwing := false
var keeper := false
var glove_target := Vector3.ZERO
var glove_right := Vector3.RIGHT
var glove_width := 0.5

func _process_modification() -> void:
	# Skeleton modifiers restore the input pose after skinning. Keep the
	# shortening local to each forearm and its children, including gloves.
	var skeleton := get_skeleton()
	for arm in arms:
		var name := skeleton.get_bone_name(arm[1])
		if name in ["lowerarm_l","lowerarm_r","LowerArm_L","LowerArm_R"]:
			skeleton.set_bone_pose_scale(arm[1],Vector3.ONE*0.95)
			if name.begins_with("lowerarm"):
				skeleton.set_bone_pose_scale(arm[2],Vector3.ONE*0.94)
	if throwing:
		for i in arms.size():
			var arm: Array = arms[i]
			var side := -1.0 if i==0 else 1.0
			var shoulder := skeleton.get_bone_global_pose(arm[0]).origin
			var right := (skeleton.global_basis.inverse()*glove_right).normalized()
			var up := (skeleton.global_basis.inverse()*Vector3.UP).normalized()
			_aim(skeleton,arm[0],arm[1],shoulder+up*0.24+right*side*0.165,1.0)
			_aim(skeleton,arm[1],arm[2],skeleton.to_local(glove_target)+right*side*0.065,1.0)
	elif keeper:
		var rig_keeper := get_skeleton()
		for i in arms.size():
			var arm: Array = arms[i]
			var side := -1.0 if i==0 else 1.0
			var glove := glove_target + glove_right*side*glove_width
			var elbow := glove + glove_right*side*0.22 - Vector3.UP*0.29
			_aim(rig_keeper,arm[0],arm[1],rig_keeper.to_local(elbow),0.9)
			_aim(rig_keeper,arm[1],arm[2],rig_keeper.to_local(glove),0.98)
	elif enabled_pose:
		# Keep base locomotion, gloves and foot IK. Only omit the extra arm layer at distance.
		var detailed := true
		if GameManager.graphics_level <= GameManager.Graphics.LOW and is_instance_valid(_player) and not _player.is_human:
			var camera := get_viewport().get_camera_3d()
			var radius := 12.0 if GameManager.graphics_level == GameManager.Graphics.LITE else 20.0
			detailed = not camera or camera.global_position.distance_squared_to(_player.global_position) < radius*radius
		if detailed:
			_balance(skeleton)
	if weight <= 0 or chains.is_empty():
		return
	var rig := get_skeleton()
	var c: Array = chains[leg]
	var hip := rig.get_bone_global_pose(c[0]).origin
	var end := rig.to_local(ankle)
	var axis := (end - hip).normalized()
	var pole := rig.global_basis.inverse() * forward
	var bend := (pole - axis * pole.dot(axis)).normalized()
	var a := rig.get_bone_rest(c[1]).origin.length()
	var b := rig.get_bone_rest(c[2]).origin.length()
	var d := clampf(hip.distance_to(end), 0.0001, a + b)
	var along := (a*a - b*b + d*d) / (2.0*d)
	var knee := hip + axis * along + bend * sqrt(maxf(0, a*a - along*along))
	var foot_basis := rig.get_bone_global_rest(c[2]).basis
	_aim(rig, c[0], c[1], knee)
	_aim(rig, c[1], c[2], end)
	var pose := rig.get_bone_global_pose(c[2])
	pose.basis = pose.basis.orthonormalized().slerp(foot_basis.orthonormalized(), weight)
	rig.set_bone_global_pose(c[2], pose)
