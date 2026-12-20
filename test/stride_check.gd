extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0,1.1,-3.6)
	camera.look_at(Vector3.UP * 0.9)
	var light := DirectionalLight3D.new()
	world.add_child(light)
	light.rotation_degrees = Vector3(-35,180,0)
	var players := []
	var failed := false
	for skin in ["striker_001","studio_001"]:
		var p: Variant = load("res://entities/player/Player.tscn").instantiate()
		world.add_child(p)
		p.set_physics_process(false)
		p.apply_appearance({"custom_model_id":"res://assets/models/skins/"+skin+".glb"})
		p.position.x = players.size()*1.4-0.7
		# Godot restores animation poses after modifiers finish. Sample inside the modifier pass.
		p._boot.modification_processed.connect(_measure.bind(p))
		players.append(p)
	for phase in [0.0,1.57,4.71]:
		for p in players:
			p._boot.stride = 0.0 if phase == 0 else 1.0
			p._boot.phase = phase
			p._anim_player.play(p._anim_idle if phase == 0 else p._anim_run)
		for i in 4:
			await process_frame
		for p in players:
			var wrists: Array = p.get_meta("wrists", [])
			if phase == 0 and not p.get_meta("relaxed", false):
				failed = true
			print(p._loaded_model_path," ",phase," wrists ",wrists)
			if wrists.size()!=2 or (phase != 0 and (wrists[0]-wrists[1])*sin(phase)<0.1):
				failed = true
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_environment("TEMP")+"/pose"+str(int(phase))+".png")
	quit(1 if failed else 0)

func _measure(p: Variant) -> void:
	var relaxed := true
	var rig: Skeleton3D = p._skeleton
	var wrists := []
	for chain in p._boot.arms:
		var hand := rig.global_transform * rig.get_bone_global_pose(chain[2]).origin
		var shoulder := rig.global_transform * rig.get_bone_global_pose(chain[0]).origin
		if shoulder.y - hand.y < 0.32:
			relaxed = false
		wrists.append(hand.z)
	p.set_meta("wrists",wrists)
	p.set_meta("relaxed",relaxed)
