extends SceneTree

var count := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	count += 1
	if not ok:
		print("FAIL ",message)
		failures += 1

func run() -> void:
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm := root.get_node("GameManager")
	root.get_node("AudioManager").set_sfx_enabled(false)
	for size in [7,11]:
		gm.team_size = size
		change_scene_to_file("res://levels/MainMatch.tscn")
		await scene_changed
		var game: Variant = current_scene
		game.set_physics_process(false)
		game.human_player.is_human = false
		game.red_tactics.rival_style = 0
		var length: float = gm.get_pitch_length()*0.5
		for half in [1,2]:
			gm.current_half = half
			for flank in [-1.0,1.0]:
				var mirrored := {}
				for side in 2:
					var group: Variant = game.blue_tactics if side==0 else game.red_tactics
					var dir: float = gm.get_attack_dir_z(side)
					var wide := Vector3(9*flank,0,length-9)*dir
					var actors := {}
					for mate in group.teammates:
						actors[mate.get_meta("sub_role")] = mate
						mate.position = Vector3(0,0,-length*0.45)*dir
						mate.velocity = Vector3.ZERO
					for opponent in group.opponents:
						opponent.position = Vector3(0,0,-length*0.4)*dir
						opponent.velocity = Vector3.ZERO
					var carrier: Node3D = actors["RB"]
					carrier.position = wide
					game.ball.position = wide
					game.ball.owner_player = carrier
					group.outlets.clear()
					group.support = null
					group._assign_unit(wide)
					for role in actors:
						var anchor: Vector3 = group.get_formation_anchor(actors[role])*dir
						if side==0:
							mirrored[role] = anchor
						else:
							check(anchor.is_equal_approx(mirrored[role]),"mirrored "+role)
					var target: Vector3 = group.get_formation_anchor(actors.ST)
					check(target.x*wide.x>0 and absf(target.x)<2,"near post")
					if size==11:
						var far: Node3D = actors.RW if flank>0 else actors.LW
						var far_target: Vector3 = group.get_formation_anchor(far)
						check(far_target.x*wide.x<0 and far_target.distance_to(target)>4,"far post")
						check(group.get_formation_anchor(actors.CDM).z*dir<length*0.35,"screen behind")
					actors.ST.position = target
					check(group.get_best_pass_target(carrier)==actors.ST,"open central pass")
					group.opponents[1].position = wide.lerp(target,0.5)
					check(group.get_best_pass_target(carrier)!=actors.ST,"reject blocked pass")
	print("Chance creation ",count," failures ",failures)
	quit(int(failures>0))
