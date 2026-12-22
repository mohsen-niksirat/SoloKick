extends SceneTree

var failures := 0
var count := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		print("FAIL ",label)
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
		game.human_player = null
		for half in [1,2]:
			gm.current_half = half
			for side in 2:
				game._last_kickoff_frame = -1
				game._kickoff_half = half
				game._kickoff_team = side
				game._reset_positions_for_kickoff()
				game._prepare_center_pass()
				var group: Variant = game.blue_tactics if side == 0 else game.red_tactics
				var attack: float = gm.get_attack_dir_z(side)
				var option: Variant = game._restart_option
				check(option.role == "MID" and (size == 11 or option.position.x*attack > 0),"mirrored receiver")
				check(option.position.z*attack < 0 and option.position.length() < 4.1,"short pass")
				var outlets := 0
				for mate in group.teammates:
					if mate.role == "MID" and mate.position.x*attack < 0 and mate.position.length() < 8:
						outlets += 1
					mate.position = Vector3(0,0,-12)*attack
				check(outlets == (1 if size == 7 else 0),"opposite outlet")
				for opp in group.opponents:
					opp.position = Vector3(0,0,12)*attack
					opp.velocity = Vector3.ZERO
				var target := Vector3(6,0,-3)*attack
				check(group._find_support_shift(Vector3.ZERO,target,0) == 0,"open lane")
				group.opponents[1].position = target*0.5
				var shift: float = group._find_support_shift(Vector3.ZERO,target,0)
				check(shift != 0,"blocked return")
				check(group._pivot_lane_open(Vector3.ZERO,target+Vector3(0,0,shift*attack)),"clear alternative")
				group._support_shift = shift
				group._on_kickoff_reset()
				check(group._support_shift == 0,"clear previous shift")
	print("Midfield ",count," failures ",failures)
	quit(int(failures > 0))
