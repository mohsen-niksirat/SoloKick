extends SceneTree

var failures := 0

func _initialize():
	run.call_deferred()

func verify(ok,label):
	if not ok:
		print("FAIL ",label)
		failures+=1

func run():
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	root.get_node("AudioManager").set_sfx_enabled(false)
	var ball = load("res://entities/ball/Ball.tscn").instantiate()
	root.add_child(ball)
	ball.set_physics_process(false)
	for skin in ["studio","striker"]:
		var p = load("res://entities/player/Player.tscn").instantiate()
		root.add_child(p)
		p.ball_ref = ball
		p.set_physics_process(false)
		p.set_process(false)
		p._clear_glb_model()
		p._setup_glb_model("res://assets/models/skins/"+skin+"_001.glb")
		var player = p._anim_player
		var r = p._skeleton
		var head = r.find_bone("head" if skin=="studio" else "Head")
		var foot = r.find_bone("foot_r" if skin=="studio" else "Foot_R")
		if not player.has_animation_library("SK"):
			print("Missing local library ",skin)
			quit(2)
			return
		for key in ["Carry","Back","Low","DiveL","DiveR","Pass","Scissor"]:
			var name = "SK/"+key
			var anim = player.get_animation(name)
			player.play(name,0)
			var peak = 0.0
			var lateral = 0.0
			var first = Vector3.ZERO
			var gap = 0.0
			for j in 31:
				player.seek(anim.length*j/30,true,true)
				var h = r.get_bone_global_pose(head).origin
				var f = r.get_bone_global_pose(foot).origin
				verify(h.is_finite() and f.is_finite() and f.y>-0.01,name)
				peak = maxf(peak,f.y)
				if absf(h.x)>absf(lateral):
					lateral = h.x
				if j==0:
					first = f
				if j==29:
					gap = first.distance_to(f)
			print(skin," ",key," foot peak ",snappedf(peak,0.01)," head x ",snappedf(lateral,0.01)," seam ",snappedf(gap,0.01))
			if key in ["Carry","Back"]:
				verify(anim.loop_mode==Animation.LOOP_LINEAR and gap<0.23,key)
			if key=="DiveL": verify(lateral>0.3,key)
			if key=="DiveR": verify(lateral< -0.3,key)
			if key=="Scissor": verify(peak>1.3,key)
		p.velocity = Vector3.FORWARD*4
		ball.owner_player = p
		p._update_procedural_anim(0.016,4)
		verify(player.current_animation=="SK/Carry","carry")
		ball.owner_player = null
		p.velocity = Vector3.BACK*3
		p._update_procedural_anim(0.016,3)
		verify(player.current_animation=="SK/Back","back")
		p.velocity = Vector3.ZERO
		ball.position = Vector3(0,0.11,-0.35)
		p._perform_pass(Vector3.FORWARD)
		p._update_procedural_anim(0.016,0)
		verify(player.current_animation=="SK/Pass","pass")
		ball.position = Vector3(0,0.95,-0.35)
		p._perform_shoot(Vector3.FORWARD,1,0,true)
		p._update_procedural_anim(0.016,0)
		verify(player.current_animation=="SK/Scissor","scissor")
		p.role = "GK"
		for dx in [-2,2,0.5]:
			p.reset_for_kickoff()
			p.trigger_gk_dive(dx,0.5)
			p._update_procedural_anim(0.016,0)
			verify(player.current_animation==("SK/Low" if dx==0.5 else ("SK/DiveL" if dx<0 else "SK/DiveR")),"save")
		p.reset_for_kickoff()
		verify(p._football_left==0,"reset")
		p._clear_glb_model()
		p._setup_glb_model("res://assets/models/skins/"+skin+"_001.glb")
		player = p._anim_player
		if player.has_animation_library("GK"):
			verify(player.get_animation_library("GK").get_animation_list().size()==16,"keeper library")
			for key in player.get_animation_library("GK").get_animation_list():
				var clip = player.get_animation("GK/"+key)
				for track in clip.get_track_count():
					verify(clip.track_get_key_count(track)>1,"empty track")
					for index in clip.track_get_key_count(track):
						verify(clip.track_get_key_value(track,index).is_finite(),"invalid pose")
			for dx in [-2,2,-0.5,0.5]:
				p.reset_for_kickoff()
				p.trigger_gk_dive(dx,0.5)
				p._update_procedural_anim(0.016,0)
				var expected = ("Save" if abs(dx)>1 else "Block")+("L" if dx<0 else "R")
				verify(player.current_animation=="GK/"+expected,expected)
			for kind in [[0.15,6,"Gather"],[0.8,10,"Waist"],[1.25,12,"Chest"],[2,10,"High"],[2,22,"Punch"]]:
				p.reset_for_kickoff()
				p.anticipate_save(kind[0],kind[1],0.05,0)
				p._update_procedural_anim(0.016,0)
				verify(player.current_animation=="GK/"+kind[2],kind)
			for dx in [-2,2,0]:
				p.reset_for_kickoff()
				p.velocity = Vector3.RIGHT*dx
				p._update_procedural_anim(0.016,abs(dx))
				verify(player.current_animation==("GK/Ready" if dx==0 else ("GK/StepL" if dx<0 else "GK/StepR")),"shuffle")
			var mate = load("res://entities/player/Player.tscn").instantiate()
			root.add_child(mate)
			for dist in [8,19,0]:
				p.reset_for_kickoff()
				p.is_gk_holding = true
				ball.owner_player = p
				ball.position = Vector3(0,1.15,-0.5)
				p._update_procedural_anim(0.016,0)
				verify(player.current_animation=="GK/Hold","hold")
				player.advance(0.2)
				ball._update_visuals(0.016)
				verify(ball._mesh.global_position.distance_to(p.keeper_hand_point(Vector3.ZERO))<0.01,"grip")
				mate.position = Vector3.FORWARD*dist
				p.pass_receiver = mate if dist else null
				p.prepare_distribution(p.pass_receiver,0.15)
				var key = "GK/Punt" if not dist else ("GK/Roll" if dist==8 else "GK/Throw")
				verify(player.current_animation==key,"windup")
				p._perform_pass(Vector3.FORWARD)
				p._update_procedural_anim(0.016,0)
				verify(player.current_animation==key and ball._mesh.position==Vector3.ZERO,key)
			mate.free()
		else:
			print("SKIP optional keeper library ",skin)
		p.free()
	ball.free()
	print("Motion failures ",failures)
	quit(int(failures>0))
