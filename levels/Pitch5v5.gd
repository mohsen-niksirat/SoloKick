extends Node3D

const LINE_Y: float = 0.015
const WALL_HEIGHT: float = 4.0
const WALL_THICKNESS: float = 0.25
const POST_RADIUS: float = MatchRules.POST_RADIUS

var _mat_turf_light: Material
var _mat_turf_dark: StandardMaterial3D
var _mat_apron: StandardMaterial3D
var _mat_line: StandardMaterial3D
var _mat_post: StandardMaterial3D
var _mat_net: Material
var _mat_cage: StandardMaterial3D
var _fireworks_neg_z: CPUParticles3D
var _fireworks_pos_z: CPUParticles3D
var _crowd_mm: MultiMesh
var _crowd_base_transforms: Array[Transform3D] = []
var _crowd_cheer_timer: float = 0.0
var _crowd_material: ShaderMaterial
var _crowd_peak:=0.0
var _crowd_duration:=0.0
var _crowd_team:=-1
var _pitch_l: float = MatchRules.PITCH_LENGTH
var _pitch_w: float = MatchRules.PITCH_WIDTH


var preview := false
var _crowd_rng := RandomNumberGenerator.new()

func _ready() -> void:
	_crowd_rng.seed = 261
	_pitch_l = GameManager.get_pitch_length() if GameManager != null else MatchRules.PITCH_LENGTH
	_pitch_w = GameManager.get_pitch_width() if GameManager != null else MatchRules.PITCH_WIDTH
	var sel_stadium: int = GameManager.selected_stadium if GameManager != null else 0
	_build_lighting()
	_create_materials()
	_build_ground()
	_build_markings()
	if sel_stadium == 1:
		_build_football_court_stadium()
		_build_court_fans()
	else:
		_build_cage_walls()
		_build_stadium_atmosphere()
	# Red's goal at Z = -_pitch_l/2 (Blue scores here)
	_build_goal(-_pitch_l * 0.5, -1.0, MatchRules.TEAM_BLUE, "GoalRed")
	# Blue's goal at Z = +_pitch_l/2 (Red scores here)
	_build_goal(_pitch_l * 0.5, 1.0, MatchRules.TEAM_RED, "GoalBlue")
	_build_corner_flags()
	var trim := preload("res://levels/VenueTrim.gd").new()
	trim.name = "VenueTrim"
	add_child(trim)
	trim.build(sel_stadium,_pitch_w,_pitch_l,_stand_tiers())
	if not preview:
		_build_goal_fireworks()
		var match_ball := get_node_or_null("../Ball") as BallController
		if match_ball:
			match_ball.net_contact.connect(_on_net_contact)
			match_ball.shot_released.connect(_on_attempt)
			match_ball.defensive_stop.connect(_on_stop)
	_build_weather()
	_disable_shadows_recursive(self)
	add_to_group("quality_pitches")
	apply_quality(GameManager.graphics_level)
	if not preview and EventBus != null and not EventBus.goal_scored.is_connected(_on_goal_fireworks):
		EventBus.goal_scored.connect(_on_goal_fireworks)


func apply_quality(level: int) -> void:
	var lite := level == GameManager.Graphics.LITE
	var high := level == GameManager.Graphics.HIGH
	$SunLight.shadow_enabled = high and not preview and GameManager.team_size < 11
	$WorldEnvironment.environment.glow_enabled = high and GameManager.stadium_time_mode == 2
	$PitchGround/PBRTurf.material_override = _mat_turf_dark if lite else _mat_turf_light
	$VenueTrim.visible = not lite
	$RimLight.visible=level>=GameManager.Graphics.MEDIUM
	if _crowd_material:
		_crowd_material.set_shader_parameter("movement",0.0 if preview or level<=GameManager.Graphics.LOW else 1.0)
		if lite:
			_crowd_cheer_timer=0
			_crowd_material.set_shader_parameter("energy",0.0)
	var stands := get_node_or_null("StadiumAtmosphere") as Node3D
	if stands:
		stands.visible = not lite
	for child in get_children():
		if child is CPUParticles3D:
			child.visible = not lite
			if child.name in [&"RainParticles",&"SnowParticles"]:
				child.emitting = not lite
			elif lite:
				child.emitting = false


func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows_recursive(child)


func _build_football_court_stadium() -> void:
	# Invisible touchline physics walls only (no visual glass overlapping the GLB court)
	var cage := StaticBody3D.new()
	cage.name = "CageWalls"
	add_child(cage)
	var half_w: float = _pitch_w * 0.5
	for side in [-1.0, 1.0]:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(WALL_THICKNESS, WALL_HEIGHT, _pitch_l)
		col.shape = box
		col.position = Vector3(side * (half_w + WALL_THICKNESS * 0.5), WALL_HEIGHT * 0.5, 0.0)
		cage.add_child(col)

	if ResourceLoader.exists("res://assets/models/football_court.glb"):
		var court_scene: PackedScene = load("res://assets/models/football_court.glb")
		if court_scene != null:
			var court_inst := court_scene.instantiate()
			court_inst.name = "FootballCourtShell"
			if court_inst is Node3D:
				var c3d := court_inst as Node3D
				c3d.rotation.y = PI * 0.5
				var scale_z: float = (_pitch_l / 40.0) * 1.42
				# Clear the asymmetric stand and canopy on the near touchline.
				var scale_x: float = (_pitch_w / 24.0) * 1.64
				c3d.scale = Vector3(scale_z, 1.0, scale_x)
				c3d.position = Vector3(0.0, -0.10, 0.0)
			_optimize_court_materials(court_inst)
			add_child(court_inst)


func _optimize_court_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var lname: String = mi.name.to_lower()
		# The source shell has its own goals and fencing inside the playable pitch.
		# Keep the covered stand and build the perimeter from the actual dimensions.
		if not ("tribune" in lname or "proof" in lname):
			mi.visible = false
			return
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var bm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					if bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
						bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
						bm.alpha_scissor_threshold = 0.5
					mi.set_surface_override_material(s, bm)
	for child in node.get_children():
		_optimize_court_materials(child)


func _build_weather() -> void:
	if GameManager == null or GameManager.weather_mode == 0:
		return

	if GameManager.weather_mode == 2:
		# SNOW: lightweight drifting snowflakes
		var snow := CPUParticles3D.new()
		snow.name = "SnowParticles"
		snow.position = Vector3(0.0, 13.0, 0.0)
		snow.amount = 125 if preview else 95
		snow.lifetime = 3.2
		snow.preprocess = 3.2
		snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		snow.emission_box_extents = Vector3(_pitch_w * 0.6, 0.5, _pitch_l * 0.6)
		snow.direction = Vector3(0.15, -1.0, 0.08).normalized()
		snow.spread = 18.0
		snow.initial_velocity_min = 2.8
		snow.initial_velocity_max = 4.5
		snow.gravity = Vector3(0.0, -0.4, 0.0)

		var flake := BoxMesh.new()
		flake.size = Vector3.ONE * (0.20 if preview else 0.12)
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.albedo_color = Color(0.95, 0.98, 1.0, 0.85)
		flake.material = smat
		snow.mesh = flake
		add_child(snow)
		return

	# RAIN
	var rain := CPUParticles3D.new()
	rain.name = "RainParticles"
	rain.position = Vector3(0.0, 14.0, 0.0)
	rain.amount = 145 if preview else 105
	rain.lifetime = 0.85
	rain.preprocess = 0.85
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(_pitch_w * 0.6, 0.5, _pitch_l * 0.6)
	rain.direction = Vector3(0.18, -1.0, 0.08).normalized()
	rain.spread = 3.0
	rain.initial_velocity_min = 18.0
	rain.initial_velocity_max = 22.0
	rain.gravity = Vector3(0.0, -4.0, 0.0)

	var streak := BoxMesh.new()
	streak.size = Vector3(0.085, 0.88, 0.085) if preview else Vector3(0.035, 0.75, 0.035)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.78, 0.90, 1.0, 0.36)
	streak.material = mat
	rain.mesh = streak
	add_child(rain)


var net_age := 1.0

func _on_net_contact(point: Vector3, speed: float) -> void:
	if _mat_net is ShaderMaterial:
		net_age = 0.0
		_mat_net.set_shader_parameter("hit_point",point)
		_mat_net.set_shader_parameter("strength",clampf(speed/32.0,0.1,1.0))
		_mat_net.set_shader_parameter("age",0.0)

func _process(delta: float) -> void:
	if net_age < 1.0:
		net_age = minf(1.0,net_age+delta)
		_mat_net.set_shader_parameter("age",net_age)
	if _crowd_cheer_timer>0 and _crowd_material:
		_crowd_cheer_timer=maxf(0,_crowd_cheer_timer-delta)
		var fade:=smoothstep(0.0,_crowd_duration*0.58,_crowd_cheer_timer)
		var rise:=smoothstep(0.0,0.13,_crowd_duration-_crowd_cheer_timer)
		_crowd_material.set_shader_parameter("energy",_crowd_peak*fade*rise)

func _react(team:int,peak:float,duration:float) -> void:
	if preview or not _crowd_material or GameManager.graphics_level<=GameManager.Graphics.LOW:
		return
	if _crowd_cheer_timer>0.4 and _crowd_peak>peak:
		return
	_crowd_team=team
	_crowd_peak=peak
	_crowd_duration=duration
	_crowd_cheer_timer=duration
	_crowd_material.set_shader_parameter("supporters",float(team))

func _on_attempt(shooter:Node3D,_detail:Dictionary) -> void:
	if is_instance_valid(shooter):
		_react(shooter.team,0.38,0.8)

func _on_stop(team:int,saved:bool) -> void:
	_react(team,0.81 if saved else 0.56,1.65 if saved else 1.1)


func _build_corner_flags() -> void:
	var flags := Node3D.new()
	flags.name = "CornerFlags"
	add_child(flags)

	var flag_scene := preload("res://assets/models/corner_flag.glb")
	var half_w: float = _pitch_w * 0.5
	var half_l: float = _pitch_l * 0.5
	var corners: Array[Vector2] = [
		Vector2(-half_w, -half_l),
		Vector2(half_w, -half_l),
		Vector2(-half_w, half_l),
		Vector2(half_w, half_l),
	]
	for idx in range(corners.size()):
		var c: Vector2 = corners[idx]
		var flag := flag_scene.instantiate() as Node3D
		flag.position = Vector3(c.x, 0.0, c.y)
		flag.rotation.y = PI if c.x > 0 else 0.0
		flags.add_child(flag)


func _build_goal_fireworks() -> void:
	_fireworks_neg_z = _make_firework_emitter("GoalFireworksNegZ", Vector3(0.0, 2.2, -_pitch_l * 0.5 - 1.0))
	_fireworks_pos_z = _make_firework_emitter("GoalFireworksPosZ", Vector3(0.0, 2.2, _pitch_l * 0.5 + 1.0))
	add_child(_fireworks_neg_z)
	add_child(_fireworks_pos_z)


func _make_firework_emitter(emitter_name: String, pos: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = emitter_name
	p.position = pos
	p.emitting = false
	p.one_shot = true
	p.amount = 28
	p.lifetime = 1.15
	p.explosiveness = 0.85
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 55.0
	p.initial_velocity_min = 5.5
	p.initial_velocity_max = 10.5
	p.gravity = Vector3(0.0, -9.0, 0.0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.16, 0.16, 0.16)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.9, 0.25)
	mesh.material = mat
	p.mesh = mesh
	return p


func _on_goal_fireworks(scoring_team: int) -> void:
	if GameManager.graphics_level == GameManager.Graphics.LITE:
		return
	_react(scoring_team,1.0,2.8)
	var attack_z: float = GameManager.get_attack_dir_z(scoring_team) if GameManager != null else (-1.0 if scoring_team == MatchRules.TEAM_BLUE else 1.0)
	var emitter: CPUParticles3D = _fireworks_neg_z if attack_z < 0.0 else _fireworks_pos_z
	if emitter == null:
		return
	var box_mesh: BoxMesh = emitter.mesh as BoxMesh
	if box_mesh != null and box_mesh.material is StandardMaterial3D:
		var mat: StandardMaterial3D = box_mesh.material as StandardMaterial3D
		mat.albedo_color = Color(0.2, 0.72, 1.0) if scoring_team == MatchRules.TEAM_BLUE else Color(1.0, 0.32, 0.28)
	emitter.restart()
	emitter.emitting = true


func _stand_tiers() -> int:
	var level := clampi(int(EconomyGateway.get_stadium_state().get("stands_level",1)),1,5)
	return (5 if GameManager.selected_stadium == 2 else 2) + level


func _build_stadium_atmosphere() -> void:
	var stadium := Node3D.new()
	stadium.name = "StadiumAtmosphere"
	add_child(stadium)

	var st: Dictionary = EconomyGateway.get_stadium_state() if EconomyGateway != null else {}
	var lights_lvl: int = clampi(int(st.get("lights_level", 1)), 1, 5)

	var mat_pole := StandardMaterial3D.new()
	mat_pole.albedo_color = Color(0.22, 0.25, 0.30)
	mat_pole.metallic = 0.4
	mat_pole.roughness = 0.45

	var is_night: bool = GameManager != null and GameManager.stadium_time_mode == 2
	var mat_lamp := StandardMaterial3D.new()
	mat_lamp.albedo_color = Color(1.0, 0.98, 0.88)
	mat_lamp.emission_enabled = true
	mat_lamp.emission = Color(0.92, 0.97, 1.0) if is_night else Color(1.0, 0.96, 0.82)
	mat_lamp.emission_energy_multiplier = 6.0 if is_night else (2.0 + float(lights_lvl - 1) * 0.65)

	var mat_stand_base := StandardMaterial3D.new()
	mat_stand_base.albedo_color = Color(0.26, 0.29, 0.34)
	mat_stand_base.roughness = 0.85

	var mat_seats_blue := StandardMaterial3D.new()
	mat_seats_blue.albedo_color = Color(0.18, 0.46, 0.86)
	mat_seats_blue.roughness = 0.7

	var mat_seats_red := StandardMaterial3D.new()
	mat_seats_red.albedo_color = Color(0.84, 0.24, 0.26)
	mat_seats_red.roughness = 0.7

	var mat_board_a := StandardMaterial3D.new()
	mat_board_a.albedo_color = Color(0.12, 0.20, 0.34)
	mat_board_a.roughness = 0.55

	var mat_board_b := StandardMaterial3D.new()
	mat_board_b.albedo_color = Color(0.95, 0.68, 0.14)
	mat_board_b.roughness = 0.5

	var half_w: float = _pitch_w * 0.5
	var half_l: float = _pitch_l * 0.5

	# 4 corner floodlight poles
	var corners: Array[Vector2] = [
		Vector2(-half_w - 2.2, -half_l - 2.2),
		Vector2(half_w + 2.2, -half_l - 2.2),
		Vector2(-half_w - 2.2, half_l + 2.2),
		Vector2(half_w + 2.2, half_l + 2.2),
	]
	for idx in range(corners.size()):
		var c: Vector2 = corners[idx]
		var pole_root := Node3D.new()
		pole_root.name = "Floodlight_%d" % idx
		pole_root.position = Vector3(c.x, 0.0, c.y)
		stadium.add_child(pole_root)

		var mast := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.14
		cyl.bottom_radius = 0.22
		cyl.height = 13.5
		cyl.radial_segments = 8
		mast.mesh = cyl
		mast.material_override = mat_pole
		mast.position = Vector3(0.0, 6.75, 0.0)
		pole_root.add_child(mast)

		var head := MeshInstance3D.new()
		var head_box := BoxMesh.new()
		head_box.size = Vector3(2.4, 0.9, 0.45)
		head.mesh = head_box
		head.material_override = mat_pole
		head.position = Vector3(0.0, 13.6, 0.0)
		head.look_at_from_position(Vector3(0.0, 13.6, 0.0), Vector3(-c.x, 0.0, -c.y), Vector3.UP)
		pole_root.add_child(head)

		var lamp := MeshInstance3D.new()
		var lamp_box := BoxMesh.new()
		lamp_box.size = Vector3(2.1, 0.65, 0.12)
		lamp.mesh = lamp_box
		lamp.material_override = mat_lamp
		lamp.position = Vector3(0.0, 0.0, -0.24)
		head.add_child(lamp)

	# Perimeter sponsor/color boards along left & right touchlines
	var board_count: int = 8
	var board_len: float = (_pitch_l - 2.0) / float(board_count)
	var start_z: float = -(_pitch_l - 2.0) * 0.5 + board_len * 0.5
	for side in [-1.0, 1.0]:
		var bx: float = side * (half_w + 0.55)
		for i in range(board_count):
			var b := MeshInstance3D.new()
			var bmesh := BoxMesh.new()
			bmesh.size = Vector3(0.18, 0.85, board_len - 0.18)
			b.mesh = bmesh
			b.material_override = mat_board_a if i % 2 == 0 else mat_board_b
			b.position = Vector3(bx, 0.425, start_z + i * board_len)
			stadium.add_child(b)

	# Simple tiered spectator stands outside left & right sides (scales with stands_level & Grand Stadium)
	var stand_len: float = _pitch_l - 4.0
	var is_grand: bool = GameManager != null and GameManager.selected_stadium == 2
	var tier_count := _stand_tiers()
	var specs_per_row := clampi(int(stand_len/1.12),22,48 if is_grand else 38)
	_crowd_base_transforms.clear()
	var crowd_colors: Array[Color] = []
	var palette: Array[Color] = [
		Color(0.18, 0.52, 0.95),
		Color(0.92, 0.25, 0.25),
		Color(0.98, 0.80, 0.16),
		Color(0.94, 0.96, 0.98),
		Color(0.14, 0.86, 0.94),
		Color(0.18, 0.82, 0.45),
	]
	for side in [-1.0, 1.0]:
		var seat_mat: StandardMaterial3D = mat_seats_blue if side < 0.0 else mat_seats_red
		for tier in range(tier_count):
			var tier_x: float = side * (half_w + 3.0 + float(tier) * 1.55)
			var tier_h: float = 0.9 + float(tier) * 0.85
			var base := MeshInstance3D.new()
			var base_box := BoxMesh.new()
			base_box.size = Vector3(1.5, tier_h, stand_len)
			base.mesh = base_box
			base.material_override = mat_stand_base
			base.position = Vector3(tier_x, tier_h * 0.5, 0.0)
			stadium.add_child(base)

			var seat_row := MeshInstance3D.new()
			var seat_box := BoxMesh.new()
			seat_box.size = Vector3(0.75, 0.25, stand_len - 0.6)
			seat_row.mesh = seat_box
			seat_row.material_override = seat_mat
			seat_row.position = Vector3(tier_x - side * 0.2, tier_h + 0.125, 0.0)
			stadium.add_child(seat_row)

			# Populate spectator positions along this tier (132+ to 300+ total spectators in 1 draw call!)
			var specs_in_row: int = specs_per_row
			var z_span: float = stand_len - 1.6
			for s_idx in range(specs_in_row):
				var frac: float = float(s_idx) / float(specs_in_row - 1)
				var sz: float = -z_span * 0.5 + frac * z_span + _crowd_rng.randf_range(-0.22, 0.22)
				var sx: float = tier_x - side * 0.2 + _crowd_rng.randf_range(-0.12, 0.12)
				var sy: float = tier_h + 0.62
				var pose:=Basis(Vector3.UP,side*PI*0.5)
				pose=pose.scaled(Vector3(1,_crowd_rng.randf_range(0.88,1.10),1))
				var tr := Transform3D(pose, Vector3(sx, sy, sz))
				_crowd_base_transforms.append(tr)
				var kit:=0 if side<0 else 1
				crowd_colors.append(palette[kit if _crowd_rng.randf()<0.65 else _crowd_rng.randi_range(2,5)])

	_batch_supporters(stadium,crowd_colors)

func _build_court_fans() -> void:
	# Leave the central strip behind the net free for replay cameras.
	var section:=Node3D.new()
	section.name="StadiumAtmosphere"
	add_child(section)
	var colors:Array[Color]=[]
	var span:=_pitch_w*0.5-6.0
	var count:=maxi(4,int(span/0.9))
	var mesh:=BoxMesh.new()
	mesh.size=Vector3(span,0.96,0.9)
	var paint:=StandardMaterial3D.new()
	paint.albedo_color=Color("283854")
	mesh.material=paint
	for end:float in [-1.0,1.0]:
		for side:float in [-1.0,1.0]:
			var z:=end*(_pitch_l*0.5+2.25)
			var bench:=MeshInstance3D.new()
			bench.mesh=mesh
			bench.position=Vector3(side*(4.7+span*0.5),0.48,z)
			section.add_child(bench)
			for i in count:
				var x:=side*(4.7+span*(i+0.5)/count)
				var pose:=Basis(Vector3.UP,PI if end<0 else 0.0)
				_crowd_base_transforms.append(Transform3D(pose,Vector3(x,1.33,z)))
				colors.append(Color("f7df89") if i%4==0 else (Color("3580ed") if side<0 else Color("dc334c")))
	_batch_supporters(section,colors)

func _batch_supporters(stadium:Node3D,crowd_colors:Array[Color]) -> void:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "CrowdMultiMesh"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data=true
	mm.instance_count=_crowd_base_transforms.size()
	_crowd_material=ShaderMaterial.new()
	_crowd_material.shader=preload("res://levels/Supporters.gdshader")
	mm.mesh=preload("res://levels/Supporters.gd").build(_crowd_material)
	mmi.extra_cull_margin=0.8
	for i in range(_crowd_base_transforms.size()):
		mm.set_instance_transform(i, _crowd_base_transforms[i])
		mm.set_instance_color(i, crowd_colors[i])
		var section:=0.0 if _crowd_base_transforms[i].origin.x<0 else 1.0
		mm.set_instance_custom_data(i,Color(_crowd_rng.randf(),section,_crowd_rng.randf(),1))

	mmi.multimesh = mm
	stadium.add_child(mmi)
	_crowd_mm = mm


func _build_lighting() -> void:
	var time_mode: int = GameManager.stadium_time_mode if GameManager != null else 0
	var perf_mode := GameManager.graphics_level != GameManager.Graphics.HIGH
	var is_11v11: bool = GameManager != null and GameManager.team_size >= 11

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 55.0
	sun.shadow_blur = 1.5
	sun.shadow_enabled = (not perf_mode) and (not is_11v11)


	var sky_mat := ProceduralSkyMaterial.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.85
	env.glow_enabled = (time_mode == 2) and (not perf_mode)
	env.glow_intensity = 0.30
	env.glow_bloom = 0.12

	if time_mode == 1:
		# SUNSET
		sun.light_color = Color(1.0, 0.78, 0.55)
		sun.light_energy = 1.12
		sun.rotation_degrees = Vector3(-24.0, -48.0, 0.0)
		sky_mat.sky_top_color = Color(0.28, 0.16, 0.42)
		sky_mat.sky_horizon_color = Color(0.98, 0.52, 0.24)
		sky_mat.ground_bottom_color = Color(0.14, 0.22, 0.16)
		sky_mat.ground_horizon_color = Color(0.65, 0.42, 0.30)
		env.ambient_light_sky_contribution = 0.24
		env.ambient_light_color = Color(1.0, 0.89, 0.84)
		env.ambient_light_energy = 0.68
	elif time_mode == 2:
		# NIGHT
		sun.light_color = Color(0.85, 0.92, 1.0)
		sun.light_energy = 0.80
		sun.rotation_degrees = Vector3(-62.0, -25.0, 0.0)
		sky_mat.sky_top_color = Color(0.03, 0.05, 0.14)
		sky_mat.sky_horizon_color = Color(0.08, 0.13, 0.26)
		sky_mat.ground_bottom_color = Color(0.04, 0.08, 0.06)
		sky_mat.ground_horizon_color = Color(0.09, 0.14, 0.20)
		env.ambient_light_sky_contribution = 0.55
		env.ambient_light_color = Color(0.62, 0.74, 0.95)
		env.ambient_light_energy = 0.42
	else:
		# DAY
		sun.light_color = Color(1.0, 0.98, 0.92)
		sun.light_energy = 0.85
		sun.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
		sky_mat.sky_top_color = Color(0.24, 0.56, 0.94)
		sky_mat.sky_horizon_color = Color(0.76, 0.88, 0.98)
		sky_mat.ground_bottom_color = Color(0.14, 0.36, 0.18)
		sky_mat.ground_horizon_color = Color(0.55, 0.72, 0.62)
		env.ambient_light_sky_contribution = 0.65
		env.ambient_light_color = Color(0.9, 0.95, 1.0)
		env.ambient_light_energy = 0.35

	# A single shadowless backlight picks out silhouettes without pitch-wide omni lights.
	var rim:=DirectionalLight3D.new()
	rim.name="RimLight"
	rim.rotation_degrees=Vector3(-32,sun.rotation_degrees.y+165,0)
	rim.light_color=Color("bddcff") if time_mode!=1 else Color("aec8ff")
	rim.light_energy=[0.13,0.24,0.36][time_mode]
	rim.shadow_enabled=false
	add_child(rim)
	add_child(sun)

	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env

	add_child(world_env)


func _create_materials() -> void:
	var turf_lvl: int = 1
	if EconomyGateway != null:
		turf_lvl = int(EconomyGateway.get_stadium_state().get("turf_level", 1))
	var richness: float = float(turf_lvl - 1) * 0.25

	var turf_shader: Shader = load("res://shaders/pbr_turf.gdshader")
	if turf_shader != null:
		var smat := ShaderMaterial.new()
		smat.shader = turf_shader
		smat.set_shader_parameter("richness", richness)
		smat.set_shader_parameter("pitch_length", _pitch_l)
		smat.set_shader_parameter("stripe_count",roundf(_pitch_l/5.0))
		smat.set_shader_parameter("surface",GameManager.selected_stadium)
		smat.set_shader_parameter("weather",GameManager.weather_mode)
		_mat_turf_light = smat
	else:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = Color(0.20, 0.70, 0.25)
		fallback.roughness = 0.82
		_mat_turf_light = fallback

	_mat_turf_dark = StandardMaterial3D.new()
	_mat_turf_dark.albedo_color = Color(0.14, 0.56, 0.19)
	_mat_turf_dark.roughness = 0.84
	_mat_turf_dark.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX

	_mat_apron = StandardMaterial3D.new()
	_mat_apron.albedo_color = Color("193b40") if GameManager.selected_stadium != 2 else Color("17573c")
	_mat_apron.roughness = 0.92

	_mat_line = StandardMaterial3D.new()
	_mat_line.albedo_color = Color(0.98, 0.99, 0.98)
	_mat_line.roughness = 0.75

	_mat_post = StandardMaterial3D.new()
	_mat_post.albedo_color = Color(0.96, 0.97, 0.99)
	_mat_post.metallic = 0.35
	_mat_post.roughness = 0.28

	var net_shader: Shader = load("res://shaders/goal_net.gdshader")
	if net_shader != null:
		var nmat := ShaderMaterial.new()
		nmat.shader = net_shader
		_mat_net = nmat
	else:
		var fallback_net := StandardMaterial3D.new()
		fallback_net.albedo_color = Color(0.92, 0.95, 1.0, 0.28)
		fallback_net.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fallback_net.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat_net = fallback_net

	_mat_cage = StandardMaterial3D.new()
	_mat_cage.albedo_color = Color(0.75, 0.88, 1.0, 0.14)
	_mat_cage.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_cage.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cage.roughness = 0.4


func _build_ground() -> void:
	var ground_body := StaticBody3D.new()
	ground_body.name = "PitchGround"
	add_child(ground_body)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(_pitch_w + 14.0, 1.0, _pitch_l + 14.0)
	col.shape = box
	col.position = Vector3(0.0, -0.5, 0.0)
	ground_body.add_child(col)

	# Outer apron
	var apron := _make_quad(
		Vector2(_pitch_w + 14.0, _pitch_l + 14.0),
		Vector3(0.0, -0.005, 0.0),
		_mat_apron
	)
	apron.name = "Apron"
	ground_body.add_child(apron)

	# Single 1-draw-call PBR turf surface (procedural mowed stripes + micro-blade grain)
	var turf := _make_quad(
		Vector2(_pitch_w, _pitch_l),
		Vector3(0.0, 0.0, 0.0),
		_mat_turf_light
	)
	turf.name = "PBRTurf"
	ground_body.add_child(turf)


func _build_markings() -> void:
	var lines := MeshInstance3D.new()
	lines.name = "PitchMarkings"
	lines.mesh = preload("res://levels/PitchLines.gd").new().build(_pitch_w,_pitch_l)
	lines.position.y = LINE_Y
	lines.material_override = _mat_line
	add_child(lines)


func _build_cage_walls() -> void:
	var cage := StaticBody3D.new()
	cage.name = "CageWalls"
	add_child(cage)

	var half_w: float = _pitch_w * 0.5

	# Left & Right full-length touchline walls only (end-lines open for Corner Kicks & Goal Kicks)
	_add_wall_segment(cage, Vector3(-half_w - WALL_THICKNESS * 0.5, WALL_HEIGHT * 0.5, 0.0), Vector3(WALL_THICKNESS, WALL_HEIGHT, _pitch_l))
	_add_wall_segment(cage, Vector3(half_w + WALL_THICKNESS * 0.5, WALL_HEIGHT * 0.5, 0.0), Vector3(WALL_THICKNESS, WALL_HEIGHT, _pitch_l))


func _build_goal(goal_z: float, outward_dir: float, _scoring_team: int, goal_name: String) -> void:
	var goal_root := Node3D.new()
	goal_root.name = goal_name
	add_child(goal_root)

	var half_gw: float = MatchRules.GOAL_WIDTH * 0.5
	var gh: float = MatchRules.GOAL_HEIGHT
	var gd: float = MatchRules.GOAL_DEPTH
	var back_z: float = goal_z + outward_dir * gd
	var mid_z: float = goal_z + outward_dir * (gd * 0.5)

	# Posts & crossbar + net collision
	var frame_body := StaticBody3D.new()
	frame_body.name = "GoalFrame"
	goal_root.add_child(frame_body)

	# Left & right front posts
	_add_post(frame_body, Vector3(-half_gw, gh * 0.5, goal_z), gh)
	_add_post(frame_body, Vector3(half_gw, gh * 0.5, goal_z), gh)
	# Crossbar
	_add_box_part(frame_body, Vector3(0.0, gh, goal_z), Vector3(MatchRules.GOAL_WIDTH + POST_RADIUS * 2.0, POST_RADIUS * 2.0, POST_RADIUS * 2.0), _mat_post)

	# Back & side net walls (translucent + solid collision so ball stays in goal)
	_add_box_part(frame_body, Vector3(0.0, gh * 0.5, back_z), Vector3(MatchRules.GOAL_WIDTH, gh, 0.12), _mat_net)
	_add_box_part(frame_body, Vector3(-half_gw, gh * 0.5, mid_z), Vector3(0.12, gh, gd), _mat_net)
	_add_box_part(frame_body, Vector3(half_gw, gh * 0.5, mid_z), Vector3(0.12, gh, gd), _mat_net)
	_add_box_part(frame_body, Vector3(0.0, gh, mid_z), Vector3(MatchRules.GOAL_WIDTH, 0.12, gd), _mat_net)

	if preview:
		return
	# Goal Area3D trigger
	var trigger := Area3D.new()
	trigger.name = "GoalTrigger"
	trigger.position = Vector3(0.0, gh * 0.5, mid_z)
	goal_root.add_child(trigger)

	var trigger_col := CollisionShape3D.new()
	var trigger_box := BoxShape3D.new()
	trigger_box.size = Vector3(MatchRules.GOAL_WIDTH - 2.0*POST_RADIUS, gh - POST_RADIUS, gd)
	trigger_col.position.y = -POST_RADIUS*0.5
	trigger_col.shape = trigger_box
	trigger.add_child(trigger_col)

	# Only BallController adjudicates a crossing, including after halftime.
	trigger.monitoring = false


func _make_quad(size: Vector2, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	quad.orientation = PlaneMesh.FACE_Y
	mi.mesh = quad
	mi.material_override = mat
	mi.position = pos
	return mi


func _add_wall_segment(parent: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = pos
	parent.add_child(col)

	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = _mat_cage
	mi.position = pos
	parent.add_child(mi)


func _add_post(parent: StaticBody3D, pos: Vector3, height: float) -> void:
	var col := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = POST_RADIUS
	cyl_shape.height = height
	col.shape = cyl_shape
	col.position = pos
	parent.add_child(col)

	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = POST_RADIUS
	cyl.bottom_radius = POST_RADIUS
	cyl.height = height
	cyl.radial_segments = 10
	mi.mesh = cyl
	mi.material_override = _mat_post
	mi.position = pos
	parent.add_child(mi)


func _add_box_part(parent: StaticBody3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	col.shape = box_shape
	col.position = pos
	parent.add_child(col)

	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	if mat == _mat_net and size.z<0.2:
		box.subdivide_width = 19
		box.subdivide_height = 9
		mi.extra_cull_margin = 0.6
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
