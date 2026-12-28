extends RefCounted

const VIEWS := ["TV", "Goal", "Overhead", "Follow", "POV", "Orbit"]
var view := 0
var focus := 0
var orbit := 0.0
var zoom := 1.0
var speed := 1.0
var paused := false
var loop := false
var time := 0.0
var duration := 0.0
var frames: Array
var step: float
var camera: Camera3D
var saved_camera: Transform3D
var saved_fov: float
var input_visible: bool
var input_mode: int
var frozen := []
var target_end: float
var goals := []
var goal_line := 0.0

static func capture(game: Node) -> Dictionary:
	var actors := []
	for p in game.all_players:
		var anim: AnimationPlayer = p._anim_player
		var boot: Variant = p._boot
		var pose := []
		if boot != null:
			pose = [boot.phase,boot.stride,boot.strike,boot.brace,boot.lunge,boot.weight,boot.leg,boot.ankle,boot.forward,boot.enabled_pose,boot.keeper,boot.glove_target,boot.glove_width]
		var clip: String = anim.current_animation if anim else ""
		var at: float = anim.current_animation_position if anim and anim.is_playing() else 0.0
		if p._simplified and anim and boot and p.role != "GK" and p._football_left <= 0 and p._kick_anim_timer <= 0:
			# The full animation player is suspended while the lightweight legs run.
			var speed: float = p.velocity.length()
			var gait: String = p._anim_run if speed > 4 else (p._anim_walk if speed > 0.35 else p._anim_idle)
			if gait != "" and anim.has_animation(gait):
				clip = gait
				at = fposmod(boot.phase,TAU)/TAU*anim.get_animation(gait).length
		actors.append([p.global_transform,p._visuals.transform,clip,at,pose])
	return {"b":game.ball.global_position,"mesh_offset":game.ball._mesh.position,"spin":game.ball._mesh.quaternion,"actors":actors}

func start(game: Node, samples: Array, interval: float) -> void:
	frames = samples
	step = interval
	duration = (frames.size()-1)*step
	target_end = signf(frames.back().b.z)
	camera = game.camera_rig.camera
	goal_line = GameManager.get_pitch_length()*0.5
	for side in [-1,1]:
		var path := "Pitch5v5/GoalRed/GoalFrame" if side < 0 else "Pitch5v5/GoalBlue/GoalFrame"
		var frame := game.get_node_or_null(path)
		if frame:
			goals.append([frame,side,frame.visible])
	saved_camera = camera.global_transform
	saved_fov = camera.fov
	input_visible = game.touch_controls.visible
	input_mode = game.touch_controls.process_mode
	game.touch_controls.reset_input()
	game.touch_controls.hide()
	game.touch_controls.process_mode = Node.PROCESS_MODE_DISABLED
	for node in game.all_players + [game.ball, game.camera_rig, game.blue_tactics, game.red_tactics]:
		if not is_instance_valid(node):
			continue
		frozen.append([node,node.is_physics_processing()])
		node.set_physics_process(false)
	for i in game.all_players.size():
		var p: Variant = game.all_players[i]
		if p == game.ball.last_touch_player:
			focus = i
		p.set_distant(false)
		if p._anim_player:
			p._anim_player.pause()

func finish(game: Node) -> void:
	time = duration
	draw_frame(game)
	for entry in frozen:
		entry[0].set_physics_process(entry[1])
	for p in game.all_players:
		if p._anim_player and p._anim_player.assigned_animation != "":
			p._anim_player.play()
	game.touch_controls.process_mode = input_mode
	game.touch_controls.visible = input_visible
	for goal in goals:
		goal[0].visible = goal[2]
	camera.global_transform = saved_camera
	camera.fov = saved_fov

func draw_frame(game: Node) -> void:
	var cursor := clampf(time/step,0,frames.size()-1)
	var i := floori(cursor)
	var t := cursor-i
	var a: Dictionary = frames[i]
	var b: Dictionary = frames[mini(i+1,frames.size()-1)]
	game.ball.global_position = a.b.lerp(b.b,t)
	game.ball._mesh.quaternion = a.spin.slerp(b.spin,t)
	game.ball._mesh.position = a.get("mesh_offset",Vector3.ZERO).lerp(b.get("mesh_offset",Vector3.ZERO),t)
	for j in game.all_players.size():
		var p: Variant = game.all_players[j]
		var u: Array = a.actors[j]
		var v: Array = b.actors[j]
		p.global_transform = u[0].interpolate_with(v[0],t)
		p._visuals.transform = u[1].interpolate_with(v[1],t)
		var anim: AnimationPlayer = p._anim_player
		if anim and u[2] != "":
			if anim.assigned_animation != u[2]:
				anim.play(u[2],0.0)
				anim.pause()
			var at: float = u[3]
			if u[2] == v[2] and v[3] >= at:
				at = lerpf(at,v[3],t)
			anim.seek(at,true,true)
		if not u[4].is_empty():
			_pose(p,u[4],v[4],t)
	update_camera(game)

func _pose(p: Node3D,a: Array,b: Array,t: float) -> void:
	var boot: Variant = p._boot
	boot.phase = lerpf(a[0],b[0],t)
	boot.stride = lerpf(a[1],b[1],t)
	boot.strike = lerpf(a[2],b[2],t)
	boot.brace = lerpf(a[3],b[3],t)
	boot.lunge = lerpf(a[4],b[4],t)
	boot.weight = lerpf(a[5],b[5],t)
	boot.leg = a[6]
	boot.ankle = a[7].lerp(b[7],t) if a[6]==b[6] and a[5]>0 and b[5]>0 else a[7]
	boot.forward = a[8]
	boot.enabled_pose = a[9]
	boot.keeper = a[10]
	boot.glove_target = a[11].lerp(b[11],t)
	boot.glove_width = lerpf(a[12],b[12],t)
	boot.glove_right = p.global_basis.x

func update_camera(game: Node) -> void:
	# A centered window reduces camera jolts without adding lag when seeking.
	var pos := Vector3.ZERO
	var cursor := time / step
	for offset in range(-3,4):
		var sample := clampf(cursor+offset,0,frames.size()-1)
		var i := floori(sample)
		var point: Vector3 = frames[i].b.lerp(frames[mini(i+1,frames.size()-1)].b,sample-i)
		pos += point * (4.0-absf(offset))/16.0
	var actor: Node3D = game.all_players[focus]
	var head := actor.global_position + Vector3.UP*1.55
	var forward := -actor.global_basis.z
	var aim := pos + Vector3.UP*0.4
	var eye := aim + Vector3(12,7,-target_end*4)
	match view:
		1:
			eye = Vector3(4.4,3.5,frames.back().b.z+target_end*2.5)
		2:
			eye = aim+Vector3(0,19,0.15)
		3:
			eye = head-forward*4+Vector3.UP*1.6
			aim = head.lerp(pos,0.36)+forward*1.4
		4:
			eye = head+forward*0.38
			aim = eye+forward*5-Vector3.UP
		5:
			eye = aim+Vector3(sin(orbit)*7,3,cos(orbit)*7)
	# Cull only the near goal when looking back through it. Physics stays intact.
	for goal in goals:
		var side: int = goal[1]
		var behind := eye.z*side >= goal_line-0.15 and (eye.z-aim.z)*side > 0.0
		goal[0].visible = goal[2] and not behind
	camera.fov = clampf((80.0 if view==4 else 58.0)/zoom,32,95)
	if eye.distance_squared_to(aim)>0.001:
		camera.look_at_from_position(eye,aim,Vector3.UP)
