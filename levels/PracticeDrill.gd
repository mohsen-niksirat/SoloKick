extends RefCounted

const GATES := [Vector3(0,0,1),Vector3(-3,0,-2),Vector3(2,0,-5),Vector3(-2,0,-8),Vector3(1,0,-11)]
var game: Variant
var mode: int
var label := Label.new()
var gate: Node3D
var elapsed := 0.0
var stages := 0
var hits := 0
var attempt := false
var baseline := 0
var countdown := 0.0
var done := false
var started := false

func setup(scene: Node3D,kind: int) -> void:
	game = scene
	mode = kind
	game.match_hud.add_child(label)
	label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	label.position = Vector2(-300,92)
	label.size = Vector2(600,48)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",24)
	label.add_theme_color_override("font_color",Color("d5ff75"))
	label.add_theme_constant_override("outline_size",7)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if mode==1:
		gate = Node3D.new()
		game.add_child(gate)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("bcff37")
		var cone_path := "res://assets/local_training/Cone.res"
		var cone: Mesh = load(cone_path) if ResourceLoader.exists(cone_path) else null
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		for side in [-1,0,1]:
			var part := MeshInstance3D.new()
			if side!=0 and cone:
				part.name = "ConeLeft" if side<0 else "ConeRight"
				part.mesh = cone
				part.material_override = paint
				part.position = Vector3(1.4*side,0.028,0)
				part.scale = Vector3(1.24,1.9,1.24)
				gate.add_child(part)
				continue
			var box := BoxMesh.new()
			box.size = Vector3(2.8,0.035,0.16) if side==0 else Vector3(0.16,0.76,0.16)
			part.mesh = box
			part.material_override = mat
			part.position = Vector3(1.4*side,box.size.y/2+0.03,0)
			gate.add_child(part)

func reset() -> void:
	elapsed = 0
	stages = 0
	hits = 0
	done = false
	started = false
	countdown = 0
	if gate:
		gate.show()
		gate.position = GATES[0]

func prepare() -> void:
	attempt = false
	baseline = game.human_player.shot_attempts
	if mode==2 and not done:
		var z := -GameManager.get_pitch_length()*0.5
		game.human_player.position = Vector3([0,-4,4,-2,2][stages],0,z+12)
		game.ball.position = game.human_player.position+Vector3(0,0.13,-0.4)
		game.ball.claim(game.human_player)
		game.touch_controls._last_aim_dir = Vector3.FORWARD
		label.text = "SHOT  %d / 5     •     %d scored" % [stages+1,hits]

func finish_attempt(scored: bool) -> void:
	if mode!=2 or done or not attempt:
		return
	attempt = false
	stages += 1
	hits += int(scored)
	label.text = ("GOAL" if scored else "MISS")+"     •     %d / %d" % [hits,stages]
	if stages==5:
		done = true
		ProfileManager.record_drill("finish",hits)
		label.text = "FINISHED    %d / 5     •     Pause to restart" % hits
	else:
		game._practice_reset_timer = 0.9

func tick(delta: float) -> bool:
	if done:
		return true
	var ball: Variant = game.ball
	if mode==1:
		if game.human_player.velocity.length()>0.1:
			started = true
		if started:
			elapsed += delta
		var gap: Vector3 = ball.position-gate.position
		if ball.owner_player==game.human_player and absf(gap.x)<1.4 and absf(gap.z)<0.29:
			stages += 1
			if stages==5:
				gate.hide()
				done = true
				ProfileManager.record_drill("gates",roundi(elapsed*100))
			else:
				gate.position = GATES[stages]
		label.text = "GATES   %d / 5     •     %.2f s     •     %s" % [stages,elapsed,"Pause to restart" if done else "Carry through green" if ball.owner_player==game.human_player else "Collect the ball"]
	else:
		if not attempt and game.human_player.shot_attempts>baseline:
			attempt = true
			countdown = 2.8
		if attempt:
			countdown -= delta
			if countdown<=0 or ball.owner_player==game.red_players[0] or ball.owner_player==game.human_player:
				finish_attempt(false)
		elif ball.owner_player!=game.human_player and game._practice_reset_timer<=0:
			game._practice_reset_timer = 0.9
	return done
