extends SceneTree

var checks := 0
var errors := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		print("FAIL ",label)
		errors += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not "sk29-" in OS.get_user_data_dir():
		quit(2)
		return
	var pm: Variant = root.get_node("ProfileManager")
	var gm: Variant = root.get_node("GameManager")
	for entry in [[30,38],[60,75],[120,150],[480,300],[2700,450]]:
		var wallet: int = pm.wallet_credits
		var reward: Dictionary = pm.award_match_rewards(true,false,0,entry[0])
		check(reward.credits_earned==entry[1] and pm.wallet_credits-wallet==entry[1],"credits "+str(entry[0]))
		check(reward.xp_earned==floori(entry[1]/2.0),"experience")
	check(pm.award_match_rewards(false,true,1).credits_earned==110,"standard draw")
	check(pm.award_match_rewards(false,false,1,60).credits_earned==35,"short loss")
	check(pm.award_match_rewards(true,false,2,480).credits_earned==360,"no double goal boost")
	change_scene_to_file("res://levels/MainMatch.tscn")
	await scene_changed
	var game: Variant = current_scene
	gm.current_half = 2
	gm.score_blue = 1
	gm.score_red = 0
	game.red_tactics.rival_style = 0
	for duration in [30,120,2700]:
		gm.offline_half_seconds = duration
		var window := minf(180.0,duration*0.5)
		gm.match_time_left = window+1
		game.red_tactics._assign_unit(Vector3.ZERO)
		check(game.red_tactics.mentality==0,"hold base tactics")
		gm.match_time_left = window-1
		game.red_tactics._assign_unit(Vector3.ZERO)
		check(game.red_tactics.mentality==1,"chase late deficit")
	gm.score_blue = 2
	gm.score_red = 2
	gm.penalties_blue = 5
	gm.penalties_red = 4
	gm.offline_half_seconds = 60
	game.match_hud._on_match_ended(2,2)
	check(pm.league.points==3 and pm.league.wins==1,"win on penalties")
	check(pm.league.goals_for==2 and pm.league.goals_against==2,"goals exclude penalties")
	check(pm.career.total_wins==1 and pm.career.recent.back().result=="W","career")
	check(game.match_hud.reward_label.text.contains("+75 Credits"),"match reward")
	var paid: int = pm.wallet_credits
	game.match_hud._on_match_ended(2,2)
	check(pm.wallet_credits==paid and pm.career.recent.size()==1,"duplicate signal ignored")
	pm.record_league_match(0,0,2,3)
	check(pm.league.losses==1 and pm.league.points==3,"loss on penalties")
	pm.record_league_match(1,1)
	check(pm.league.draws==1 and pm.league.points==4,"legacy draw")
	for i in 21:
		pm.record_league_match(i,0)
	check(pm.career.recent.size()==20 and pm.career.recent.front().score.begins_with("1 "),"bounded history")
	var old: Dictionary = pm._normalize_career({"total_matches":17})
	check(old.total_matches==17 and old.get("recent",[]).is_empty(),"legacy profile")
	print("Offline rewards ",checks," failures ",errors)
	quit(1 if errors else 0)
