extends SceneTree
func _initialize():
	run.call_deferred()

func run():
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm=root.get_node("GameManager")
	root.get_node("AudioManager").set_sfx_enabled(false)
	for venue in [0,1,2]:
		gm.team_size=[5,7,11][venue]
		gm.selected_stadium=venue
		gm.stadium_time_mode=venue
		change_scene_to_file("res://levels/MainMatch.tscn")
		await scene_changed
		var game=current_scene
		var pitch=game.get_node("Pitch5v5")
		gm.apply_graphics(gm.Graphics.HIGH)
		pitch.apply_quality(gm.Graphics.HIGH)
		assert(pitch.get_node("RimLight").visible)
		var scorer=game.human_player
		assert(pitch._crowd_base_transforms.size()>0)
		if pitch._crowd_mm:
			assert(pitch._crowd_mm.mesh.get_surface_count()==1)
			game.ball.shot_released.emit(scorer,{})
			assert(pitch._crowd_team==0)
			game.ball.defensive_stop.emit(1,true)
			assert(pitch._crowd_team==1 and pitch._crowd_peak>0.7)
			pitch._on_goal_fireworks(0)
			pitch._process(0.3)
			assert(pitch._crowd_team==0 and pitch._crowd_material.get_shader_parameter("energy")>0.9)
			pitch._process(4.0)
			assert(pitch._crowd_material.get_shader_parameter("energy")==0)
		game._celebrate_goal(scorer)
		var count=0
		for mate in game.blue_players:
			if mate!=scorer and mate._celebrate_timer>0:
				count+=1
				assert(mate._motion.style=="TeamCheer")
		assert(count>0 and count<=3)
		for p in game.all_players:
			p.reset_for_kickoff()
			assert(p._celebrate_timer==0)
		pitch.apply_quality(gm.Graphics.LITE)
		assert(not pitch.get_node("RimLight").visible)
		print("STADIUM ",venue," fans ",pitch._crowd_base_transforms.size())
	print("Atmosphere checks passed")
	quit()
