extends SceneTree
var failures:=0
func _initialize():
	run.call_deferred()

func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		print("FAIL ",msg)

func run():
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var gm=root.get_node("GameManager")
	for size in [5,7,11]:
		gm.team_size=size
		change_scene_to_file("res://levels/MainMatch.tscn")
		await scene_changed
		var game=current_scene
		game.set_physics_process(false)
		game._countdown_active=false
		game._clear_restart()
		var p=game.human_player
		var victim=game.red_players.back()
		var ball=game.ball
		victim.position=Vector3.ZERO
		victim.rotation.y=0
		p.position=Vector3(0,0,0.8)
		p._tackle_dir=Vector3.FORWARD
		ball.position=Vector3(0,0.11,-0.3)
		check(p.tackle_contact(victim,true)==2,"rear contact")
		p.position.z=-0.8
		p._tackle_dir=Vector3.BACK
		check(p.tackle_contact(victim,false)==0,"ball first")
		for i in 2:
			gm.is_match_active=true
			game._set_piece_timer=0
			victim.position=Vector3.ZERO
			victim.rotation.y=0
			p.position=Vector3(0,0,0.8)
			ball.reset_to_center()
			ball.force_claim(victim)
			ball.position=Vector3(0,0.11,-0.3)
			ball.steal_immunity=0
			p._foul_cooldown=0
			p._start_tackle(Vector3.FORWARD)
			check(not gm.is_match_active and game.fouls[0]==i+1,"whistle from actual tackle")
			check(game._pending_set_piece.type=="FREE_KICK","free kick")
			game._set_piece_timer=0
			game._execute_pending_set_piece()
			game._clear_restart()
		check(game.yellows[0]==2 and game.reds[0]==1 and game.blue_players.size()==size-1 and game.human_player!=p,"second caution")
		gm.is_match_active=true
		var mark=Vector3(0,0,gm.get_attack_dir_z(0)*(gm.get_pitch_length()*0.5-2))
		for defender in game.red_players:
			if defender!=victim and defender.role!="GK":
				defender.position=Vector3(5,0,0)
		game._on_foul_committed(victim,0,mark,true)
		check(game.reds[1]==1,"direct red")
		check(game._pending_set_piece.type=="PENALTY","box")
		game._set_piece_timer=0
		game._execute_pending_set_piece()
		check(game._restart_kind=="PENALTY","penalty staged")
		game._play_restart(7)
		check(gm.is_match_active and not game._restart_taker,"penalty released")
		game._last_kickoff_frame=-1
		game._reset_positions_for_kickoff()
		check(not game.all_players.has(p) and not p.visible and game._center_player!=null,"kickoff after red")
		game.apply_sheet()
		var sheet=load("res://ui/TeamSheet.gd").new()
		sheet.open(game.match_hud,game)
		sheet._select(p.get_meta("sub_role"))
		check(sheet.swap.disabled,"no replacement after red")
		sheet.close()
		game.set_physics_process(true)
		game._countdown_timer=0.01
		game.restart_left=0.01
		for i in 180:
			await physics_frame
		print("REF OK ",size," ",game.match_summary())
		for tick in 12:
			await physics_frame
	print("REF failures ",failures)
	quit(1 if failures else 0)
