extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var table := Node3D.new()
	root.add_child(table)
	var p = load("res://entities/player/Player.tscn").instantiate()
	table.add_child(p)
	p.set_physics_process(false)
	var failures := 0
	for skin in ["studio","striker"]:
		p._clear_glb_model()
		p._setup_glb_model("res://assets/models/skins/"+skin+"_001.glb")
		var rig: Skeleton3D = p._skeleton
		var idle: AnimationPlayer = p._anim_player
		var baseline := []
		var worst := 0.0
		if p._boot.arms.size()!=2:
			quit(1)
			return
		for step in 24:
			table.rotation.y = step*TAU/24
			rig.reset_bone_poses()
			idle.seek(0.25,true,true)
			p._boot._process_modification()
			var index := 0
			for arm in p._boot.arms:
				for id in [arm[1],arm[2]]:
					var point = p.to_local(rig.to_global(rig.get_bone_global_pose(id).origin))
					if step==0:
						baseline.append(point)
					else:
						worst = maxf(worst,point.distance_to(baseline[index]))
					index+=1
		print(skin," max deviation ",worst," wrists ",baseline[1]," ",baseline[3])
		if worst>0.001 or baseline[1].x> -0.14 or baseline[3].x<0.14:
			failures+=1
	table.free()
	print("Preview arm failures ",failures)
	quit(int(failures>0))
