extends SceneTree

var errors:=0

func check(ok:bool,label:String):
	if not ok:
		print("FAIL ",label)
		errors+=1

func _initialize():
	run.call_deferred()

func run():
	if not "season-qa-" in OS.get_user_data_dir():
		quit(2)
		return
	var pm=root.get_node("ProfileManager")
	var gm=root.get_node("GameManager")
	pm.wallet_credits=0
	check(not pm.sign_reserve(1),"insufficient funds")
	pm.wallet_credits=2000
	check(pm.sign_reserve(1) and not pm.sign_reserve(1) and pm.wallet_credits==1480,"one fee")
	var p=pm.get_active_profile()
	p.xp=200
	p.level=2
	var before=p.attributes.speed
	check(pm.spend_growth("speed") and not pm.spend_growth("shot") and p.attributes.speed==before+1,"one point")
	gm.team_size=5
	change_scene_to_file("res://levels/MainMatch.tscn")
	await scene_changed
	var game=current_scene
	paused=true
	var slot="LM" if not game.player_in_role("LM").is_human else "RM"
	check(game.substitute(slot,-102),"use signing")
	check(not game.substitute("RM",-102),"cannot double sub")
	paused=false
	var stats=game.match_summary()
	var money=pm.wallet_credits
	for i in 5:
		var result=pm.record_league_match(3,0,0,0,stats if i<2 else {})
		if i==1:
			pm.load_profiles()
			check(pm.league.rounds.size()==2 and pm.league_table()[0].pts==6,"midseason reload")
		if i==4:
			check(result.champion and result.rank==1 and pm.wallet_credits==money+500,"champion")
	pm.load_profiles()
	check(pm.growth_points()==0 and pm.get_active_profile().attributes.speed==before+1,"growth persisted")
	check(pm.career.signings["1"]==2 and pm.LeagueSim.signing(1,2).stats["pass"]==85,"signed growth")
	var seen:={}
	for fixtures in pm.career.seasons.back().rounds:
		for f in fixtures:
			var pair=[f.home,f.away]
			pair.sort()
			seen[str(pair)]=true
	check(seen.size()==15 and pm.league.rounds.is_empty(),"round robin and rollover")
	var hub=load("res://ui/SeasonHub.gd").new()
	var host:=Control.new()
	root.add_child(host)
	hub.open(host,false)
	hub._table()
	hub._table(true)
	hub._transfers()
	hub._transfers(2)
	hub._development()
	var active=pm.get_active_profile()
	active.level=3
	active.xp=400
	check(not pm.redeem_growth(),"no early exchange")
	for key in pm.STAT_KEYS:
		active.attributes[key]=99
	hub._development(true)
	var credits=pm.wallet_credits
	check(pm.redeem_growth() and not pm.redeem_growth(),"redeem once")
	pm.load_profiles()
	check(pm.wallet_credits==credits+50 and pm.growth_points()==0,"exchange saved")
	pm.league=pm._normalize_league({"matchday":5,"points":9})
	check(pm.record_league_match(1,0).champion,"legacy season")
	print("Career failures ",errors)
	quit(int(errors>0))
