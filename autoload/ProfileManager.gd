extends Node

const SAVE_DIR: String = "user://saves"
const SAVE_PATH: String = "user://saves/profiles.json"
const SAVE_TMP_PATH: String = "user://saves/profiles.json.tmp"
const SAVE_BAK_PATH: String = "user://saves/profiles.json.bak"
const SAVE_VERSION: int = 1
const MAX_SLOTS: int = 5
const STAT_KEYS: Array[String] = ["speed", "shot", "pass", "dribble", "stamina", "tackling"]
const STARTING_CREDITS: int = 200

var slots: Array = [null, null, null, null, null]
var active_slot_id: int = 0
var wallet_credits: int = STARTING_CREDITS
var league: Dictionary = {}
var stadium: Dictionary = {}
var inventory: Dictionary = {}
var quests: Dictionary = {}
var settings: Dictionary = {}
var career: Dictionary = {}
var custom_kit: Dictionary = {}
var saved_replays: Array = []


func _ready() -> void:
	league = _default_league()
	stadium = _default_stadium()
	inventory = _default_inventory()
	quests = _default_quests()
	settings = _default_settings()
	career = _default_career()
	custom_kit = _default_custom_kit()
	load_profiles()
	call_deferred("_apply_settings")


const KitBaker = preload("res://core/KitBaker.gd")

func _default_custom_kit() -> Dictionary:
	return KitBaker.normalize({})


func _normalize_custom_kit(raw: Variant) -> Dictionary:
	return KitBaker.normalize(raw)


func match_kit() -> Dictionary:
	if custom_kit.enabled:
		return KitBaker.normalize(custom_kit)
	var palette := EconomyGateway.get_active_kit_palette()
	var data := {"pattern": palette.pattern}
	for key in ["primary", "secondary", "shorts", "socks"]:
		data[key] = "#" + palette[key].to_html(false)
	data.trim = data.secondary
	return KitBaker.normalize(data)


func update_custom_kit(patch: Dictionary) -> void:
	var merged: Dictionary = _normalize_custom_kit(custom_kit)
	for k in patch.keys():
		merged[k] = patch[k]
	custom_kit = _normalize_custom_kit(merged)
	save_profiles()


const LeagueSim=preload("res://core/OfflineLeague.gd")

func sign_reserve(id:int) -> bool:
	if id<0 or id>=LeagueSim.SCOUTS.size():
		return false
	var roster:Dictionary=career.get("signings",{})
	var fee:int=LeagueSim.SCOUTS[id][4]
	if roster.has(str(id)) or wallet_credits<fee:
		return false
	wallet_credits-=fee
	roster[str(id)]=0
	career["signings"]=roster
	save_profiles()
	return true

func league_table() -> Array:
	return LeagueSim.standings(league.get("rounds",[]),RIVALS)

const RIVALS := ["Northbank","Harbor City","Iron Vale","Cedar United","Solar Athletic"]
const STYLES := [0,1,-1,0,1]

func rival_index() -> int:
	return posmod(int(league.get("matchday",1))-1,RIVALS.size())

func rival_name() -> String:
	return RIVALS[rival_index()]

func record_drill(key: String,value: int) -> void:
	if career.is_empty():
		career = _default_career()
	var best: Dictionary = career.get("drills",{})
	var old := int(best.get(key,value))
	best[key] = mini(old,value) if key=="gates" else maxi(old,value)
	career["drills"] = best
	save_profiles()


func _default_career() -> Dictionary:
	return {
		"signings": {}, "rivals": {}, "seasons": [], "drills": {}, "recent": [],
		"total_matches": 0,
		"total_wins": 0,
		"total_goals": 0,
		"league_titles": 0,
		"best_rating": 6.0,
		"hat_tricks": 0,
	}


func _normalize_career(raw: Variant) -> Dictionary:
	var base: Dictionary = _default_career()
	if typeof(raw) != TYPE_DICTIONARY:
		return base
	var d: Dictionary = raw
	if d.get("signings") is Dictionary:
		for id in LeagueSim.SCOUTS.size():
			var games:Variant=d.signings.get(str(id))
			if typeof(games) in [TYPE_INT,TYPE_FLOAT]:
				base.signings[str(id)]=maxi(0,int(games))
	for key in ["rivals","drills"]:
		if d.get(key) is Dictionary:
			base[key] = d[key].duplicate(true)
	if d.get("recent") is Array:
		base["recent"] = d.recent.filter(func(item): return item is Dictionary).slice(-20)
	if d.get("seasons") is Array:
		base.seasons = d.seasons.filter(func(s): return s is Dictionary).slice(-10)
	base["total_matches"] = maxi(0, int(d.get("total_matches", 0)))
	base["total_wins"] = maxi(0, int(d.get("total_wins", 0)))
	base["total_goals"] = maxi(0, int(d.get("total_goals", 0)))
	base["league_titles"] = maxi(0, int(d.get("league_titles", 0)))
	base["best_rating"] = clampf(float(d.get("best_rating", 6.0)), 1.0, 10.0)
	base["hat_tricks"] = maxi(0, int(d.get("hat_tricks", 0)))
	return base


func record_career_match(won: bool, goals: int, rating: float, won_league: bool) -> void:
	if career.is_empty():
		career = _default_career()
	career["total_matches"] = int(career.get("total_matches", 0)) + 1
	if won:
		career["total_wins"] = int(career.get("total_wins", 0)) + 1
	var g: int = maxi(0, goals)
	career["total_goals"] = int(career.get("total_goals", 0)) + g
	if g >= 3:
		career["hat_tricks"] = int(career.get("hat_tricks", 0)) + 1
	if won_league:
		career["league_titles"] = int(career.get("league_titles", 0)) + 1
	career["best_rating"] = maxf(float(career.get("best_rating", 6.0)), clampf(rating, 1.0, 10.0))
	save_profiles()


func get_club_division() -> Dictionary:
	var wins: int = int(career.get("total_wins", 0))
	var titles: int = int(career.get("league_titles", 0))
	var score: int = wins + titles * 5
	if score >= 25:
		return {"name": "LEGEND", "color": Color(1.0, 0.35, 0.85), "score": score}
	elif score >= 15:
		return {"name": "PLATINUM", "color": Color(0.3, 0.95, 1.0), "score": score}
	elif score >= 8:
		return {"name": "GOLD", "color": Color(1.0, 0.82, 0.18), "score": score}
	elif score >= 3:
		return {"name": "SILVER", "color": Color(0.8, 0.85, 0.92), "score": score}
	return {"name": "BRONZE", "color": Color(0.85, 0.55, 0.32), "score": score}


func _default_settings() -> Dictionary:
	return {
		"sfx_enabled": true,
		"haptics_enabled": true,
		"graphics_mode": 0,
		"default_camera": 0,
		"game_speed": 85,
		"pace_revision": 1,
		"touch_layout": {
			"button_scale": 1.0,
			"joystick_sensitivity": 1.0,
			"offsets": {},
		},
	}


func _normalize_settings(raw: Variant) -> Dictionary:
	var base: Dictionary = _default_settings()
	if typeof(raw) != TYPE_DICTIONARY:
		return base
	var d: Dictionary = raw
	base["sfx_enabled"] = bool(d.get("sfx_enabled", true))
	base["haptics_enabled"] = bool(d.get("haptics_enabled", true))
	var legacy := 2 if bool(d.get("performance_mode", false)) else 0
	base["graphics_mode"] = clampi(int(d.get("graphics_mode",legacy)),0,4)
	base["game_speed"] = clampi(roundi(float(d.get("game_speed",85))/5.0)*5,70,110)
	base["default_camera"] = clampi(int(d.get("default_camera", 0)), 0, 3)
	var tl_raw: Variant = d.get("touch_layout", {})
	var tl: Dictionary = {"button_scale": 1.0, "joystick_sensitivity": 1.0, "offsets": {}}
	if typeof(tl_raw) == TYPE_DICTIONARY:
		var tld: Dictionary = tl_raw
		tl["button_scale"] = clampf(float(tld.get("button_scale", 1.0)), 0.75, 1.35)
		tl["joystick_sensitivity"] = clampf(float(tld.get("joystick_sensitivity", 1.0)), 0.7, 1.5)
		tl["fixed"] = bool(tld.get("fixed",false))
		tl["opacity"] = clampf(float(tld.get("opacity",1.0)),0.3,1.0)
		var off_raw: Variant = tld.get("offsets", {})
		tl["offsets"] = off_raw.duplicate(true) if typeof(off_raw) == TYPE_DICTIONARY else {}
	base["touch_layout"] = tl
	if d.get("team_sheets") is Dictionary:
		base["team_sheets"] = d.team_sheets.duplicate(true)
	return base


func team_sheet(format: int) -> Dictionary:
	var raw: Variant = settings.get("team_sheets",{}).get(str(format),{})
	var result := {}
	if raw is Dictionary:
		for key in raw:
			if raw[key] is float or raw[key] is int:
				result[key] = clampi(int(raw[key]),0,2 if key=="free" else 3)
	return result


func _apply_settings() -> void:
	if AudioManager != null:
		AudioManager.set_sfx_enabled(bool(settings.get("sfx_enabled", true)))
	if GameManager != null:
		GameManager.apply_graphics(int(settings.get("graphics_mode",0)))
		GameManager.selected_camera_mode = clampi(int(settings.get("default_camera", 0)), 0, 3)


func cycle_game_speed() -> void:
	var value := int(settings.get("game_speed",85))
	update_settings({"game_speed":70 if value>=110 else value+5})

func update_settings(patch: Dictionary) -> void:
	var merged: Dictionary = _normalize_settings(settings)
	for k in patch.keys():
		merged[k] = patch[k]
	if patch.has("performance_mode") and not patch.has("graphics_mode"):
		merged["graphics_mode"] = 2 if patch.performance_mode else 4
	settings = _normalize_settings(merged)
	save_profiles()
	_apply_settings()


func save_goal_replay(replay_dict: Dictionary) -> void:
	saved_replays.append(replay_dict.duplicate(true))
	if saved_replays.size() > 10:
		saved_replays.pop_front()
	save_profiles()


func _default_quests() -> Dictionary:
	return {
		"matches_played": 0,
		"goals_scored": 0,
		"wins": 0,
		"streak_matches": 0,
		"claimed": [],
	}


func _normalize_quests(raw: Variant) -> Dictionary:
	var base: Dictionary = _default_quests()
	if typeof(raw) != TYPE_DICTIONARY:
		return base
	var d: Dictionary = raw
	base["matches_played"] = maxi(0, int(d.get("matches_played", 0)))
	base["goals_scored"] = maxi(0, int(d.get("goals_scored", 0)))
	base["wins"] = maxi(0, int(d.get("wins", 0)))
	base["streak_matches"] = clampi(int(d.get("streak_matches", 0)), 0, 3)
	var claimed_raw: Variant = d.get("claimed", [])
	var claimed: Array = []
	if typeof(claimed_raw) == TYPE_ARRAY:
		for item in claimed_raw:
			var s: String = str(item)
			if s not in claimed:
				claimed.append(s)
	base["claimed"] = claimed
	return base


func _default_stadium() -> Dictionary:
	return {
		"turf_level": 1,
		"stands_level": 1,
		"lights_level": 1,
		"training_level": 1,
	}


func _normalize_stadium(raw: Variant) -> Dictionary:
	var base: Dictionary = _default_stadium()
	if typeof(raw) != TYPE_DICTIONARY:
		return base
	var d: Dictionary = raw
	for k in base.keys():
		base[k] = clampi(int(d.get(k, 1)), 1, 5)
	return base


const Celebrations = preload("res://entities/player/CelebrationMotion.gd")


func equip_celebration(style: String) -> bool:
	if not Celebrations.PRICES.has(style):
		return false
	var owned: Array = inventory.get("owned_celebrations", ["SiuJump"])
	if style not in owned:
		var price := int(Celebrations.PRICES[style])
		if wallet_credits < price:
			return false
		wallet_credits -= price
		owned.append(style)
	inventory.owned_celebrations = owned
	inventory.celebration = style
	save_profiles()
	return true


func _default_inventory() -> Dictionary:
	return {
		"owned_celebrations": ["SiuJump"],
		"celebration": "SiuJump",
		"owned_balls": ["classic"],
		"equipped_ball": "classic",
		"owned_kits": ["blue_classic"],
		"equipped_kit": "blue_classic",
		"owned_skins": ["human_pro", "striker_001"],
		"equipped_skin": "striker_001",
	}


func _normalize_inventory(raw: Variant) -> Dictionary:
	var base: Dictionary = _default_inventory()
	if typeof(raw) != TYPE_DICTIONARY:
		return base
	var d: Dictionary = raw
	var dances: Variant = d.get("owned_celebrations", [])
	if dances is Array:
		for style in Celebrations.PRICES:
			if style in dances and style not in base.owned_celebrations:
				base.owned_celebrations.append(style)
	if d.get("celebration") in base.owned_celebrations:
		base.celebration = d.celebration
	var balls_raw: Variant = d.get("owned_balls", ["classic"])
	var balls: Array = []
	if typeof(balls_raw) == TYPE_ARRAY:
		for item in balls_raw:
			var s: String = str(item)
			if s not in balls:
				balls.append(s)
	if "classic" not in balls:
		balls.insert(0, "classic")
	base["owned_balls"] = balls
	var eq_ball: String = str(d.get("equipped_ball", "classic"))
	base["equipped_ball"] = eq_ball if eq_ball in balls else "classic"

	var kits_raw: Variant = d.get("owned_kits", ["blue_classic"])
	var kits: Array = []
	if typeof(kits_raw) == TYPE_ARRAY:
		for item in kits_raw:
			var s: String = str(item)
			if s not in kits:
				kits.append(s)
	if "blue_classic" not in kits:
		kits.insert(0, "blue_classic")
	base["owned_kits"] = kits
	var eq_kit: String = str(d.get("equipped_kit", "blue_classic"))
	base["equipped_kit"] = eq_kit if eq_kit in kits else "blue_classic"

	var skins_raw: Variant = d.get("owned_skins", ["human_pro"])
	var skins: Array = []
	if typeof(skins_raw) == TYPE_ARRAY:
		for item in skins_raw:
			var s: String = str(item)
			if s not in skins:
				skins.append(s)
	if "human_pro" not in skins:
		skins.insert(0, "human_pro")
	if "striker_001" not in skins:
		skins.append("striker_001")
	base["owned_skins"] = skins
	var eq_skin: String = str(d.get("equipped_skin", "human_pro"))
	base["equipped_skin"] = eq_skin if eq_skin in skins else "human_pro"
	return base


func _default_league() -> Dictionary:
	return {
		"season": 1,
		"matchday": 1,
		"total_matchdays": 5,
		"rounds": [],
		"points": 0,
		"wins": 0,
		"draws": 0,
		"losses": 0,
		"goals_for": 0,
		"goals_against": 0,
	}


func _normalize_league(raw: Variant) -> Dictionary:
	var base: Dictionary = _default_league()
	if typeof(raw) != TYPE_DICTIONARY:
		return base
	var d: Dictionary = raw
	base["season"] = maxi(1, int(d.get("season", 1)))
	base["matchday"] = maxi(1, int(d.get("matchday", 1)))
	base["total_matchdays"] = maxi(1, int(d.get("total_matchdays", 5)))
	base["points"] = maxi(0, int(d.get("points", 0)))
	base["wins"] = maxi(0, int(d.get("wins", 0)))
	base["draws"] = maxi(0, int(d.get("draws", 0)))
	base["losses"] = maxi(0, int(d.get("losses", 0)))
	base["goals_for"] = maxi(0, int(d.get("goals_for", 0)))
	base["goals_against"] = maxi(0, int(d.get("goals_against", 0)))
	if LeagueSim.valid_rounds(d.get("rounds"),base.matchday,RIVALS):
		base.rounds=d.rounds.duplicate(true)
	return base


func _default_appearance() -> Dictionary:
	return {
		"height_scale": 1.0,
		"build_scale": 1.0,
		"skin_tone": "#E0AC69",
		"hair_style": "short_fade",
		"hair_color": "#1E1E1E",
		"beard_style": "none",
		"boot_color": "#FF3B30",
		"custom_model_id": "",
	}


func _normalize_appearance(raw: Variant) -> Dictionary:
	var base: Dictionary = _default_appearance()
	if typeof(raw) != TYPE_DICTIONARY:
		return base
	var d: Dictionary = raw
	base["height_scale"] = clampf(float(d.get("height_scale", 1.0)), 0.85, 1.15)
	base["build_scale"] = clampf(float(d.get("build_scale", 1.0)), 0.88, 1.15)
	base["skin_tone"] = str(d.get("skin_tone", "#E0AC69"))
	base["hair_style"] = str(d.get("hair_style", "short_fade"))
	base["hair_color"] = str(d.get("hair_color", "#1E1E1E"))
	base["beard_style"] = str(d.get("beard_style", "none"))
	base["boot_color"] = str(d.get("boot_color", "#FF3B30"))
	base["custom_model_id"] = str(d.get("custom_model_id", ""))
	if d.has("studio"):
		base["studio"] = preload("res://core/PlayerStudio.gd").normalize(d.studio)
	if not str(d.get("face_id","")).is_empty():
		base["face_fit"] = preload("res://core/FaceScan.gd").fit(d.get("face_fit"))
		if d.has("pre_scan_studio"):
			base["pre_scan_studio"] = preload("res://core/PlayerStudio.gd").normalize(d.pre_scan_studio)
		if base.custom_model_id == "" and not d.has("face_fit"):
			base.custom_model_id = preload("res://core/PlayerStudio.gd").MODEL
	for field in ["face_id", "pre_scan_tone", "pre_scan_model"]:
		if not str(d.get(field, "")).is_empty():
			base[field] = str(d[field])
	return base


func _make_profile_dict(id: int, p_name: String, role: String, jersey: int, credits: int = STARTING_CREDITS) -> Dictionary:
	var clean_name: String = p_name.strip_edges()
	if clean_name.is_empty():
		clean_name = "Player %d" % (id + 1)
	var clean_role: String = role.to_upper()
	if clean_role not in ["GK", "DEF", "MID", "FWD"]:
		clean_role = "FWD"
	return {
		"slot_id": id,
		"name": clean_name,
		"role": clean_role,
		"jersey_number": clampi(jersey, 1, 99),
		"credits": credits,
		"xp": 0,
		"growth_spent": 0,
		"level": 1,
		"matches_played": 0,
		"goals_scored": 0,
		"attributes": {
			"speed": 50,
			"shot": 50,
			"pass": 50,
			"dribble": 50,
			"stamina": 50,
			"tackling": 50,
		},
		"appearance": _default_appearance(),
	}


func _normalize_profile(raw: Variant, fallback_id: int) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return null
	var d: Dictionary = raw
	var raw_attrs: Dictionary = d.get("attributes", {}) if typeof(d.get("attributes", {})) == TYPE_DICTIONARY else {}
	var attrs: Dictionary = {}
	for k in STAT_KEYS:
		attrs[k] = clampi(int(raw_attrs.get(k, 50)), 1, 99)
	var xp_val: int = maxi(0, int(d.get("xp", 0)))
	return {
		"slot_id": int(d.get("slot_id", fallback_id)),
		"name": str(d.get("name", "Player %d" % (fallback_id + 1))),
		"role": str(d.get("role", "FWD")).to_upper(),
		"jersey_number": clampi(int(d.get("jersey_number", 10)), 1, 99),
		"credits": maxi(0, int(d.get("credits", STARTING_CREDITS))),
		"xp": xp_val,
		"growth_spent": clampi(int(d.get("growth_spent",0)),0,int(xp_val/200)),
		"level": 1 + int(xp_val / 200),
		"matches_played": maxi(0, int(d.get("matches_played", 0))),
		"goals_scored": maxi(0, int(d.get("goals_scored", 0))),
		"attributes": attrs,
		"appearance": _normalize_appearance(d.get("appearance", null)),
	}


func get_credits() -> int:
	return wallet_credits


func add_credits(amount: int) -> void:
	if amount <= 0:
		return
	wallet_credits += amount
	save_profiles()


func spend_credits(amount: int) -> bool:
	if amount < 0 or wallet_credits < amount:
		return false
	wallet_credits -= amount
	save_profiles()
	return true


func _read_json_dict(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return null
	return parsed


func load_profiles() -> void:
	saved_replays = []
	slots = [null, null, null, null, null]
	active_slot_id = 0
	wallet_credits = STARTING_CREDITS
	league = _default_league()
	stadium = _default_stadium()
	inventory = _default_inventory()
	quests = _default_quests()
	settings = _default_settings()
	career = _default_career()
	custom_kit = _default_custom_kit()

	var loaded_corrupt: bool = false
	var data: Variant = null
	if FileAccess.file_exists(SAVE_PATH):
		data = _read_json_dict(SAVE_PATH)
		if data == null:
			loaded_corrupt = true
			push_warning("[ProfileManager] Corrupt profiles.json detected; attempting restore from .bak")
			data = _read_json_dict(SAVE_BAK_PATH)

	if typeof(data) == TYPE_DICTIONARY:
		var d: Dictionary = data
		var raw_slots: Variant = d.get("slots", [])
		if typeof(raw_slots) == TYPE_ARRAY:
			for i in range(mini(MAX_SLOTS, raw_slots.size())):
				slots[i] = _normalize_profile(raw_slots[i], i)
		active_slot_id = clampi(int(d.get("active_slot_id", 0)), 0, MAX_SLOTS - 1)
		if d.has("wallet_credits"):
			wallet_credits = maxi(0, int(d.get("wallet_credits", STARTING_CREDITS)))
		else:
			# Migrate legacy save: use active slot's credits once (do NOT sum/duplicate)
			var active_raw: Variant = slots[active_slot_id] if slots[active_slot_id] != null else slots[_first_filled_slot()]
			wallet_credits = maxi(0, int(active_raw.get("credits", STARTING_CREDITS))) if typeof(active_raw) == TYPE_DICTIONARY else STARTING_CREDITS
		league = _normalize_league(d.get("league", null))
		stadium = _normalize_stadium(d.get("stadium", null))
		inventory = _normalize_inventory(d.get("inventory", null))
		quests = _normalize_quests(d.get("quests", null))
		var stored_settings:Variant=d.get("settings",null)
		settings = _normalize_settings(stored_settings)
		# Only migrate the old default. Explicit slower/faster presets survive.
		if stored_settings is Dictionary and not stored_settings.has("pace_revision") and settings.game_speed==95:
			settings.game_speed=85
		career = _normalize_career(d.get("career", null))
		custom_kit = _normalize_custom_kit(d.get("custom_kit", null))
		var raw_replays: Variant = d.get("saved_replays", [])
		if typeof(raw_replays) == TYPE_ARRAY:
			saved_replays = raw_replays.duplicate(true)

	if _count_filled_slots() == 0:
		slots[0] = _make_profile_dict(0, "Striker", "FWD", 10, STARTING_CREDITS)
		active_slot_id = 0
		if not loaded_corrupt:
			save_profiles()
	elif slots[active_slot_id] == null:
		active_slot_id = _first_filled_slot()


func save_profiles() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var payload := {
		"save_version": SAVE_VERSION,
		"wallet_credits": wallet_credits,
		"active_slot_id": active_slot_id,
		"slots": slots,
		"league": league,
		"stadium": stadium,
		"inventory": inventory,
		"quests": quests,
		"settings": settings,
		"career": career,
		"custom_kit": custom_kit,
		"saved_replays": saved_replays,
	}
	var tmp_file := FileAccess.open(SAVE_TMP_PATH, FileAccess.WRITE)
	if tmp_file == null:
		return
	tmp_file.store_string(JSON.stringify(payload, "\t"))
	tmp_file.close()

	var abs_save: String = ProjectSettings.globalize_path(SAVE_PATH)
	var abs_tmp: String = ProjectSettings.globalize_path(SAVE_TMP_PATH)
	var abs_bak: String = ProjectSettings.globalize_path(SAVE_BAK_PATH)
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(abs_save, abs_bak)
	var rename_err: Error = DirAccess.rename_absolute(abs_tmp, abs_save)
	if rename_err != OK:
		DirAccess.copy_absolute(abs_tmp, abs_save)
		DirAccess.remove_absolute(abs_tmp)


func _count_filled_slots() -> int:
	var count: int = 0
	for s in slots:
		if s != null:
			count += 1
	return count


func _first_filled_slot() -> int:
	for i in range(MAX_SLOTS):
		if slots[i] != null:
			return i
	return 0


func get_slot(id: int) -> Variant:
	if id < 0 or id >= MAX_SLOTS:
		return null
	return slots[id]


func get_active_profile() -> Dictionary:
	if active_slot_id >= 0 and active_slot_id < MAX_SLOTS and slots[active_slot_id] != null:
		return slots[active_slot_id]
	var first_idx: int = _first_filled_slot()
	if slots[first_idx] == null:
		slots[0] = _make_profile_dict(0, "Striker", "FWD", 10, STARTING_CREDITS)
		active_slot_id = 0
		save_profiles()
		return slots[0]
	active_slot_id = first_idx
	return slots[active_slot_id]


func set_active_slot(id: int) -> bool:
	if id < 0 or id >= MAX_SLOTS or slots[id] == null:
		return false
	active_slot_id = id
	save_profiles()
	return true


func create_slot(id: int, p_name: String, role: String, jersey: int) -> Dictionary:
	var target_id: int = clampi(id, 0, MAX_SLOTS - 1)
	var profile: Dictionary = _make_profile_dict(target_id, p_name, role, jersey, STARTING_CREDITS)
	slots[target_id] = profile
	active_slot_id = target_id
	save_profiles()
	return profile


func delete_slot(id: int) -> void:
	if id < 0 or id >= MAX_SLOTS or slots[id] == null:
		return
	if _count_filled_slots() <= 1:
		return
	preload("res://core/FaceScan.gd").remove(str(slots[id].get("appearance", {}).get("face_id", "")))
	slots[id] = null
	if active_slot_id == id:
		active_slot_id = _first_filled_slot()
	save_profiles()


func get_upgrade_cost(stat_key: String) -> int:
	var profile: Dictionary = get_active_profile()
	var attrs: Dictionary = profile.get("attributes", {})
	var val: int = int(attrs.get(stat_key, 50))
	return 50 + maxi(0, (val - 50)) * 8


func growth_points() -> int:
	var profile:=get_active_profile()
	return maxi(0,int(profile.level)-1-int(profile.get("growth_spent",0)))

const MAX_GROWTH_CREDIT:=50

func fully_trained() -> bool:
	var p:=get_active_profile()
	for key in STAT_KEYS:
		if p.attributes[key]<99:
			return false
	return true

func redeem_growth() -> bool:
	if not fully_trained() or growth_points()<1:
		return false
	var p:=get_active_profile()
	p["growth_spent"]=int(p.get("growth_spent",0))+1
	wallet_credits+=MAX_GROWTH_CREDIT
	save_profiles()
	return true

func spend_growth(key:String) -> bool:
	var profile:=get_active_profile()
	if key not in STAT_KEYS or growth_points()<1 or int(profile.attributes[key])>=99:
		return false
	profile.attributes[key]+=1
	profile["growth_spent"]=int(profile.get("growth_spent",0))+1
	save_profiles()
	return true

func upgrade_stat(stat_key: String) -> bool:
	if stat_key not in STAT_KEYS:
		return false
	var profile: Dictionary = get_active_profile()
	var attrs: Dictionary = profile["attributes"]
	var current_val: int = int(attrs.get(stat_key, 50))
	if current_val >= 99:
		return false
	var cost: int = get_upgrade_cost(stat_key)
	if wallet_credits < cost:
		return false
	wallet_credits -= cost
	attrs[stat_key] = mini(99, current_val + 2)
	save_profiles()
	return true


# Keep two-minute halves at the original rate. Long games pay for time
# with diminishing returns; actual goals and career totals are never scaled.
const BASE_WIN_CREDITS := 150

func match_factor(seconds: float) -> float:
	var ratio := clampf(seconds,30,2700)/120.0
	return ratio if ratio <= 1.0 else minf(3.0,sqrt(ratio))

func award_match_rewards(won: bool, draw: bool, human_goals: int, seconds := 120.0) -> Dictionary:
	var profile: Dictionary = get_active_profile()
	var goals: int = maxi(0, human_goals)
	var base_credits: int = BASE_WIN_CREDITS if won else (80 if draw else 40)
	var factor := match_factor(seconds)
	var credits_earned := roundi(base_credits * factor + goals * 30 * minf(factor,1.0))
	var xp_earned: int = int(credits_earned / 2)

	wallet_credits += credits_earned
	profile["xp"] = int(profile.get("xp", 0)) + xp_earned
	profile["level"] = 1 + int(int(profile["xp"]) / 200)
	profile["matches_played"] = int(profile.get("matches_played", 0)) + 1
	profile["goals_scored"] = int(profile.get("goals_scored", 0)) + goals
	save_profiles()

	return {
		"credits_earned": credits_earned,
		"xp_earned": xp_earned,
		"total_credits": wallet_credits,
		"level": int(profile["level"]),
	}


func update_active_appearance(appearance_dict: Dictionary) -> void:
	var profile: Dictionary = get_active_profile()
	var merged: Dictionary = _normalize_appearance(profile.get("appearance", null))
	for k in appearance_dict.keys():
		merged[k] = appearance_dict[k]
	profile["appearance"] = _normalize_appearance(merged)
	save_profiles()


func record_league_match(gf: int, ga: int, pens_for := 0, pens_against := 0, stats: Dictionary = {}) -> Dictionary:
	if league.is_empty():
		league = _default_league()

	var goals_for: int = maxi(0, gf)
	var goals_against: int = maxi(0, ga)
	league["goals_for"] = int(league.get("goals_for", 0)) + goals_for
	league["goals_against"] = int(league.get("goals_against", 0)) + goals_against

	var margin := goals_for-goals_against
	if margin == 0:
		margin = pens_for-pens_against
	if margin > 0:
		league["wins"] = int(league.get("wins", 0)) + 1
		league["points"] = int(league.get("points", 0)) + 3
	elif margin == 0:
		league["draws"] = int(league.get("draws", 0)) + 1
		league["points"] = int(league.get("points", 0)) + 1
	else:
		league["losses"] = int(league.get("losses", 0)) + 1

	if career.is_empty():
		career = _default_career()
	var rank:=0
	var rounds:Array=league.get("rounds",[])
	if league.total_matchdays==5 and rounds.size()==league.matchday-1:
		rounds.append(LeagueSim.round_results(league.season,league.matchday,RIVALS,goals_for,goals_against,margin))
		league["rounds"]=rounds
		for row in league_table():
			rank+=1
			if row.club==LeagueSim.CLUB:
				break
	for id in career.get("signings",{}):
		if -101-int(id) in stats.get("bench_used",[]):
			career.signings[id]+=1
	var rivals: Dictionary = career.get("rivals",{})
	var rival := rival_name()
	var record: Dictionary = rivals.get(rival,{})
	var outcome := "W" if margin>0 else "L" if margin<0 else "D"
	record[outcome] = int(record.get(outcome,0))+1
	record["last"] = "%d – %d" % [gf,ga]
	if gf == ga and pens_for != pens_against:
		record["last"] += " (%d–%d)" % [pens_for,pens_against]
	var recent: Array = career.get("recent",[])
	var fixture := stats.duplicate(true)
	fixture.merge({"season":league.season,"day":league.matchday,"rival":rival,
		"result":outcome,"score":record.last},true)
	recent.append(fixture)
	career["recent"] = recent.slice(-20)
	rivals[rival] = record
	career["rivals"] = rivals
	var final_points: int = int(league["points"])
	var current_season: int = int(league.get("season", 1))
	var total_md: int = int(league.get("total_matchdays", 5))
	league["matchday"] = int(league.get("matchday", 1)) + 1

	var season_finished: bool = false
	var champion: bool = false
	var celebration_reward := ""
	var bonus_credits: int = 0

	if int(league["matchday"]) > total_md:
		season_finished = true
		if rank==1 or (rank==0 and final_points>=10):
			champion = true
			bonus_credits = 500
			wallet_credits += bonus_credits
			for style in Celebrations.PRICES:
				if style not in inventory.owned_celebrations:
					inventory.owned_celebrations.append(style)
					celebration_reward = Celebrations.TITLES[style]
					break
		var history: Array = career.get("seasons",[])
		var recap := league.duplicate(true)
		recap["rank"]=rank
		recap["champion"] = champion
		league["rounds"]=[]
		recap["matchday"] = total_md
		history.append(recap)
		career["seasons"] = history.slice(-10)
		league["season"] = current_season + 1
		league["matchday"] = 1
		league["points"] = 0
		league["wins"] = 0
		league["draws"] = 0
		league["losses"] = 0
		league["goals_for"] = 0
		league["goals_against"] = 0

	save_profiles()
	return {
		"rank":rank,
		"season_finished": season_finished,
		"champion": champion,
		"bonus_credits": bonus_credits,
		"celebration_reward": celebration_reward,
		"points": final_points,
		"matchday": int(league["matchday"]),
		"season": int(league["season"]),
	}


func get_effective_attributes(profile: Dictionary) -> Dictionary:
	var base: Dictionary = profile.get("attributes", {})
	var app: Dictionary = _normalize_appearance(profile.get("appearance", null))
	var h_scale: float = float(app.get("height_scale", 1.0))
	var b_scale: float = float(app.get("build_scale", 1.0))
	var h_delta: float = (h_scale - 1.0) / 0.15
	var b_delta: float = (b_scale - 1.0) / 0.15

	var base_speed: float = float(base.get("speed", 50))
	var base_dribble: float = float(base.get("dribble", 50))
	var base_shot: float = float(base.get("shot", 50))
	var base_tackling: float = float(base.get("tackling", 50))
	var base_stamina: float = float(base.get("stamina", 50))
	var base_pass: float = float(base.get("pass", 50))

	return {
		"speed": clampi(roundi(base_speed - h_delta * 6.0 - b_delta * 4.0), 1, 99),
		"dribble": clampi(roundi(base_dribble - h_delta * 8.0 - b_delta * 4.0), 1, 99),
		"shot": clampi(roundi(base_shot + h_delta * 6.0 + b_delta * 6.0), 1, 99),
		"tackling": clampi(roundi(base_tackling + h_delta * 7.0 + b_delta * 8.0), 1, 99),
		"stamina": clampi(roundi(base_stamina - b_delta * 7.0), 1, 99),
		"pass": clampi(roundi(base_pass - h_delta * 2.0), 1, 99),
	}


func get_overall_rating_10(effective_attrs: Dictionary) -> float:
	var total: float = 0.0
	for k in STAT_KEYS:
		total += float(effective_attrs.get(k, 50))
	var avg: float = total / float(STAT_KEYS.size())
	return clampf(snappedf(avg / 10.0, 0.1), 1.0, 10.0)


func record_quest_progress(won: bool, human_goals: int) -> Dictionary:
	if quests.is_empty():
		quests = _default_quests()
	quests["matches_played"] = int(quests.get("matches_played", 0)) + 1
	quests["goals_scored"] = int(quests.get("goals_scored", 0)) + maxi(0, human_goals)
	if won:
		quests["wins"] = int(quests.get("wins", 0)) + 1

	var streak: int = int(quests.get("streak_matches", 0)) + 1
	var streak_bonus: int = 0
	if streak >= 3:
		streak = 0
		streak_bonus = 120
		wallet_credits += streak_bonus
	quests["streak_matches"] = streak
	save_profiles()
	return {
		"streak_bonus": streak_bonus,
		"streak_matches": streak,
	}
