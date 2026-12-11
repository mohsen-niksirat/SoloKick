extends Node

const MAX_STADIUM_LEVEL: int = 5
const MYSTERY_PACK_COST: int = 150

var server_url: String = "" # Empty = Offline Career; e.g. "http://127.0.0.1:8000" = Online Server mode


func is_server_mode() -> bool:
	return not server_url.strip_edges().is_empty()

const SHOP_CATALOG: Array = [
	{"id": "classic", "name": "Classic Match Ball", "category": "ball", "cost": 0},
	{"id": "gold_pro", "name": "Gold Pro Ball", "category": "ball", "cost": 250},
	{"id": "neon_cyber", "name": "Neon Cyber Ball", "category": "ball", "cost": 400},
	{"id": "blue_classic", "name": "Blue Classic Kit", "category": "kit", "cost": 0},
	{"id": "argentina", "name": "Argentina Stripes Kit", "category": "kit", "cost": 0},
	{"id": "brazil", "name": "Brazil Seleção Kit", "category": "kit", "cost": 0},
	{"id": "blaugrana", "name": "Blaugrana Stripes Kit", "category": "kit", "cost": 150},
	{"id": "rossoneri", "name": "Rossoneri Stripes Kit", "category": "kit", "cost": 150},
	{"id": "royal_gold", "name": "Royal Gold Kit", "category": "kit", "cost": 300},
	{"id": "midnight_crimson", "name": "Midnight Crimson Kit", "category": "kit", "cost": 350},
]

const CHARACTER_SKINS: Array = [
	{"id": "human_pro", "name": "King Footballer (Default)", "cost": 0, "model_path": ""},
	{"id": "mbappe_pro", "name": "Mbappe Cartoon", "cost": 0, "model_path": "res://assets/models/mbappe_player.glb"},
	{"id": "low_poly_pro", "name": "Low-Poly Pro", "cost": 0, "model_path": "res://assets/models/low_poly_soccer_player.glb"},
	{"id": "cyber_alien", "name": "Cyber Alien", "cost": 450, "model_path": "res://assets/models/skins/cyber_alien.glb"},
	{"id": "mech_bot", "name": "Mech Bot", "cost": 600, "model_path": "res://assets/models/skins/mech_bot.glb"},
	{"id": "samba_star", "name": "Samba Star", "cost": 500, "model_path": "res://assets/models/skins/samba_star.glb"},
]

const STAR_MARKET_LISTINGS: Array = [
	{
		"id": "star_pulga",
		"name": "La Pulga #10",
		"role": "FWD",
		"jersey_number": 10,
		"cost": 400,
		"attributes": {"speed": 74, "shot": 76, "pass": 78, "dribble": 84, "stamina": 70, "tackling": 48},
		"appearance": {
			"height_scale": 0.87,
			"build_scale": 0.90,
			"skin_tone": "#E0AC69",
			"hair_style": "short_fade",
			"hair_color": "#2B1B17",
			"beard_style": "full_beard",
			"boot_color": "#FFD60A",
			"custom_model_id": "",
		},
	},
	{
		"id": "star_cr7",
		"name": "El Bicho #7",
		"role": "FWD",
		"jersey_number": 7,
		"cost": 450,
		"attributes": {"speed": 80, "shot": 84, "pass": 70, "dribble": 76, "stamina": 78, "tackling": 52},
		"appearance": {
			"height_scale": 1.08,
			"build_scale": 1.06,
			"skin_tone": "#D8A068",
			"hair_style": "spiky",
			"hair_color": "#1E1E1E",
			"beard_style": "none",
			"boot_color": "#00E5FF",
			"custom_model_id": "",
		},
	},
	{
		"id": "star_viking",
		"name": "Nordic Titan #9",
		"role": "FWD",
		"jersey_number": 9,
		"cost": 480,
		"attributes": {"speed": 78, "shot": 86, "pass": 64, "dribble": 68, "stamina": 76, "tackling": 60},
		"appearance": {
			"height_scale": 1.14,
			"build_scale": 1.12,
			"skin_tone": "#F1C27D",
			"hair_style": "long_flow",
			"hair_color": "#E6C25A",
			"beard_style": "none",
			"boot_color": "#FF3B30",
			"custom_model_id": "",
		},
	},
	{
		"id": "star_wall",
		"name": "Il Muro #1",
		"role": "GK",
		"jersey_number": 1,
		"cost": 350,
		"attributes": {"speed": 66, "shot": 62, "pass": 72, "dribble": 60, "stamina": 80, "tackling": 84},
		"appearance": {
			"height_scale": 1.12,
			"build_scale": 1.04,
			"skin_tone": "#E0AC69",
			"hair_style": "short_fade",
			"hair_color": "#262626",
			"beard_style": "stubble",
			"boot_color": "#34C759",
			"custom_model_id": "",
		},
	},
]


func get_stadium_state() -> Dictionary:
	return ProfileManager.stadium.duplicate(true)


func get_stadium_upgrade_cost(key: String) -> int:
	var level: int = int(ProfileManager.stadium.get(key, 1))
	if level >= MAX_STADIUM_LEVEL:
		return 0
	return 100 * level


func upgrade_stadium(key: String) -> bool:
	if is_server_mode():
		return false
	if not ProfileManager.stadium.has(key):
		return false
	var level: int = int(ProfileManager.stadium[key])
	if level >= MAX_STADIUM_LEVEL:
		return false
	var cost: int = get_stadium_upgrade_cost(key)
	if not ProfileManager.spend_credits(cost):
		return false
	ProfileManager.stadium[key] = level + 1
	ProfileManager.save_profiles()
	return true


func get_match_ticket_bonus() -> int:
	var stands_lvl: int = int(ProfileManager.stadium.get("stands_level", 1))
	var turf_lvl: int = int(ProfileManager.stadium.get("turf_level", 1))
	return maxi(0, (stands_lvl - 1) * 25 + (turf_lvl - 1) * 15)


func get_equipped_ball() -> String:
	return str(ProfileManager.inventory.get("equipped_ball", "classic"))


func get_equipped_kit() -> String:
	return str(ProfileManager.inventory.get("equipped_kit", "blue_classic"))


func get_active_kit_palette() -> Dictionary:
	if ProfileManager != null and bool(ProfileManager.custom_kit.get("enabled", false)):
		var ck: Dictionary = ProfileManager.custom_kit
		var pat: String = str(ck.get("pattern", "stripes"))
		return {
			"primary": Color(str(ck.get("primary", "#1E88E5"))),
			"secondary": Color(str(ck.get("secondary", "#FFFFFF"))),
			"shorts": Color(str(ck.get("shorts", "#141820"))),
			"socks": Color(str(ck.get("socks", "#FFFFFF"))),
			"pattern": pat,
			"striped": pat != "solid",
		}
	var pal: Dictionary = get_kit_palette(get_equipped_kit())
	pal["pattern"] = "stripes" if bool(pal.get("striped", false)) else "solid"
	return pal


func get_kit_palette(kit_id: String) -> Dictionary:
	match kit_id:
		"argentina":
			return {
				"primary": Color("#6CB4EE"),
				"secondary": Color("#FFFFFF"),
				"shorts": Color("#181A20"),
				"socks": Color("#FFFFFF"),
				"striped": true,
			}
		"brazil":
			return {
				"primary": Color("#FFD400"),
				"secondary": Color("#009C3B"),
				"shorts": Color("#002776"),
				"socks": Color("#002776"),
				"striped": false,
			}
		"blaugrana":
			return {
				"primary": Color("#004D98"),
				"secondary": Color("#A50044"),
				"shorts": Color("#003A75"),
				"socks": Color("#004D98"),
				"striped": true,
			}
		"rossoneri":
			return {
				"primary": Color("#E11D2E"),
				"secondary": Color("#141418"),
				"shorts": Color("#141418"),
				"socks": Color("#141418"),
				"striped": true,
			}
		"royal_gold":
			return {
				"primary": Color("#16285A"),
				"secondary": Color("#F5C542"),
				"shorts": Color("#101E44"),
				"socks": Color("#F5C542"),
				"striped": false,
			}
		"midnight_crimson":
			return {
				"primary": Color("#1E1E26"),
				"secondary": Color("#D92638"),
				"shorts": Color("#16161C"),
				"socks": Color("#D92638"),
				"striped": false,
			}
		_:
			return {
				"primary": Color(0.16, 0.48, 0.96),
				"secondary": Color(0.95, 0.97, 1.0),
				"shorts": Color(0.10, 0.24, 0.56),
				"socks": Color(0.95, 0.97, 1.0),
				"striped": false,
			}


func get_shop_catalog() -> Array:
	return SHOP_CATALOG.duplicate(true)


func is_item_owned(category: String, item_id: String) -> bool:
	var owned_key: String = "owned_balls" if category == "ball" else "owned_kits"
	var owned: Array = ProfileManager.inventory.get(owned_key, [])
	return item_id in owned


func _find_catalog_item(category: String, item_id: String) -> Dictionary:
	for item in SHOP_CATALOG:
		if item["category"] == category and item["id"] == item_id:
			return item
	return {}


func buy_or_equip_item(category: String, item_id: String) -> bool:
	if is_server_mode():
		return false
	var item: Dictionary = _find_catalog_item(category, item_id)
	if item.is_empty():
		return false

	var owned_key: String = "owned_balls" if category == "ball" else "owned_kits"
	var equipped_key: String = "equipped_ball" if category == "ball" else "equipped_kit"
	var owned: Array = ProfileManager.inventory.get(owned_key, [])

	if item_id in owned:
		ProfileManager.inventory[equipped_key] = item_id
		ProfileManager.save_profiles()
		return true

	var cost: int = int(item.get("cost", 0))
	if not ProfileManager.spend_credits(cost):
		return false

	owned.append(item_id)
	ProfileManager.inventory[owned_key] = owned
	ProfileManager.inventory[equipped_key] = item_id
	ProfileManager.save_profiles()
	return true


func get_character_skins() -> Array:
	return CHARACTER_SKINS.duplicate(true)


func get_equipped_skin() -> String:
	return str(ProfileManager.inventory.get("equipped_skin", "human_pro"))


func is_skin_owned(skin_id: String) -> bool:
	var owned: Array = ProfileManager.inventory.get("owned_skins", ["human_pro"])
	return skin_id in owned


func _find_skin(skin_id: String) -> Dictionary:
	for s in CHARACTER_SKINS:
		if s["id"] == skin_id:
			return s
	return {}


func buy_or_equip_skin(skin_id: String) -> bool:
	if is_server_mode():
		return false
	var skin: Dictionary = _find_skin(skin_id)
	if skin.is_empty():
		return false

	var owned: Array = ProfileManager.inventory.get("owned_skins", ["human_pro"])
	if skin_id not in owned:
		var cost: int = int(skin.get("cost", 0))
		if not ProfileManager.spend_credits(cost):
			return false
		owned.append(skin_id)
		ProfileManager.inventory["owned_skins"] = owned

	ProfileManager.inventory["equipped_skin"] = skin_id
	ProfileManager.update_active_appearance({"custom_model_id": str(skin.get("model_path", ""))})
	return true


func get_quests() -> Array:
	var q: Dictionary = ProfileManager.quests
	var matches: int = int(q.get("matches_played", 0))
	var goals: int = int(q.get("goals_scored", 0))
	var wins: int = int(q.get("wins", 0))
	var claimed: Array = q.get("claimed", [])
	return [
		{
			"id": "q_first_match",
			"title": "Play 1 Match",
			"current": matches,
			"target": 1,
			"reward_text": "+150 CR",
			"reward_type": "credits",
			"reward_val": 150,
			"claimed": "q_first_match" in claimed,
		},
		{
			"id": "q_scorer",
			"title": "Score 5 Goals",
			"current": goals,
			"target": 5,
			"reward_text": "Unlock Cyber Alien",
			"reward_type": "skin",
			"reward_val": "cyber_alien",
			"claimed": "q_scorer" in claimed,
		},
		{
			"id": "q_winner",
			"title": "Win 3 Matches",
			"current": wins,
			"target": 3,
			"reward_text": "Unlock Mech Bot",
			"reward_type": "skin",
			"reward_val": "mech_bot",
			"claimed": "q_winner" in claimed,
		},
	]


func claim_quest(quest_id: String) -> bool:
	if is_server_mode():
		return false
	var quests_list: Array = get_quests()
	var target_q: Dictionary = {}
	for item in quests_list:
		if item["id"] == quest_id:
			target_q = item
			break
	if target_q.is_empty():
		return false
	if bool(target_q["claimed"]) or int(target_q["current"]) < int(target_q["target"]):
		return false

	var claimed: Array = ProfileManager.quests.get("claimed", [])
	claimed.append(quest_id)
	ProfileManager.quests["claimed"] = claimed

	if str(target_q["reward_type"]) == "credits":
		ProfileManager.add_credits(int(target_q["reward_val"]))
	elif str(target_q["reward_type"]) == "skin":
		var skin_id: String = str(target_q["reward_val"])
		var owned: Array = ProfileManager.inventory.get("owned_skins", ["human_pro"])
		if skin_id not in owned:
			owned.append(skin_id)
			ProfileManager.inventory["owned_skins"] = owned
		ProfileManager.save_profiles()
	else:
		ProfileManager.save_profiles()
	return true


func get_market_listings() -> Array:
	var result: Array = []
	for raw in STAR_MARKET_LISTINGS:
		var item: Dictionary = raw.duplicate(true)
		var eff: Dictionary = ProfileManager.get_effective_attributes(item)
		item["ovr"] = ProfileManager.get_overall_rating_10(eff)
		result.append(item)
	return result


func buy_market_player(listing_id: String) -> Dictionary:
	if is_server_mode():
		return {"ok": false, "reason": "Server not connected", "slot_id": -1}
	var target: Dictionary = {}
	for raw in STAR_MARKET_LISTINGS:
		if raw["id"] == listing_id:
			target = raw
			break
	if target.is_empty():
		return {"ok": false, "reason": "Listing not found", "slot_id": -1}

	var free_slot: int = -1
	for i in range(ProfileManager.MAX_SLOTS):
		if ProfileManager.slots[i] == null:
			free_slot = i
			break
	if free_slot == -1:
		return {"ok": false, "reason": "Roster full (5/5). Sell a player first!", "slot_id": -1}

	var cost: int = int(target.get("cost", 0))
	if not ProfileManager.spend_credits(cost):
		return {"ok": false, "reason": "Not enough credits (%d CR needed)" % cost, "slot_id": -1}

	var new_profile: Dictionary = {
		"slot_id": free_slot,
		"name": str(target["name"]),
		"role": str(target["role"]),
		"jersey_number": int(target["jersey_number"]),
		"credits": 0,
		"xp": 200,
		"level": 2,
		"matches_played": 0,
		"goals_scored": 0,
		"attributes": target["attributes"].duplicate(true),
		"appearance": target["appearance"].duplicate(true),
	}
	ProfileManager.slots[free_slot] = new_profile
	ProfileManager.active_slot_id = free_slot
	ProfileManager.save_profiles()
	return {"ok": true, "reason": "Signed %s!" % str(target["name"]), "slot_id": free_slot}


func get_player_sell_value(slot_id: int) -> int:
	var slot_data: Variant = ProfileManager.get_slot(slot_id)
	if slot_data == null or typeof(slot_data) != TYPE_DICTIONARY:
		return 0
	var p: Dictionary = slot_data
	var eff: Dictionary = ProfileManager.get_effective_attributes(p)
	var ovr: float = ProfileManager.get_overall_rating_10(eff)
	var lvl: int = int(p.get("level", 1))
	var goals: int = int(p.get("goals_scored", 0))
	return maxi(60, 80 + int((ovr - 5.0) * 60.0) + lvl * 20 + goals * 5)


func sell_roster_player(slot_id: int) -> Dictionary:
	if is_server_mode():
		return {"ok": false, "credits_gained": 0, "reason": "Server not connected"}
	if slot_id < 0 or slot_id >= ProfileManager.MAX_SLOTS or ProfileManager.slots[slot_id] == null:
		return {"ok": false, "credits_gained": 0, "reason": "Invalid slot"}

	var filled_count: int = 0
	var survivor_slot: int = -1
	for i in range(ProfileManager.MAX_SLOTS):
		if ProfileManager.slots[i] != null:
			filled_count += 1
			if i != slot_id and survivor_slot == -1:
				survivor_slot = i

	if filled_count <= 1 or survivor_slot == -1:
		return {"ok": false, "credits_gained": 0, "reason": "Cannot sell your last player"}

	var sell_val: int = get_player_sell_value(slot_id)
	ProfileManager.slots[slot_id] = null
	if ProfileManager.active_slot_id == slot_id:
		ProfileManager.active_slot_id = survivor_slot
	ProfileManager.add_credits(sell_val)
	return {"ok": true, "credits_gained": sell_val, "reason": "Sold for +%d CR" % sell_val}


func open_mystery_pack() -> Dictionary:
	if is_server_mode():
		return {"ok": false, "reason": "Server not connected"}
	var profile: Dictionary = ProfileManager.get_active_profile()
	if not ProfileManager.spend_credits(MYSTERY_PACK_COST):
		return {"ok": false, "reason": "Not enough credits (%d CR needed)" % MYSTERY_PACK_COST}

	var roll: float = randf()
	var rarity: String = "COMMON"
	var reward_text: String = ""

	if roll < 0.50:
		rarity = "COMMON"
		if randf() < 0.5:
			ProfileManager.wallet_credits += 100
			reward_text = "+100 CR"
		else:
			var stat_key: String = ProfileManager.STAT_KEYS[randi() % ProfileManager.STAT_KEYS.size()]
			var attrs: Dictionary = profile["attributes"]
			attrs[stat_key] = mini(99, int(attrs.get(stat_key, 50)) + 2)
			reward_text = "+2 %s" % stat_key.to_upper()
	elif roll < 0.85:
		rarity = "RARE"
		if randf() < 0.5:
			ProfileManager.wallet_credits += 220
			reward_text = "+220 CR"
		else:
			var stat_key: String = ProfileManager.STAT_KEYS[randi() % ProfileManager.STAT_KEYS.size()]
			var attrs: Dictionary = profile["attributes"]
			attrs[stat_key] = mini(99, int(attrs.get(stat_key, 50)) + 4)
			reward_text = "+4 %s" % stat_key.to_upper()
	else:
		rarity = "EPIC"
		var unowned: Array = []
		for item in SHOP_CATALOG:
			if not is_item_owned(str(item["category"]), str(item["id"])):
				unowned.append({"type": str(item["category"]), "id": str(item["id"]), "name": str(item["name"])})
		for skin in CHARACTER_SKINS:
			if not is_skin_owned(str(skin["id"])):
				unowned.append({"type": "skin", "id": str(skin["id"]), "name": str(skin["name"])})

		if not unowned.is_empty():
			var pick: Dictionary = unowned[randi() % unowned.size()]
			var ptype: String = str(pick["type"])
			var pid: String = str(pick["id"])
			if ptype == "ball":
				var ob: Array = ProfileManager.inventory.get("owned_balls", ["classic"])
				ob.append(pid)
				ProfileManager.inventory["owned_balls"] = ob
			elif ptype == "kit":
				var ok_arr: Array = ProfileManager.inventory.get("owned_kits", ["blue_classic"])
				ok_arr.append(pid)
				ProfileManager.inventory["owned_kits"] = ok_arr
			else:
				var os: Array = ProfileManager.inventory.get("owned_skins", ["human_pro"])
				os.append(pid)
				ProfileManager.inventory["owned_skins"] = os
			reward_text = "UNLOCKED %s!" % str(pick["name"]).to_upper()
		else:
			ProfileManager.wallet_credits += 500
			reward_text = "+500 CR JACKPOT!"

	ProfileManager.save_profiles()
	return {"ok": true, "rarity": rarity, "reward_text": reward_text}


func unlock_all_for_testing() -> void:
	var balls: Array = ProfileManager.inventory.get("owned_balls", ["classic"])
	var kits: Array = ProfileManager.inventory.get("owned_kits", ["blue_classic"])
	for item in SHOP_CATALOG:
		var cid: String = str(item["id"])
		if str(item["category"]) == "ball" and cid not in balls:
			balls.append(cid)
		elif str(item["category"]) == "kit" and cid not in kits:
			kits.append(cid)
	ProfileManager.inventory["owned_balls"] = balls
	ProfileManager.inventory["owned_kits"] = kits

	var skins: Array = ProfileManager.inventory.get("owned_skins", ["human_pro"])
	for s in CHARACTER_SKINS:
		var sid: String = str(s["id"])
		if sid not in skins:
			skins.append(sid)
	ProfileManager.inventory["owned_skins"] = skins

	ProfileManager.add_credits(5000)


func submit_face_avatar_job(front_path: String, side_path: String) -> Dictionary:
	if is_server_mode():
		return {"ok": false, "reason": "Server not connected"}
	var f_clean: String = front_path.strip_edges()
	var s_clean: String = side_path.strip_edges()
	if f_clean.is_empty() or s_clean.is_empty():
		return {"ok": false, "reason": "Both front and side photos are required"}

	var seed_val: int = absi((f_clean + "|" + s_clean).hash())
	var skin_tones: Array[String] = ["#F1C27D", "#E0AC69", "#C68642", "#8D5524"]
	var hair_styles: Array[String] = ["short_fade", "spiky", "long_flow", "afro", "mohawk"]
	var beard_styles: Array[String] = ["none", "stubble", "full_beard"]

	var dna := {
		"height_scale": snappedf(0.94 + float(seed_val % 15) * 0.01, 0.01),
		"build_scale": snappedf(0.94 + float((seed_val >> 4) % 13) * 0.01, 0.01),
		"skin_tone": skin_tones[seed_val % skin_tones.size()],
		"hair_style": hair_styles[(seed_val >> 2) % hair_styles.size()],
		"beard_style": beard_styles[(seed_val >> 3) % beard_styles.size()],
		"custom_model_id": "",
	}
	return {
		"ok": true,
		"status": "ready",
		"mode": "offline_blueprint",
		"avatar_dna": dna,
	}
