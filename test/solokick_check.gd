extends SceneTree
## End-to-end automated gameplay & systems smoke test for SoloKick.
## Run with:
##   godot --headless --path . --script test/solokick_check.gd

var state: int = 0
var t: float = 0.0
var total: float = 0.0
var checks: int = 0
var failures: Array[String] = []
var bot_start: Dictionary = {}
var gm: Node
var started: bool = false


func _initialize() -> void:
	Engine.time_scale = 4.0


func expect(cond: bool, label: String) -> void:
	checks += 1
	if cond:
		print("  ok   ", label)
	else:
		failures.append(label)
		print("  FAIL ", label)


func _process(delta: float) -> bool:
	t += delta
	total += delta
	if total > 180.0:
		expect(false, "timeout in state %d" % state)
		_finish()
		return true

	gm = root.get_node_or_null("GameManager")
	if gm == null:
		return false

	if not started:
		started = true
		change_scene_to_file("res://levels/MainMatch.tscn")
		return false

	var scene: Node = current_scene
	if scene == null:
		return false

	var players: Array = scene.get("all_players") if scene.get("all_players") != null else []
	var ball: Node = scene.get("ball")

	match state:
		0:
			if t < 0.4 or players.size() < 10:
				if t > 20.0:
					expect(false, "MainMatch scene loaded with 10 players")
					_finish()
					return true
				return false
			expect(scene != null, "MainMatch scene loaded")
			expect(players.size() == 10, "10 players spawned (5v5)")
			var human: Variant = scene.get("human_player")
			expect(human != null and bool(human.get("is_human")), "human controls exactly one player")
			var humans: int = 0
			var gks: int = 0
			for p in players:
				if bool(p.get("is_human")):
					humans += 1
				if str(p.get("role")) == "GK":
					gks += 1
			expect(humans == 1, "single-player lock: 9 AI bots + 1 human")
			expect(gks == 2, "one goalkeeper per team")
			expect(ball != null, "ball exists")
			_check_small_sided(scene)
			_check_patch(scene, ball)
			_check_kit(scene)
			_check_scale_and_rig(scene, ball)
			expect(bool(scene.get("_countdown_active")), "kickoff countdown started")
			state = 1
			t = 0.0

		1:
			if bool(scene.get("_countdown_active")) or not bool(gm.get("is_match_active")):
				return false
			expect(true, "countdown finished into active match")
			if scene.get("_restart_taker") == scene.get("human_player"):
				scene.get("touch_controls").set("_queued_pass",true)
			for p in players:
				if not bool(p.get("is_human")):
					bot_start[p] = p.get("global_position")
			state = 2
			t = 0.0

		2:
			if t < 2.0:
				return false
			var moved: int = 0
			for p in players:
				if not bool(p.get("is_human")) and bot_start.has(p):
					if p.get("global_position").distance_to(bot_start[p]) > 0.5:
						moved += 1
			expect(moved >= 5, "AI bots move on their own (%d/9)" % moved)

			var on_pitch: bool = true
			for p in players:
				var pos: Vector3 = p.get("global_position")
				if absf(pos.x) > 13.0 or absf(pos.z) > 21.5:
					on_pitch = false
			expect(on_pitch, "all players stay inside pitch bounds")

			# Trigger a deterministic goal for TEAM_BLUE (attacks -Z in Half 1, past the GK)
			var human: Variant = scene.get("human_player")
			if ball.has_method("release"):
				ball.call("release")
			ball.set("global_position", Vector3(1.8, ball.BALL_RADIUS, -19.85))
			ball.call("kick", Vector3(0.0, 0.0, -22.0), human)
			state = 3
			t = 0.0

		3:
			if int(gm.get("score_blue")) >= 1:
				expect(true, "ball crossing goal line scores for TEAM_BLUE")
				state = 4
				t = 0.0
				return false
			if t > 8.0:
				expect(false, "ball crossing goal line scores (score_blue=%d, ball_z=%.2f)" % [int(gm.get("score_blue")), ball.get("global_position").z])
				_finish()
				return true

		4:
			if bool(scene.get("_countdown_active")):
				expect(true, "kickoff reset triggered after goal")
				expect(not scene._is_playing_replay and ball.global_position.is_equal_approx(Vector3(0, ball.BALL_RADIUS, 0)), "replay cannot overwrite kickoff")
				_check_second_half_swap()
				_check_profiles_and_body_stats()
				_check_economy_and_quests()
				_check_transfer_market()
				_check_hud_v050(scene)
				_check_stage_abc()
				_check_v090_v095()
				_check_v105_iterations(scene, ball)
				_check_v114_batch2(scene)
				_check_wide_shot_regression(ball)
				_check_v151_stabilization(scene)
				_check_radar_chart()
				_check_scenes_instantiate()
				_load_format(7)
				return false
			if t > 12.0:
				expect(false, "kickoff reset triggered after goal")
				_finish()
				return true

		7, 11:
			# Match the 5v5 input path. Players hold position during protected kickoff.
			if scene._restart_kind == "KICKOFF" and scene._restart_taker == scene.human_player:
				scene.touch_controls.set("_queued_pass",true)
			if scene._countdown_active:
				t = 0.0
				return false
			if t < 2.0:
				return false
			expect(players.size() == 2 * state, "%dv%d roster" % [state, state])
			_check_shared_materials(scene)
			var keepers := 0
			var moving := 0
			var inside := true
			for p in players:
				var pos: Vector3 = p.global_position
				inside = inside and absf(pos.x) < gm.get_pitch_width() / 2 and absf(pos.z) < gm.get_pitch_length() / 2
				if p.role == "GK" and p._is_in_own_penalty_box():
					keepers += 1
				if not p.is_human and p.velocity.length_squared() > 0.01:
					moving += 1
			expect(inside and keepers == 2, "%dv%d pitch and keeper bounds" % [state, state])
			expect(moving >= 2, "%dv%d live AI" % [state, state])
			if state == 11:
				_check_team_shape(scene)
			if state == 7:
				_load_format(11)
				return false
			_finish()
			return true
	return false


func _load_format(size: int) -> void:
	state = size
	t = 0.0
	gm.set("team_size", size)
	change_scene_to_file("res://levels/MainMatch.tscn")


func _check_second_half_swap() -> void:
	var prev_half: int = int(gm.get("current_half"))
	gm.set("current_half", 1)
	var dir_h1: float = float(gm.call("get_attack_dir_z", 0))
	gm.set("current_half", 2)
	var dir_h2: float = float(gm.call("get_attack_dir_z", 0))
	gm.set("current_half", prev_half)
	expect(dir_h1 != dir_h2, "2nd-half side swap flips attack direction (%.0f -> %.0f)" % [dir_h1, dir_h2])


func _check_profiles_and_body_stats() -> void:
	var pm: Node = root.get_node_or_null("ProfileManager")
	expect(pm != null, "ProfileManager autoload exists")
	if pm == null:
		return
	var slots: Array = pm.get("slots")
	expect(slots.size() == 5, "5 player roster slots exist")
	var active: Dictionary = pm.call("get_active_profile")
	expect(not active.is_empty(), "active profile loaded")

	var tall_profile: Dictionary = active.duplicate(true)
	tall_profile["appearance"] = {"height_scale": 1.15, "build_scale": 1.15}
	var short_profile: Dictionary = active.duplicate(true)
	short_profile["appearance"] = {"height_scale": 0.85, "build_scale": 0.88}

	var eff_tall: Dictionary = pm.call("get_effective_attributes", tall_profile)
	var eff_short: Dictionary = pm.call("get_effective_attributes", short_profile)
	expect(int(eff_short.get("speed", 0)) > int(eff_tall.get("speed", 0)), "shorter/leaner build has higher effective speed")
	expect(int(eff_tall.get("shot", 0)) > int(eff_short.get("shot", 0)), "taller/stronger build has higher effective shot")
	var ovr: float = float(pm.call("get_overall_rating_10", eff_tall))
	expect(ovr >= 1.0 and ovr <= 10.0, "OVR rating is on 1.0..10.0 scale (%.1f)" % ovr)


func _check_economy_and_quests() -> void:
	var eg: Node = root.get_node_or_null("EconomyGateway")
	expect(eg != null, "EconomyGateway autoload exists")
	if eg == null:
		return
	var stadium: Dictionary = eg.call("get_stadium_state")
	expect(stadium.has("turf_level") and stadium.has("stands_level"), "stadium state loaded")
	var catalog: Array = eg.call("get_shop_catalog")
	expect(catalog.size() >= 6, "shop catalog populated (%d items)" % catalog.size())
	var skins: Array = eg.call("get_character_skins")
	expect(skins.size() >= 4, "character skins catalog populated (%d skins)" % skins.size())
	var quests: Array = eg.call("get_quests")
	expect(quests.size() == 3, "3 quests available")


func _check_transfer_market() -> void:
	var eg: Node = root.get_node_or_null("EconomyGateway")
	var pm: Node = root.get_node_or_null("ProfileManager")
	if eg == null or pm == null:
		return
	var listings: Array = eg.call("get_market_listings")
	expect(listings.size() == 4, "4 star players listed in Transfer Market")
	var sell_val: int = int(eg.call("get_player_sell_value", int(pm.get("active_slot_id"))))
	expect(sell_val >= 60, "active player has valid sell value (%d CR)" % sell_val)

	# Non-destructive round-trip test: temporarily grant credits via shared wallet, buy a star, then sell it back
	var orig_wallet: int = int(pm.call("get_credits"))
	pm.call("add_credits", 600)
	var buy_res: Dictionary = eg.call("buy_market_player", "star_wall")
	var bought_ok: bool = bool(buy_res.get("ok", false))
	expect(bought_ok, "buy_market_player signs Star Player into free slot")
	if bought_ok:
		var new_slot: int = int(buy_res.get("slot_id", -1))
		var sell_res: Dictionary = eg.call("sell_roster_player", new_slot)
		expect(bool(sell_res.get("ok", false)) and int(sell_res.get("credits_gained", 0)) >= 60, "sell_roster_player sells slot and pays credits")
	# Restore original wallet cleanly
	pm.set("wallet_credits", orig_wallet)
	pm.call("save_profiles")


func _check_hud_v050(scene: Node) -> void:
	var hud: Node = scene.get_node_or_null("MatchHUD")
	expect(hud != null, "MatchHUD node exists in MainMatch")
	if hud == null:
		return
	var minimap: Node = hud.find_child("Minimap", true, false)
	var stamina_bar: Node = hud.find_child("StaminaBar", true, false)
	var pause_btn: Node = hud.find_child("PauseBtn", true, false)
	var pause_panel: Node = hud.find_child("PausePanel", true, false)
	expect(minimap != null, "MatchHUD Minimap node exists")
	expect(stamina_bar != null, "MatchHUD StaminaBar node exists")
	expect(pause_btn != null and pause_panel != null, "MatchHUD PauseBtn and PausePanel exist")


func _check_stage_abc() -> void:
	# Stage A: PlayerCommand skill_dash & curve_input + Golden Goal OT
	var cmd_script: Script = load("res://core/PlayerCommand.gd")
	expect(cmd_script != null, "PlayerCommand.gd loads cleanly")
	if cmd_script != null:
		var cmd: Variant = cmd_script.new()
		expect("skill_dash" in cmd and "curve_input" in cmd, "PlayerCommand has skill_dash and curve_input")

	# Stage B: Practice Mode flag & Day/Sunset/Night time mode
	expect("is_practice_mode" in gm, "GameManager has is_practice_mode")
	gm.set("stadium_time_mode", 2)
	expect(str(gm.call("get_stadium_time_name")) == "NIGHT", "stadium_time_mode cycles to NIGHT")
	gm.set("stadium_time_mode", 0)

	# Stage C: Settings persistence, SFX toggle, Performance Mode, default_camera
	var pm: Node = root.get_node_or_null("ProfileManager")
	var am: Node = root.get_node_or_null("AudioManager")
	if pm != null and am != null:
		var orig_settings: Dictionary = pm.get("settings").duplicate(true)
		pm.call("update_settings", {"sfx_enabled": false, "performance_mode": true, "default_camera": 2})
		expect(not bool(am.get("sfx_enabled")), "SFX mute setting applies to AudioManager")
		expect(Engine.max_fps == 30, "Performance Mode caps Engine.max_fps to 30")
		expect(int(gm.get("selected_camera_mode")) == 2, "default_camera setting applies to GameManager")
		# Restore original settings
		pm.call("update_settings", orig_settings)
		expect(bool(am.get("sfx_enabled")) == bool(orig_settings.get("sfx_enabled", true)), "original settings restored cleanly")


func _check_v090_v095() -> void:
	# v0.9.0 / v1.5.1 (#7): Real Best-of-5 Penalty Shootout API (early mathematical decision & unmutated match score)
	expect("is_penalty_shootout" in gm and gm.has_method("record_penalty_kick"), "GameManager has Best-of-5 record_penalty_kick API")
	var prev_pen: bool = bool(gm.get("is_penalty_shootout"))
	var prev_pb: int = int(gm.get("penalties_blue"))
	var prev_pr: int = int(gm.get("penalties_red"))
	var prev_sb: int = int(gm.get("score_blue"))
	var prev_sr: int = int(gm.get("score_red"))
	gm.set("is_penalty_shootout", true)
	gm.set("penalties_blue", 0)
	gm.set("penalties_red", 0)
	gm.set("penalties_taken_blue", 0)
	gm.set("penalties_taken_red", 0)
	gm.set("penalty_round", 1)
	gm.set("penalty_kicker_team", 0)
	# Blue scores 3, Red misses 3 -> mathematically decided early after 3 rounds (3-0, Red has 2 left)
	var fin_early: bool = false
	for _i in range(3):
		var r_b: Variant = gm.call("record_penalty_kick", 0, true)
		var r_r: Variant = gm.call("record_penalty_kick", 1, false)
		fin_early = bool(r_r.get("finished", false)) if typeof(r_r) == TYPE_DICTIONARY else bool(r_r)
		if not fin_early and typeof(r_b) == TYPE_DICTIONARY:
			fin_early = bool(r_b.get("finished", false))
	expect(fin_early and int(gm.get("penalties_blue")) == 3 and int(gm.get("penalties_red")) == 0, "Best-of-5 Penalty Shootout decides early at 3-0 after 3 rounds")
	expect(int(gm.get("score_blue")) == prev_sb and int(gm.get("score_red")) == prev_sr, "Penalty Shootout does NOT mutate regular match score")
	gm.set("is_penalty_shootout", prev_pen)
	gm.set("penalties_blue", prev_pb)
	gm.set("penalties_red", prev_pr)
	gm.set("score_blue", prev_sb)
	gm.set("score_red", prev_sr)

	# v0.9.0: Career Stats & Trophies
	var pm: Node = root.get_node_or_null("ProfileManager")
	if pm != null:
		expect("career" in pm and pm.has_method("record_career_match"), "ProfileManager has career stats & record_career_match")
		var orig_career: Dictionary = pm.get("career").duplicate(true)
		var orig_matches: int = int(orig_career.get("total_matches", 0))
		pm.call("record_career_match", true, 3, 9.2, false)
		var updated: Dictionary = pm.get("career")
		expect(int(updated.get("total_matches", 0)) == orig_matches + 1, "record_career_match increments total_matches")
		expect(float(updated.get("best_rating", 0.0)) >= 9.2, "record_career_match updates best_rating")
		pm.set("career", orig_career)
		pm.call("save_profiles")

	# v0.9.5: EconomyGateway server_url & is_server_mode()
	var eg: Node = root.get_node_or_null("EconomyGateway")
	if eg != null:
		expect(eg.has_method("is_server_mode"), "EconomyGateway has is_server_mode() hook")
		var orig_url: String = str(eg.get("server_url"))
		eg.set("server_url", "")
		expect(not bool(eg.call("is_server_mode")), "EconomyGateway defaults to offline mode when server_url is empty")
		eg.set("server_url", "http://127.0.0.1:8000")
		expect(bool(eg.call("is_server_mode")), "EconomyGateway switches to server mode when server_url is set")
		eg.set("server_url", orig_url)


func _check_v105_iterations(scene: Node, ball: Node) -> void:
	# Iteration 1: ON FIRE! hot-streak momentum & difficulty GK helpers
	var human: Variant = scene.get("human_player")
	expect(human != null and human.has_method("ignite_on_fire"), "PlayerController has ignite_on_fire() API")
	if human != null and human.has_method("ignite_on_fire"):
		human.call("ignite_on_fire", 12.0)
		expect(bool(human.get("is_on_fire")), "ignite_on_fire() activates ON FIRE! state")
	expect(gm.has_method("get_gk_reaction_delay") and gm.has_method("get_gk_reach_mult"), "GameManager has difficulty-scaled GK helpers")

	# Iteration 2: Live Team Tactical Mentality
	expect("team_mentality" in gm and gm.has_method("cycle_team_mentality"), "GameManager has team_mentality & cycle_team_mentality()")
	var orig_ment: int = int(gm.get("team_mentality"))
	gm.call("cycle_team_mentality")
	expect(int(gm.get("team_mentality")) != orig_ment, "cycle_team_mentality() advances tactical mentality")
	gm.set("team_mentality", orig_ment)

	# Iteration 3: Shot Speed KM/H Telemetry
	expect("last_goal_speed_kmh" in ball and int(ball.get("last_goal_speed_kmh")) >= 25, "BallController recorded goal speed telemetry (%d KM/H)" % int(ball.get("last_goal_speed_kmh")))

	# Iteration 4: 1v1 Street Boss Duel Mode
	expect("is_boss_duel" in gm and "boss_duel_index" in gm, "GameManager has Boss Duel state")

	# Iteration 5: Dynamic Rain Weather & Possession % Tracking
	expect("weather_mode" in gm and gm.has_method("get_weather_name"), "GameManager has weather_mode & get_weather_name()")
	gm.set("weather_mode", 1)
	expect(str(gm.call("get_weather_name")) == "RAIN", "weather_mode switches to RAIN")
	gm.set("weather_mode", 0)
	expect(scene.has_method("get_blue_possession_pct"), "MainMatch has get_blue_possession_pct() tracking")
	var poss_pct: int = int(scene.call("get_blue_possession_pct"))
	expect(poss_pct >= 0 and poss_pct <= 100, "get_blue_possession_pct() returns valid percentage (%d%%)" % poss_pct)


func _check_v114_batch2(scene: Node) -> void:
	# Batch 2 Iter 1: Pass-Target Highlight & find_best_pass_target
	var human: Variant = scene.get("human_player")
	expect(human != null and human.has_method("find_best_pass_target") and human.has_method("set_pass_target_highlighted"), "PlayerController has Pass-Target highlight API")
	if human != null and human.has_method("set_pass_target_highlighted"):
		human.call("set_pass_target_highlighted", true)
		human.call("set_pass_target_highlighted", false)
		expect(true, "set_pass_target_highlighted toggles cleanly")

	# Batch 2 Iter 2: Goal Celebration & Camera Goal Zoom
	expect(human != null and human.has_method("trigger_celebration"), "PlayerController has trigger_celebration() API")
	if human != null and human.has_method("trigger_celebration"):
		human.call("trigger_celebration", 1.0)
		expect(true, "trigger_celebration() executes cleanly")
	var cam_rig: Node = scene.get_node_or_null("CameraRig")
	expect(cam_rig != null and cam_rig.has_method("trigger_goal_zoom"), "CameraRig has trigger_goal_zoom() API")
	if cam_rig != null and cam_rig.has_method("trigger_goal_zoom"):
		cam_rig.call("trigger_goal_zoom", 0.5)
		expect(true, "trigger_goal_zoom() executes cleanly")

	# Batch 2 Iter 3: Mystery Pack Loot Crate (non-destructive)
	var eg: Node = root.get_node_or_null("EconomyGateway")
	var pm: Node = root.get_node_or_null("ProfileManager")
	if eg != null and pm != null:
		expect(eg.has_method("open_mystery_pack"), "EconomyGateway has open_mystery_pack() API")
		var active: Dictionary = pm.call("get_active_profile")
		var orig_wallet: int = int(pm.call("get_credits"))
		var orig_attrs: Dictionary = active.get("attributes", {}).duplicate(true)
		var orig_inv: Dictionary = pm.get("inventory").duplicate(true)
		pm.call("add_credits", 200)
		var pack_res: Dictionary = eg.call("open_mystery_pack")
		expect(bool(pack_res.get("ok", false)) and str(pack_res.get("rarity", "")) in ["COMMON", "RARE", "EPIC"], "open_mystery_pack() rolls valid rarity (%s: %s)" % [str(pack_res.get("rarity", "")), str(pack_res.get("reward_text", ""))])
		# Restore original profile state
		pm.set("wallet_credits", orig_wallet)
		active["attributes"] = orig_attrs
		pm.set("inventory", orig_inv)
		pm.call("save_profiles")

	# Batch 2 Iter 5: Club Division Rank System
	if pm != null:
		expect(pm.has_method("get_club_division"), "ProfileManager has get_club_division() API")
		var div: Dictionary = pm.call("get_club_division")
		expect(div.has("name") and div.has("color") and str(div["name"]) in ["BRONZE", "SILVER", "GOLD", "PLATINUM", "LEGEND"], "get_club_division() returns valid rank (%s)" % str(div.get("name", "")))


func _check_wide_shot_regression(ball: Node) -> void:
	var eb: Node = root.get_node_or_null("EventBus")
	if ball == null or eb == null:
		return
	var prev_blue: int = int(gm.get("score_blue"))
	var prev_red: int = int(gm.get("score_red"))
	var triggered: Array = [false, ""]
	var cb := func(piece_type: String, _team: int, _spot: Vector3) -> void:
		triggered[0] = true
		triggered[1] = piece_type
	eb.connect("set_piece_triggered", cb)
	ball.set("goal_locked", false)
	ball.set("global_position", Vector3(9.0, ball.BALL_RADIUS, -20.5))
	if ball.has_method("_check_goal_scored"):
		ball.call("_check_goal_scored")
	eb.disconnect("set_piece_triggered", cb)
	expect(int(gm.get("score_blue")) == prev_blue and int(gm.get("score_red")) == prev_red, "wide shot outside goal does NOT score a false goal")
	expect(bool(triggered[0]) and str(triggered[1]) in ["CORNER", "GOAL_KICK"], "wide shot triggers set_piece_triggered (%s)" % str(triggered[1]))

	# v1.4.0: 5v5 / 7v7 / 11v11 dynamic pitch sizing & stadium selector
	var orig_ts: int = int(gm.get("team_size"))
	gm.set("team_size", 11)
	expect(absf(float(gm.call("get_pitch_length")) - 72.0) < 0.1 and absf(float(gm.call("get_pitch_width")) - 46.0) < 0.1, "11v11 sets pitch to 72x46m")
	gm.set("team_size", orig_ts)
	expect(gm.has_method("get_stadium_name") and not str(gm.call("get_stadium_name")).is_empty(), "GameManager.get_stadium_name() returns valid stadium")


func _check_v151_stabilization(scene: Node) -> void:
	# #2 & #3: Every model path in EconomyGateway.CHARACTER_SKINS and PlayerController.DEFAULT_MODEL_PATH exists
	var eg: Node = root.get_node_or_null("EconomyGateway")
	var all_skins_exist: bool = true
	if eg != null:
		for skin in eg.call("get_character_skins"):
			var mp: String = str(skin.get("model_path", ""))
			if not mp.is_empty() and not ResourceLoader.exists(mp):
				all_skins_exist = false
	expect(all_skins_exist, "v1.5.1 #2: all CHARACTER_SKINS model_path entries exist on disk")

	var pc_script: Script = load("res://entities/player/PlayerController.gd")
	var def_model: String = str(pc_script.get("DEFAULT_MODEL_PATH")) if pc_script != null else ""
	expect(not def_model.is_empty() and ResourceLoader.exists(def_model), "v1.5.1 #3: PlayerController.DEFAULT_MODEL_PATH exists (%s)" % def_model)

	# #4: 7v7 (14 players) & 11v11 (22 players) AI brain tactics team == player team
	var match_ps: PackedScene = load("res://levels/MainMatch.tscn")
	var orig_ts: int = int(gm.get("team_size"))
	for ts in [7, 11]:
		gm.set("team_size", ts)
		var m_inst: Node = match_ps.instantiate()
		root.add_child(m_inst)
		var m_players: Array = m_inst.get("all_players")
		var m_brains: Array = m_inst.get("ai_brains")
		var tactics_ok: bool = (m_players.size() == ts * 2)
		for br in m_brains:
			if br.get("player") != null and br.get("tactical_brain") != null:
				if int(br.get("player").get("team")) != int(br.get("tactical_brain").get("team")):
					tactics_ok = false
		expect(tactics_ok, "v1.5.1 #4: %dv%d spawns %d players with matching team tactics" % [ts, ts, ts * 2])
		m_inst.free()
	gm.set("team_size", orig_ts)

	# #6: Same-frame kickoff debounce
	if scene.has_method("_reset_positions_for_kickoff"):
		var f_before: int = int(scene.get("_last_kickoff_frame"))
		scene.call("_reset_positions_for_kickoff")
		var f_after: int = int(scene.get("_last_kickoff_frame"))
		expect(f_after == Engine.get_physics_frames() or f_after == f_before, "v1.5.1 #6: same-frame kickoff debounce tracks physics frame")

	# #8: Fresh PlayerCommand per _dict_to_command call
	if scene.has_method("_dict_to_command"):
		var c1: Variant = scene.call("_dict_to_command", {"kp": true})
		var c2: Variant = scene.call("_dict_to_command", {"ks": true})
		expect(c1 != c2 and bool(c1.get("kick_pass")) and not bool(c2.get("kick_pass")), "v1.5.1 #8: _dict_to_command returns fresh isolated PlayerCommand instances")

	# #9: Shared wallet across slot switch
	var pm: Node = root.get_node_or_null("ProfileManager")
	if pm != null and pm.has_method("get_credits"):
		var w1: int = int(pm.call("get_credits"))
		var orig_slot: int = int(pm.get("active_slot_id"))
		var created_tmp: bool = false
		if pm.call("get_slot", 1) == null:
			pm.call("create_slot", 1, "WalletTest", "MID", 8)
			created_tmp = true
		pm.call("set_active_slot", 1)
		var w2: int = int(pm.call("get_credits"))
		pm.call("set_active_slot", orig_slot)
		if created_tmp:
			pm.call("delete_slot", 1)
		expect(w1 == w2, "v1.5.1 #9: wallet credits stay shared across slot switches (%d == %d)" % [w1, w2])

	# #11: Host occupies exactly 1 slot after host_match()
	var nm: Node = root.get_node_or_null("NetworkManager")
	if nm != null:
		var err: int = int(nm.call("host_match", 17777))
		var p_slots: Dictionary = nm.get("peer_to_slot")
		expect(err == OK and p_slots.size() == 1, "v1.5.1 #11: host_match() assigns Host to exactly 1 slot (count=%d)" % p_slots.size())
		nm.call("disconnect_match")

	# #12: Save file has save_version == 1 and .bak backup
	if pm != null:
		pm.call("save_profiles")
		pm.call("save_profiles")
		var save_ok: bool = false
		if FileAccess.file_exists("user://saves/profiles.json"):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://saves/profiles.json"))
			if typeof(parsed) == TYPE_DICTIONARY and int(parsed.get("save_version", 0)) == 1:
				save_ok = true
		expect(save_ok and FileAccess.file_exists("user://saves/profiles.json.bak"), "v1.5.1 #12: save file has save_version == 1 and .bak backup")

	# v2.0.0: Custom Team Kit DNA, 5-pattern palette, and foul_committed signal
	if pm != null and eg != null:
		expect(pm.has_method("update_custom_kit") and eg.has_method("get_active_kit_palette"), "v2.0.0: Custom Kit Designer APIs exist")
		var orig_ck: Dictionary = pm.get("custom_kit").duplicate(true)
		pm.call("update_custom_kit", {"enabled": true, "primary": "#FF0055", "secondary": "#00FFAA", "pattern": "sash"})
		var pal_on: Dictionary = eg.call("get_active_kit_palette")
		expect(str(pal_on.get("pattern", "")) == "sash" and bool(pal_on.get("striped", false)), "v2.0.0: get_active_kit_palette() returns custom kit when enabled")
		pm.call("update_custom_kit", {"enabled": false})
		var pal_off: Dictionary = eg.call("get_active_kit_palette")
		expect(pal_off.has("primary") and pal_off.has("pattern"), "v2.0.0: get_active_kit_palette() falls back to equipped kit when disabled")
		pm.call("update_custom_kit", orig_ck)
	var eb: Node = root.get_node_or_null("EventBus")
	expect(eb != null and eb.has_signal("foul_committed"), "v2.0.0: EventBus.foul_committed signal exists")

	var scan = load("res://core/FaceScan.gd")
	expect(scan.cache_path("bad").is_empty(), "invalid face cache id ignored")
	expect(scan.load_face("") == null, "missing face falls back to stock head")
	expect(not root.get_node("NetworkManager").lobby_profile().appearance.has("face_id"), "face cache stays local")


func _check_radar_chart() -> void:
	var radar_script: Script = load("res://ui/RadarChart.gd")
	expect(radar_script != null, "RadarChart.gd loads cleanly")
	if radar_script != null:
		var chart: Control = radar_script.new()
		chart.call("set_stats", {"speed": 60, "shot": 70, "pass": 65, "dribble": 75, "stamina": 55, "tackling": 50}, 6.3)
		expect(true, "RadarChart.set_stats() executes without error")
		chart.free()


func _check_scenes_instantiate() -> void:
	var menu_ps: PackedScene = load("res://ui/MainMenu.tscn")
	expect(menu_ps != null, "MainMenu.tscn loads")
	if menu_ps != null:
		var m: Node = menu_ps.instantiate()
		root.add_child(m)
		expect(m != null, "MainMenu instantiates cleanly")
		m.queue_free()

	var lobby_ps: PackedScene = load("res://ui/OnlineLobby.tscn")
	expect(lobby_ps != null, "OnlineLobby.tscn loads")
	if lobby_ps != null:
		var l: Node = lobby_ps.instantiate()
		root.add_child(l)
		expect(l != null, "OnlineLobby instantiates cleanly")
		l.queue_free()


func _check_scale_and_rig(scene: Variant, ball: Variant) -> void:
	var model: Node3D = ball.get_node("Mesh/FifaBallModel")
	var bounds: AABB = model.transform * ball._compute_ball_aabb(model)
	expect(is_equal_approx(bounds.size[bounds.size.max_axis_index()], 0.22), "classic ball has 22 cm diameter")
	expect(absf(bounds.position.y + ball.global_position.y) < 0.01, "ball rests on pitch")
	var player: Variant = scene.human_player
	var original: Dictionary = player._last_dna.duplicate(true)
	var atlas := original.duplicate(true)
	atlas.custom_model_id = "res://assets/models/skins/atlas_fc.glb"
	player.apply_appearance(atlas)
	var rig: Skeleton3D = player._skeleton
	var animator: AnimationPlayer = player._anim_player
	expect(rig != null and rig.get_bone_count() >= 60, "Atlas skeleton imported")
	if rig != null and animator != null:
		for clip in ["Idle", "Walk", "Run", "Kick"]:
			var joint := rig.find_bone("Head" if clip == "Idle" else "thigh_r")
			if joint < 0 or not animator.has_animation(clip):
				expect(false, "Atlas missing joint or clip " + clip)
				continue
			animator.play(clip, 0.0)
			animator.seek(0, true)
			var initial := rig.get_bone_pose_rotation(joint)
			animator.seek(animator.current_animation_length * 0.33, true)
			expect(initial.angle_to(rig.get_bone_pose_rotation(joint)) > 0.01, "Atlas joint moves in " + clip)
	else:
		expect(false, "Atlas animation player available")
	player.apply_appearance(original)


func _check_kit(scene: Variant) -> void:
	var baker = load("res://core/KitBaker.gd")
	var pm: Variant = root.get_node("ProfileManager")
	var net: Variant = root.get_node("NetworkManager")
	var saved: Dictionary = pm.custom_kit.duplicate(true)
	for pattern in baker.PATTERNS:
		pm.custom_kit = baker.normalize({"enabled": true, "pattern": pattern, "crest": "shield", "collar": "polo", "sponsor": "apex"})
		var data: Dictionary = net.lobby_profile().kit
		expect(data.pattern == pattern and JSON.stringify(data).to_utf8_buffer().size() < 500, "compact kit " + pattern)
		baker.bake(scene, data)
	var old: Dictionary = net.slot_profiles
	net.slot_profiles = {1: net.lobby_profile(), 6: net.lobby_profile()}
	var kits: Array = baker.resolve_teams(net.team_kit(0, {}), net.team_kit(5, {}))
	expect(kits[0].pattern == "gradient" and not baker.clash(Color(kits[0].primary), Color(kits[1].primary)), "lobby kit and clash replacement")
	net.slot_profiles = old
	pm.custom_kit = saved
	_check_shared_materials(scene)


func _check_shared_materials(scene: Variant) -> void:
	var matched := 0
	for p in scene.all_players:
		var mats: Dictionary = scene.team_materials[p.team]
		for mesh in p.find_children("*", "MeshInstance3D", true, false):
			var shirt: Material = mats.gk_base if p.role == "GK" else mats.jersey
			if p.role != "GK" and p._is_striker():
				shirt = mats.get("atlas_jersey")
			if shirt != null and mesh.mesh != null and mesh.mesh.get_surface_count() > 0 and mesh.get_active_material(0) == shirt:
				matched += 1
				break
	expect(matched == scene.all_players.size(), "shared kit applied to %d/%d players" % [matched, scene.all_players.size()])


func _check_patch(scene: Variant, ball: Variant) -> void:
	for hz in [30, 60, 120]:
		ball.reset_to_center()
		ball.kick(Vector3.RIGHT * 2.0)
		for i in range(hz):
			ball._physics_process(1.0 / hz)
		expect(ball.velocity.is_zero_approx(), "rolling ball stops at %d Hz" % hz)
	ball.reset_to_center()
	var packet := {"kc": true, "mx": 0.6}
	expect(scene._dict_to_command(packet).kick_cross, "remote cross decoded")
	var next_cmd: Variant = scene._dict_to_command(packet)
	expect(not next_cmd.kick_cross and is_equal_approx(next_cmd.move_dir.x, 0.6), "consume cross once and retain movement")
	var touch: Variant = scene.touch_controls
	var original: Dictionary = touch.layout.duplicate(true)
	touch.apply_layout({"button_scale":1.35})
	for button in [touch.shoot_btn,touch.pass_btn,touch.cross_btn,touch.tackle_btn]:
		expect(is_equal_approx(button.scale.x,1.35) and root.get_visible_rect().encloses(button.get_global_rect()), "large %s stays onscreen" % button.name)
	touch.apply_layout(original)
	var finger := InputEventScreenTouch.new()
	finger.pressed = true
	finger.position = Vector2(80, 200)
	touch._input(finger)
	var drag := InputEventScreenDrag.new()
	drag.position = Vector2(190, 200)
	touch._input(drag)
	finger.index = 1
	finger.position = touch.shoot_btn.get_global_rect().get_center()
	touch._input(finger)
	expect(touch._shoot_charging and touch.build_player_command(null).sprint, "simultaneous sprint and shot")
	finger.pressed = false
	finger.canceled = true
	touch._input(finger)
	expect(not touch.build_player_command(null).kick_shoot, "cancel does not fire")
	touch.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	expect(touch.build_player_command(null).move_dir.is_zero_approx(), "focus loss clears joystick")
	touch._reset_joystick()
	finger.canceled = false
	finger.pressed = true
	finger.position = touch.cross_btn.get_global_rect().get_center()
	touch._input(finger)
	var cross_cmd: Variant = touch.build_player_command(null)
	expect(cross_cmd.kick_cross and not cross_cmd.tackle, "cross button emits cross only")
	var kicker: Variant = scene.human_player
	kicker.global_position = Vector3(0, 0, 2)
	kicker.rotation.y = 0
	kicker._facing_dir = Vector3.FORWARD
	ball.reset_to_center()
	ball.global_position.z = 1.08
	var before: Vector3 = ball.global_position
	kicker.apply_command(cross_cmd, 1.0 / 60)
	expect(ball.owner_player == null and ball.global_position == before and ball.velocity == Vector3.ZERO, "no proximity pickup or remote impulse")
	kicker.reset_for_kickoff()
	ball.global_position.z = 1.60
	kicker.apply_command(cross_cmd, 1.0 / 60)
	expect(ball.owner_player == kicker and ball.velocity.y == 0, "boot traps before cross backswing")
	for step in 5:
		kicker.apply_command(PlayerCommand.new(), 1.0 / 60)
	expect(ball.owner_player == null and ball.velocity.y > 3, "lofted cross releases ball")
	ball.reset_to_center()
	finger.pressed = false
	touch._input(finger)
	for brain in scene.ai_brains:
		var p: Variant = brain.player_ref
		var pos: Vector3 = p.global_position
		if p.role == "GK":
			var goal: float = brain.tactical_brain.get_own_goal_z()
			ball.global_position = Vector3(4, ball.BALL_RADIUS, goal * 0.7)
			p.global_position = Vector3(0, 0.5, goal - signf(goal) * 1.35)
			brain._smoothed_move_dir = Vector2.ZERO
			brain._decision_timer = 0.0
			for i in range(30):
				brain.compute_command(1.0 / 60)
			expect(brain._smoothed_move_dir.x > 0.7 and brain._smoothed_move_dir.x <= 0.781, "keeper tracking speed team %d" % p.team)
			ball.kick(Vector3(0, 0, -20), p)
			ball.global_position = p.global_position
			p.apply_command(brain.compute_command(0.016), 0.016)
			expect(ball.velocity.z == -20, "keeper cannot parry own clearance")
			ball.kick(Vector3(3.0,0,signf(goal)*23.0), scene.human_player)
			brain._decision_timer = 0.0
			brain.compute_command(1.0/60)
			var base_delay: float = root.get_node("GameManager").get_gk_reaction_delay()
			var close_delay := base_delay * (0.68 if root.get_node("GameManager").team_size==5 else 1.0)
			expect(is_equal_approx(brain._decision_timer,close_delay), "close shot reaction starts at strike team %d" % p.team)
			ball.global_position.z = goal-signf(goal)*14
			ball.kick(Vector3(0,0,signf(goal)*23.0), scene.human_player)
			brain.compute_command(1.0/60)
			expect(is_equal_approx(brain._decision_timer,base_delay), "full reaction delay on long shots team %d" % p.team)
			ball.reset_to_center()
		else:
			p.global_position = Vector3(0, 0.5, 7)
			brain.tactical_brain.presser_player = p
			p.current_stamina = 10
			brain._make_decision()
			expect(not brain._want_sprint, "tired presser conserves stamina")
			p.current_stamina = 100
			brain.tactical_brain.presser_player = null
		p.global_position = pos
		brain._decision_timer = 0.0
		brain._commit_timer = 0.0


func _finish() -> void:
	print("")
	if failures.is_empty():
		print("[solokick] PASS %d checks" % checks)
	else:
		print("[solokick] FAIL %d/%d checks failed: %s" % [failures.size(), checks, ", ".join(failures)])
	quit(0 if failures.is_empty() else 1)


func _check_team_shape(game: Variant) -> void:
	var team: Variant = game.red_tactics
	var other: Variant = game.blue_tactics
	var match_ball: Variant = game.ball
	match_ball.position = Vector3(0,0.13,0)
	match_ball.velocity = Vector3.ZERO
	match_ball.owner_player = game.red_players[2]
	team._update_presser()
	other._update_presser()
	expect(team.support != null and team.support.role == "MID" and team.runner != null and team.runner.role == "FWD", "distinct short outlet and forward run")
	expect(other.cover != null and other.cover != other.presser_player and other.cover.role != "GK", "second defender covers press")
	var left: Vector3 = team.get_formation_anchor(game.red_players[1])
	var right: Vector3 = team.get_formation_anchor(game.red_players[4])
	expect(left.x * right.x < 0 and left.x * team.get_attack_dir_z() > 0, "fullbacks hold opposite team-relative lanes")
	var centre: Vector3 = team.get_formation_anchor(game.red_players[3])
	var striker: Vector3 = team.get_formation_anchor(game.red_players[10])
	expect((striker.z-centre.z)*team.get_attack_dir_z() > 8, "striker stays above defensive line")
	var gm: Variant = root.get_node("GameManager")
	gm.team_mentality = 0
	match_ball.position.z = 14.0 * other.get_attack_dir_z()
	other._update_presser()
	expect(other.presser_player == null, "low block waits behind pressing line")
	gm.team_mentality = 2
	other._update_presser()
	expect(other.presser_player != null, "high press closes down carrier")
	gm.team_mentality = 1
	match_ball.release()


func _check_combinations(game: Variant) -> void:
	var side: Variant = game.red_tactics
	var ball: Variant = game.ball
	var red: Array = game.red_players
	var blue: Array = game.blue_players
	var saved := {}
	for p in red + blue:
		saved[p] = [p.position,p.velocity]
		p.velocity = Vector3.ZERO
	var initial := [ball.position,ball.owner_player,ball.last_kicker,ball.intended_receiver]
	var a: Variant = red[2]
	var b: Variant = red[3]
	var c: Variant = red[4]
	side.teammates = [a,b]
	side.opponents = [blue[1]]
	a.position = Vector3(-4,0,0)
	b.position = Vector3(0,0,2)
	blue[1].position = Vector3(-4,0,3)
	ball.position = a.position
	ball.owner_player = null
	ball.last_kicker = a
	ball.intended_receiver = b
	side._track_pass(0.016)
	expect(side.get_formation_anchor(a).z > b.position.z, "2v1 passer runs beyond wall")
	ball.owner_player = b
	ball.intended_receiver = null
	ball.position = b.position
	a.position = Vector3(-4,0,6)
	side._track_pass(0.016)
	expect(side.get_best_pass_target(b) == a and side.combination_score(b,a)>0, "2v1 wall returns through clear lane")
	blue[1].position = Vector3(-2,0,4)
	expect(side.get_best_pass_target(b) == null, "blocked return lane rejected")
	side._on_kickoff_reset()
	side.teammates = [a,b,c]
	side.opponents = [blue[1],blue[2]]
	blue[2].position = Vector3(1,0,-3)
	a.position = Vector3(-4,0,0)
	c.position = Vector3(4,0,3)
	ball.owner_player = null
	ball.intended_receiver = b
	side._track_pass(0.016)
	expect(side.third == c and side.get_formation_anchor(c).x > 0 and side.get_formation_anchor(c).z > 6, "3v2 third runner opens opposite channel")
	ball.owner_player = b
	ball.intended_receiver = null
	a.position = Vector3(-4,0,6)
	c.position = Vector3(4,0,6)
	expect(side.get_best_pass_target(b) == c, "3v2 blocked wall releases third player")
	ball.owner_player = blue[1]
	side._track_pass(0.016)
	expect(side.runs.is_empty(), "interception cancels both runs")
	side.teammates = [a,b]
	a.position = Vector3(7,0,side.get_opp_goal_z()-2)
	b.position = a.position + Vector3(-7,0,-3)
	expect(side.get_best_pass_target(a)==b and side.combination_score(a,b)==10, "cutback finds central finisher")
	a.position = Vector3(8,0,0)
	b.position = Vector3(-6,0,1)
	blue[1].position = Vector3(8,0,2)
	expect(side.get_best_pass_target(a)==b and side.combination_score(a,b)==6, "pressure triggers weak-side switch")
	side.teammates = red
	side.opponents = blue
	var goal := Vector3(0,0,side.get_own_goal_z())
	for p in blue:
		p.position = Vector3.ZERO
	blue[1].position = goal + Vector3(7,0,6)
	blue[2].position = goal + Vector3(-4,0,5)
	side.presser_player = red[1]
	side.cover = null
	a.position = goal + Vector3(-5,0,4)
	b.position = goal + Vector3(5,0,4)
	side._assign_marker(blue[1].position)
	expect(side.marker == a and side.get_formation_anchor(a).z < blue[2].position.z, "marker stays goal-side")
	blue[2].position.x = 4
	side._assign_marker(blue[1].position)
	expect(side.marker == b, "crossing runner handed to nearer midfielder")
	for p in saved:
		p.position = saved[p][0]
		p.velocity = saved[p][1]
	ball.position = initial[0]
	ball.owner_player = initial[1]
	ball.last_kicker = initial[2]
	ball.intended_receiver = initial[3]
	side._on_kickoff_reset()


func _check_small_sided(game: Variant) -> void:
	_check_combinations(game)
	var side: Variant = game.red_tactics
	var ball: Variant = game.ball
	var original: Vector3 = ball.position
	var previous: Variant = ball.owner_player
	ball.position = Vector3(3,0.13,0)
	ball.owner_player = game.red_players[1]
	side._update_presser()
	var first: Vector3 = side.get_formation_anchor(game.red_players[2])
	var second: Vector3 = side.get_formation_anchor(game.red_players[3])
	var striker: Vector3 = side.get_formation_anchor(game.red_players[4])
	expect(first.z * second.z < 0, "one midfielder supports and the other runs ahead")
	expect(striker.z > 7.0 and absf(striker.x)<5.5, "five-a-side runner targets inside channel")
	ball.owner_player = game.blue_players[2]
	side._update_presser()
	expect(side.presser_player != side.cover and side.cover != null, "five-a-side cover stays separate")
	ball.owner_player = null
	ball.intended_receiver = game.red_players[2]
	ball.position = game.red_players[2].position
	side._update_presser()
	expect(side.presser_player == game.red_players[2], "intended receiver meets a loose pass")
	ball.intended_receiver = null
	ball.position = original
	ball.owner_player = previous
	side._on_kickoff_reset()
