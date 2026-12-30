extends Node3D

var _player_scene: PackedScene = null

@onready var ball: Node3D = $Ball
@onready var camera_rig: CameraRig = $CameraRig
@onready var match_hud: MatchHUD = $MatchHUD
@onready var touch_controls: TouchControls = $TouchControls
@onready var players_container: Node3D = $Players
@onready var ai_container: Node = $AI

var human_player: Node3D = null
var human_goals_scored: int = 0
var human_shots: int = 0
var human_passes: int = 0
var blue_possession_time: float = 0.0
var red_possession_time: float = 0.0
var blue_players: Array = []
var red_players: Array = []
var all_players: Array = [] # Indexed 0..9 (0..4 Blue, 5..9 Red)
var ai_brains: Array[PlayerAIBrain] = []
var slot_to_brain: Dictionary = {} # slot_idx -> PlayerAIBrain
var kickoff_positions: Dictionary = {}

var blue_tactics: TeamTacticalBrain = null
var red_tactics: TeamTacticalBrain = null

var _countdown_active: bool = false
var _countdown_timer: float = 0.0
var _last_countdown_sec: int = -1

var drill: RefCounted
var _practice_reset_timer: float = 0.0
var _set_piece_timer: float = 0.0
var _pending_set_piece: Dictionary = {}

var _penalty_shot_taken: bool = false
var _penalty_resolve_timer: float = 0.0
var _penalty_kicker_scored: bool = false
var _last_kickoff_frame: int = -1
var _goal_celebration_active: bool = false
var _opening_team := MatchRules.TEAM_BLUE
var _kickoff_half := 0
var _center_player: PlayerController

func _stage_center_pair() -> void:
	var p := _center_player
	if _is_online or _is_practice or _is_boss_duel or not is_instance_valid(p):
		return
	var attack := float(GameManager.get_attack_dir_z(p.team))
	var partner: PlayerController
	var outlet: PlayerController
	for mate in all_players:
		if mate == p or mate.team != p.team or mate.role != "MID" or mate.is_human:
			continue
		if mate.get_meta("sub_role","") == "CDM":
			outlet = mate
		elif not partner or mate.position.x*attack > partner.position.x*attack:
			if partner and (not outlet or GameManager.team_size != 11):
				outlet = partner
			partner = mate
		elif not outlet or GameManager.team_size != 11:
			outlet = mate
	if not partner:
		return
	_restart_option = partner
	var side := signf(partner.position.x)
	if side == 0:
		side = attack
	partner.position = Vector3(side*2.0,0,-attack*0.65)
	partner._facing_dir = -partner.position.normalized()
	partner.rotation.y = atan2(-partner._facing_dir.x,-partner._facing_dir.z)
	if outlet:
		var depth := float(MatchRules.markings(GameManager.get_pitch_length()).circle)+0.9
		outlet.position = Vector3(-side*1.5,0,-attack*depth)


func _prepare_center_pass() -> void:
	var p := _center_player
	if _is_online or _is_practice or not is_instance_valid(p):
		return
	if not _restart_option:
		var nearest := INF
		for mate in all_players:
			if mate == p or mate.team != p.team or mate.role == "GK":
				continue
			var distance: float = p.position.distance_squared_to(mate.position)
			if distance < nearest:
				nearest = distance
				_restart_option = mate
	if not _restart_option:
		return
	_restart_taker = p
	_restart_kind = "KICKOFF"
	restart_left = 5.0 if p == human_player else 0.45
	ball.claim(p)
	ball.restart_frozen = true
	if touch_controls:
		touch_controls.set_has_ball(p == human_player)

var _kickoff_team: int = MatchRules.TEAM_BLUE

var _replay_buffer: Array = []
var _celebrating_player: PlayerController
var _replay_rec_timer: float = 0.0
var _is_playing_replay: bool = false
var _replay_playback_frames: Array = []
const Replay = preload("res://core/GoalReplay.gd")
var replay: Replay
const REPLAY_SAMPLE_INTERVAL: float = 0.05 # 20 Hz
const REPLAY_MAX_FRAMES: int = 121 # six seconds including the final sample

var _is_online: bool = false
var _is_server: bool = true
var _is_practice: bool = false
var _is_boss_duel: bool = false
var _boss_name: String = "STAR BOSS"
var _snapshot_timer: float = 0.0
var _input_send_timer: float = 0.0
const SNAPSHOT_INTERVAL: float = 0.04 # 25 Hz server -> clients
const INPUT_SEND_INTERVAL: float = 0.033 # 30 Hz client -> server

const KitBaker = preload("res://core/KitBaker.gd")
var team_materials: Array[Dictionary] = []


func _prepare_kits() -> void:
	var home := {"primary": "#297AF5", "pattern": "solid"}
	var away := {"primary": "#EB3838", "socks": "#EB3838", "pattern": "solid", "gk_base": "#F29E1F"}
	if _is_online:
		home = NetworkManager.team_kit(0, home)
		away = NetworkManager.team_kit(5, away)
	else:
		home = EconomyGateway.match_kit()
	for data in KitBaker.resolve_teams(home, away):
		team_materials.append(KitBaker.materials(self, data))


var _bot_commands: Array[PlayerCommand] = []
var _backfills: Array[PlayerAIBrain] = []
var _reverse_order := false
var _previous_format := 0
var _previous_difficulty := 1
var _lan_settings := {}
var _wait_guest := 0.0

func _lan_lost() -> void:
	if not is_inside_tree():
		return
	get_tree().paused=false
	if _finished:
		return
	get_tree().change_scene_to_file.call_deferred("res://ui/OnlineLobby.tscn")


func _enter_tree() -> void:
	# Pitch children read format in _ready, before the match root is ready.
	if NetworkManager.is_online():
		_previous_format = GameManager.team_size
		_previous_difficulty = GameManager.ai_difficulty
		GameManager.ai_difficulty = 1
		GameManager.team_size = 5
		if NetworkManager.lan_duel:
			for key in ["selected_stadium","stadium_time_mode","weather_mode","team_mentality"]:
				_lan_settings[key]=GameManager.get(key)
				GameManager.set(key,1 if key=="team_mentality" else 0)


var _finished := false

func apply_game_speed() -> void:
	GameManager.match_speed = 1.0 if _is_online or _finished else float(ProfileManager.settings.get("game_speed",85))/100.0
	Engine.time_scale = GameManager.match_speed

func _ready() -> void:
	_player_scene = load("res://entities/player/Player.tscn") as PackedScene
	_is_online = (NetworkManager != null and NetworkManager.has_method("is_online") and NetworkManager.is_online())
	_is_server = (not _is_online) or (NetworkManager != null and NetworkManager.has_method("is_server_authority") and NetworkManager.is_server_authority())
	_is_practice = (not _is_online) and (GameManager != null and GameManager.get("is_practice_mode") == true)
	_is_boss_duel = (not _is_online) and (not _is_practice) and (GameManager != null and GameManager.get("is_boss_duel") == true)

	apply_game_speed()
	_prepare_kits()
	_spawn_teams()
	for actor in all_players:
		actor.spawn_models = null
	_spawn_models.clear()
	if not _is_online and not _is_practice:
		ball.reception_event.connect(func(receiver: Node3D, event: String):
			if not GameManager.is_penalty_shootout:
				metrics.record_reception(receiver,event)
		)
		ball.shot_released.connect(func(shooter: Node3D, detail: Dictionary):
			metrics.record_shot(self,GameManager,metrics_tick,shooter,detail)
		)
	if OS.is_debug_build() and (OS.has_feature("thermal_probe") or OS.has_feature("performance_probe") or ("--sk-perf" in OS.get_cmdline_user_args() and "sk29-" in OS.get_user_data_dir())):
		human_player.set("is_human", false)
		human_player = null
	if _is_server:
		_setup_ai()
	_wire_ui_and_camera()
	if NetworkManager.lan_duel:
		EventBus.net_disconnected.connect(_lan_lost)
		if not _is_server:
			NetworkManager.loaded_pitch.rpc_id(1)
		for actor in all_players:
			if actor!=human_player and is_instance_valid(actor._indicator_ring):
				actor._indicator_ring.hide()
		if touch_controls:
			touch_controls._last_aim_dir=Vector3.BACK*GameManager.get_attack_dir_z(human_player.team)

	if EventBus.has_signal("kickoff_reset"):
		EventBus.kickoff_reset.connect(_reset_positions_for_kickoff)
	NetworkManager.celebration_received.connect(_play_network_celebration)
	if EventBus.has_signal("goal_scored"):
		EventBus.goal_scored.connect(_on_goal_scored)
	if EventBus.has_signal("match_ended"):
		EventBus.match_ended.connect(_on_match_ended)
	if EventBus.has_signal("match_event"):
		EventBus.match_event.connect(_on_match_event)
	if EventBus.has_signal("set_piece_triggered"):
		EventBus.set_piece_triggered.connect(_on_set_piece_triggered)
	if EventBus.has_signal("foul_committed"):
		EventBus.foul_committed.connect(_on_foul_committed)

	if _is_online:
		if _is_server:
			if EventBus.has_signal("peer_bot_backfill"):
				EventBus.peer_bot_backfill.connect(_on_peer_bot_backfill)
				NetworkManager.lan_rejoined.connect(_resume_control)
		else:
			if ball != null:
				ball.set("is_remote_client", true)
			for p in all_players:
				if p != null:
					p.set("is_remote_client", true)
			if EventBus.has_signal("world_snapshot_received"):
				EventBus.world_snapshot_received.connect(_on_world_snapshot_received)

	if not _is_online and not _is_practice and not _is_boss_duel:
		# Alternate opening possession across the five rounds and season boundary.
		_opening_team = posmod(int(ProfileManager.league.get("season",1)) + int(ProfileManager.league.get("matchday",1)),2)
	if _is_practice and GameManager.drill!=0:
		drill = preload("res://levels/PracticeDrill.gd").new()
		drill.setup(self,GameManager.drill)
	if _is_server and GameManager != null and GameManager.has_method("start_match"):
		GameManager.start_match()
	# Select the appropriate rig before the first draw, including during countdown.
	if GameManager.graphics_level <= GameManager.Graphics.LOW:
		for actor in all_players:
			actor.update_detail(0.0)

func _spawn_teams() -> void:
	var profile: Dictionary = EconomyGateway.match_profile()
	var human_role: String = str(profile.get("role", "FWD"))
	var human_attrs: Dictionary = profile.get("attributes", {})

	if _is_practice:
		# Free Practice Mode: 1 Human (Blue) + 1 Goalkeeper (Red)
		var p_hum: Node3D = _spawn_player(MatchRules.TEAM_BLUE, human_role, Vector3(0.0, 0.5, 4.0), true, "Blue_Practice_Human", 0, 1)
		blue_players.append(p_hum)
		all_players.append(p_hum)
		human_player = p_hum
		_apply_slot_stats(p_hum, 0, human_attrs, true)

		var p_gk: Node3D = _spawn_player(MatchRules.TEAM_RED, "GK", Vector3(0.0, 0.5, -GameManager.get_pitch_length()*0.5+1.5), false, "Red_Practice_GK", 5, 0)
		red_players.append(p_gk)
		all_players.append(p_gk)
		return

	if _is_boss_duel:
		# 1v1 Street Boss Duel: Human + Blue GK vs Star Boss + Red GK
		var b_gk: Node3D = _spawn_player(MatchRules.TEAM_BLUE, "GK", Vector3(0.0, 0.5, 17.5), false, "Blue_GK_0", 0, 0)
		blue_players.append(b_gk)
		all_players.append(b_gk)

		var b_hum: Node3D = _spawn_player(MatchRules.TEAM_BLUE, "FWD", Vector3(0.0, 0.5, 3.0), true, "Blue_Human_BossDuel", 4, 1)
		blue_players.append(b_hum)
		all_players.append(b_hum)
		human_player = b_hum
		_apply_slot_stats(b_hum, 4, human_attrs, true)

		var r_gk: Node3D = _spawn_player(MatchRules.TEAM_RED, "GK", Vector3(0.0, 0.5, -17.5), false, "Red_GK_5", 5, 0)
		red_players.append(r_gk)
		all_players.append(r_gk)

		var r_boss: Node3D = _spawn_player(MatchRules.TEAM_RED, "FWD", Vector3(0.0, 0.5, -3.5), false, "Red_Star_Boss", 9, 0)
		red_players.append(r_boss)
		all_players.append(r_boss)

		if EconomyGateway != null and EconomyGateway.has_method("get_market_listings"):
			var listings: Array = EconomyGateway.get_market_listings()
			if not listings.is_empty():
				var b_idx: int = int(GameManager.get("boss_duel_index")) % listings.size()
				var boss_data: Dictionary = listings[b_idx]
				_boss_name = str(boss_data.get("name", "STAR BOSS"))
				if boss_data.has("attributes"):
					r_boss.set("stats", PlayerStats.from_dict(boss_data["attributes"]))
				if boss_data.has("appearance") and r_boss.has_method("apply_appearance"):
					var bdna: Dictionary = boss_data["appearance"].duplicate(true)
					bdna["jersey_number"] = int(boss_data.get("jersey_number", 9))
					r_boss.apply_appearance(bdna)
		return

	var t_size: int = 5
	if not _is_online and GameManager != null:
		t_size = int(GameManager.get("team_size"))
		if t_size != 5 and t_size != 7 and t_size != 11:
			t_size = 5

	var blue_specs: Array = _build_formation_specs(t_size, true)
	var red_specs: Array = _build_formation_specs(t_size, false)

	if not _is_online:
		# Offline: assign human to chosen role
		var assigned_human: bool = false
		for spec in blue_specs:
			if spec["role"] == human_role and not assigned_human and (human_role != "FWD" or spec["sub_role"] == "ST"):
				spec["human"] = true
				assigned_human = true
				break
		if not assigned_human and not blue_specs.is_empty():
			blue_specs[blue_specs.size() - 1]["human"] = true

	var slot_to_peer: Dictionary = {}
	if _is_online and NetworkManager != null:
		for peer_id in NetworkManager.peer_to_slot.keys():
			slot_to_peer[int(NetworkManager.peer_to_slot[peer_id])] = int(peer_id)

	var local_slot: int = NetworkManager.get_local_slot() if (_is_online and NetworkManager != null) else -1

	for i in range(blue_specs.size()):
		var spec: Dictionary = blue_specs[i]
		var slot_idx: int = i
		var peer_id: int = int(slot_to_peer.get(slot_idx, 0)) if _is_online else (1 if spec["human"] else 0)
		var is_hum: bool = (peer_id > 0) if _is_online else bool(spec["human"])
		var p: Node3D = _spawn_player(MatchRules.TEAM_BLUE, spec["role"], spec["pos"], is_hum, "Blue_%s_%d" % [spec["role"], i], slot_idx, peer_id)
		p.set_meta("sub_role", spec.get("sub_role", spec["role"]))
		blue_players.append(p)
		all_players.append(p)
		if (not _is_online and spec["human"]) or (_is_online and slot_idx == local_slot):
			human_player = p
		_apply_slot_stats(p, slot_idx, human_attrs, spec["human"])

	for i in range(red_specs.size()):
		var spec: Dictionary = red_specs[i]
		var slot_idx: int = blue_specs.size() + i
		var peer_id: int = int(slot_to_peer.get(slot_idx, 0)) if _is_online else 0
		var is_hum: bool = (peer_id > 0) if _is_online else false
		var p: Node3D = _spawn_player(MatchRules.TEAM_RED, spec["role"], spec["pos"], is_hum, "Red_%s_%d" % [spec["role"], i], slot_idx, peer_id)
		p.set_meta("sub_role", spec.get("sub_role", spec["role"]))
		red_players.append(p)
		all_players.append(p)
		if _is_online and slot_idx == local_slot:
			human_player = p
		_apply_slot_stats(p, slot_idx, human_attrs, false)

	apply_sheet()
	if human_player == null and not blue_players.is_empty():
		human_player = blue_players[blue_players.size() - 1]

	# Inject shared player list into ball & players to eliminate per-frame get_nodes_in_group() scans (#14)
	if ball != null:
		ball.set("all_players_ref", all_players)
	for p in all_players:
		if p != null and is_instance_valid(p):
			p.set("all_players_ref", all_players)

var used_reserves: Array = []
var sheet: Dictionary = {}
var restart_left := 0.0


func apply_sheet() -> void:
	if _is_online or _is_practice or _is_boss_duel:
		return
	sheet = ProfileManager.team_sheet(GameManager.team_size)
	for p in blue_players:
		if not p.is_human:
			p.set_meta("instruction",sheet.get(p.get_meta("sub_role"),0))


func player_in_role(role: String) -> Node3D:
	for p in blue_players:
		if p.get_meta("sub_role","")==role:
			return p
	return null


func reserves_for(role: String) -> Array:
	var result := []
	var p := player_in_role(role)
	if _is_online or _is_practice or _is_boss_duel or used_reserves.size()>=3 or p==null or p==pending_red or p.is_human or p.role=="GK" or p.has_meta("sub_name") or ball.owner_player==p or ball.intended_receiver==p:
		return result
	for id in ProfileManager.career.get("signings",{}):
		var reserve:=ProfileManager.LeagueSim.signing(int(id),int(ProfileManager.career.signings[id]))
		if reserve.role==p.role and reserve.key not in used_reserves:
			reserve.dna=p._last_dna
			result.append(reserve)
	for i in ProfileManager.slots.size():
		var profile: Variant = ProfileManager.slots[i]
		if profile is Dictionary and i!=ProfileManager.active_slot_id and i not in used_reserves and profile.get("role")==p.role:
			result.append({"key":i,"name":profile.name,"stats":ProfileManager.get_effective_attributes(profile),"dna":profile.appearance,"number":profile.jersey_number})
	for i in 3:
		if -1-i in used_reserves:
			continue
		var stats := PlayerStats.new()
		stats.speed = [85,67,64][i]
		stats.tackling = [58,62,86][i]
		stats.pass_stat = [66,85,67][i]
		result.append({"key":-1-i,"name":["Ari Â· Pace","Sam Â· Passing","Rio Â· Tackling"][i],"stats":{"speed":stats.speed,"tackling":stats.tackling,"pass":stats.pass_stat,"dribble":70,"shot":70,"stamina":70},"dna":p._last_dna,"number":21+i})
	return result


func substitute(role: String,key: int) -> bool:
	if not get_tree().paused:
		return false
	for entry in reserves_for(role):
		if entry.key != key:
			continue
		var p := player_in_role(role)
		var dna: Dictionary = entry.dna.duplicate(true)
		dna.jersey_number = entry.number
		dna.jersey_name = str(entry.name).split(" Â· ")[0]
		p.reset_for_kickoff()
		p.stats = PlayerStats.from_dict(entry.stats)
		p.current_stamina = 100.0
		p.is_on_fire = false
		p.on_fire_timer = 0
		p.set_meta("offences",0)
		p.set_meta("cautions",0)
		p.set_meta("sub_name",dna.jersey_name)
		p.apply_appearance(dna)
		for brain in ai_brains:
			if brain.player_ref==p:
				brain.reset_steering()
		used_reserves.append(key)
		return true
	return false


var _restart_taker: PlayerController
var _restart_kind := ""
var _restart_option: PlayerController

var wall_players: Array[Node3D] = []
var corner_support: Array[Node3D] = []
var penalty_axis := 0.0

func penalty_direction(team:int, axis:float) -> Vector3:
	var length:=float(GameManager.get_pitch_length())*0.5
	var goal_z:=float(GameManager.get_attack_dir_z(team))*length
	var post:=MatchRules.GOAL_WIDTH*0.5-MatchRules.POST_RADIUS-0.17
	return ball.position.direction_to(Vector3(clampf(axis,-1,1)*post,ball.position.y,goal_z))

func _aim_penalty(cmd:PlayerCommand,team:int) -> void:
	if cmd.move_dir.length()>0.12:
		penalty_axis=clampf(cmd.move_dir.x,-1,1)
	cmd.aim_dir=penalty_direction(team,penalty_axis)
	cmd.curve_input=0
	cmd.chip_shot=false

func _shape_wall(taker:Node3D,mark:Vector3,attack:float,length:float,width:float,occupied:Array[Vector3]) -> void:
	var goal:=Vector3(0,0,attack*length)
	var reach:=mark.distance_to(goal)
	var gap:=minf(9.15,width*0.52)
	if reach>minf(length*0.86,26.0) or reach<gap+1.6:
		return
	var forward:=mark.direction_to(goal)
	var across:=Vector3(-forward.z,0,forward.x)
	var defenders:Array=red_players if taker.team==0 else blue_players
	var count:=mini(defenders.size()-2,2 if GameManager.team_size==5 else (3 if GameManager.team_size==7 else 4))
	var candidates:=defenders.filter(func(p): return p.role!="GK")
	var centre:=mark+forward*(gap+0.12)
	candidates.sort_custom(func(a,b): return a.position.distance_squared_to(centre)<b.position.distance_squared_to(centre))
	for i in maxi(count,0):
		var point:=centre+across*(i-(count-1)*0.5)*0.86
		if absf(point.z)>length-0.6 or absf(point.x)>width-0.6:
			continue
		var member:PlayerController=candidates[i]
		member.position=point
		member._facing_dir=-forward
		member.rotation.y=atan2(forward.x,forward.z)
		wall_players.append(member)
		occupied.append(point)

func _corner_runs(taker:Node3D,side:float,attack:float,length:float,choice:int,occupied:Array[Vector3]) -> void:
	var squad:Array=blue_players if taker.team==0 else red_players
	var spots:=[Vector3(side*(2.0 if choice==3 else -2.0),0,attack*(length-3.2)),Vector3(0,0,attack*(length-7.0))]
	for mate in squad:
		if mate==taker or mate==_restart_option or mate.role in ["GK","DEF"] or mate.get_meta("instruction",0)==1:
			continue
		if corner_support.size()>=mini(spots.size(),squad.size()-3):
			break
		var point:Vector3=spots[corner_support.size()]
		mate.position=point
		mate.set_meta("restart_target",point)
		corner_support.append(mate)
		occupied.append(point)

func _clear_restart() -> void:
	wall_players.clear()
	corner_support.clear()
	penalty_axis=0.0
	if touch_controls:
		touch_controls.restart_receiver = null
	for mate in blue_players:
		mate.set_pass_target_highlighted(false)
	if is_instance_valid(_restart_taker):
		_restart_taker.set_throw_pose(false)
	if is_instance_valid(ball):
		ball.restart_frozen = false
	_restart_taker = null
	_restart_option = null
	_restart_kind = ""
	restart_left = 0
	for p in all_players:
		if p.has_meta("restart_target"):
			p.remove_meta("restart_target")

func _stage_restart(kind: String,spot: Vector3,taker: Node3D) -> void:
	_clear_restart()
	var team := int(taker.team)
	var attack := float(GameManager.get_attack_dir_z(team))
	var side := 1.0 if spot.x>=0 else -1.0
	var width := float(GameManager.get_pitch_width())*0.5
	var length := float(GameManager.get_pitch_length())*0.5
	var choice := int(sheet.get("corner" if kind=="CORNER" else "free",0)) if team==0 else 0
	var target := Vector3(spot.x-side*4,0,spot.z-attack*2.5)
	if kind=="GOAL_KICK":
		side = -1.0 if team==0 else 1.0
		target = Vector3(side*width*0.55,0,spot.z+attack*6)
	elif kind=="THROW_IN":
		target = Vector3(spot.x-side*5,0,spot.z+attack*4)
	elif choice>1 or (kind=="CORNER" and choice==0):
		target = Vector3(side*(-2.0 if choice==3 else 2.0),0,attack*(length-3.8))
	if kind=="CORNER" and choice==1:
		target=Vector3(spot.x-side*3.2,0,spot.z-attack*3.8)
	target.x = clampf(target.x,1-width,width-1)
	target.z = clampf(target.z,1-length,length-1)
	var best := INF
	for mate in all_players:
		if mate==taker or mate.team!=team or mate.role=="GK" or mate.is_human:
			continue
		var cost: float = mate.position.distance_to(target)
		if (mate.role=="DEF")!=(kind=="GOAL_KICK"):
			cost += 6
		if cost<best:
			best = cost
			_restart_option = mate
	if _restart_option:
		_restart_option.position = target
		_restart_option.set_meta("restart_target",target)
	var mark := Vector3(spot.x,0,spot.z)
	var min_depth := maxf(float(MatchRules.markings(2*length).box.y)+0.5,length+spot.z*attack+6.5)
	var occupied: Array[Vector3] = [target]
	if kind=="FREE_KICK":
		_shape_wall(taker,mark,attack,length,width,occupied)
	elif kind=="CORNER":
		_corner_runs(taker,side,attack,length,choice,occupied)
	for p in all_players:
		p.velocity = Vector3.ZERO
		if p==taker or p==_restart_option or p in wall_players or p in corner_support:
			continue
		var opponent: bool = p.team!=team
		if kind=="FREE_KICK" and opponent and p.role=="GK" and not wall_players.is_empty():
			p.position=Vector3(clampf(mark.x*0.12,-1.0,1.0),0,attack*(length-0.65))
			occupied.append(p.position)
			continue
		var gap := 2.0 if kind=="THROW_IN" else (minf(9.15,width*0.52) if opponent else 3.0)
		var pos: Vector3 = p.position
		var keep_out := kind=="GOAL_KICK" and opponent
		if pos.distance_to(mark)<gap:
			var away := (pos-mark).normalized()
			if kind=="THROW_IN" or kind=="CORNER":
				away = Vector3(-side,0,-signf(spot.z)*0.7).normalized()
			elif kind=="GOAL_KICK" or away.is_zero_approx():
				away = Vector3(0,0,attack)
			pos = mark+away*gap
		for i in 16:
			if keep_out and length+pos.z*attack < min_depth:
				pos.z = attack*(min_depth-length)
			pos.x = clampf(pos.x,0.7-width,width-0.7)
			pos.z = clampf(pos.z,0.7-length,length-0.7)
			var clear := true
			for other in occupied:
				if other.distance_to(pos)<1.25:
					clear = false
					break
			if clear and pos.distance_to(mark)>=gap-0.01:
				break
			var angle := (i+1)*2.4
			pos = mark+Vector3(cos(angle),0,sin(angle))*(gap+1.4+0.2*i)
		p.position = pos
		occupied.append(pos)
	_restart_taker = taker
	_restart_kind = kind
	restart_left = 6.0 if taker.is_human else 0.85
	ball.restart_frozen = true
	var aim := mark.direction_to(target)
	if kind=="PENALTY":
		_restart_option=null
		var line := length-float(MatchRules.markings(length).box.y)-1.2
		var index:=0
		for actor in all_players:
			if actor==taker:
				continue
			if actor.role=="GK":
				actor.position=Vector3(0,0,(length-0.4)*GameManager.get_attack_dir_z(1-actor.team))
			else:
				actor.position=Vector3(((index%7)-3)*width*0.25,0,attack*(line-floori(index/7.0)*2.2))
				index+=1
	if kind=="FREE_KICK":
		aim=mark.direction_to(Vector3(0,0,attack*length))
	elif kind=="PENALTY":
		aim = Vector3(0,0,attack)
		_penalty_aim=penalty_direction(team,randf_range(0.44,0.98)*(-1 if randf()<0.5 else 1))
		_penalty_power=randf_range(1.12,1.58)
	elif kind=="THROW_IN":
		aim = Vector3(-side,0,0)
	taker.position = mark-aim*0.38
	taker._facing_dir = aim
	taker.rotation.y = atan2(-aim.x,-aim.z)
	if kind=="THROW_IN":
		taker.set_throw_pose(true)
		ball.position = taker.position+Vector3.UP*1.87+aim*0.1
	if taker.is_human and touch_controls:
		touch_controls.reset_input()
		touch_controls.set_has_ball(true)
		touch_controls._last_aim_dir = aim

func _restart_receiver(p: PlayerController,cmd: PlayerCommand) -> PlayerController:
	if not p.is_human or cmd.move_dir.length() <= 0.15:
		return _restart_option
	var best := _restart_option
	var score := 0.40
	for mate in all_players:
		if mate == p or mate.team != p.team:
			continue
		var route: Vector3 = (mate.position-ball.position).slide(Vector3.UP)
		var span := route.length()
		if span < 1.4 or span > (18.0 if _restart_kind=="THROW_IN" else 30.0):
			continue
		var fit := cmd.aim_dir.dot(route/span)-span*0.003
		if fit > score:
			score = fit
			best = mate
	return best


func _free_kick_aim(p:PlayerController) -> Vector3:
	# Compare both post lanes. A screened shot is worse than a short routine.
	var origin:=ball.position.slide(Vector3.UP)
	var goal_z:=float(GameManager.get_attack_dir_z(p.team))*GameManager.get_pitch_length()*0.5
	var best:=0.37
	var aim:=Vector3.ZERO
	for flank in [-2.4,2.4]:
		var target:=Vector3(flank,0,goal_z)
		var clearance:=3.0
		for defender in all_players:
			if defender.team==p.team:
				continue
			var point:Vector3=defender.position.slide(Vector3.UP)
			clearance=minf(clearance,point.distance_to(Geometry3D.get_closest_point_to_segment(point,origin,target)))
		var quality:=clearance-0.025*absf(target.x-origin.x)
		if quality>best:
			best=quality
			aim=origin.direction_to(target)
	return aim

func _play_restart(delta: float) -> void:
	var p := _restart_taker
	restart_left -= delta
	var cmd := PlayerCommand.new()
	if p.is_human and touch_controls:
		cmd = touch_controls.build_player_command(camera_rig)
	if _restart_kind=="PENALTY":
		if p.is_human:
			_aim_penalty(cmd,p.team)
		if restart_left>0 and not cmd.kick_shoot:
			return
		var aim_pen:=cmd.aim_dir if p.is_human else _penalty_aim
		var power:=cmd.shoot_power if cmd.kick_shoot else (1.24 if p.is_human else _penalty_power)
		if p.is_human and touch_controls:
			touch_controls.reset_input()
		_clear_restart()
		GameManager.is_match_active=true
		p._perform_shoot(aim_pen,power,0)
		return
	var receiver := _restart_receiver(p,cmd)
	if p.is_human:
		for mate in blue_players:
			mate.set_pass_target_highlighted(mate == receiver)
		if touch_controls:
			touch_controls.restart_receiver = receiver
	if _restart_kind == "KICKOFF" and not (cmd.kick_pass or cmd.kick_cross or cmd.kick_shoot):
		if p == human_player and cmd.move_dir.length() > 0.18 and (cmd.tackle or (restart_left < 4.65 and cmd.aim_dir.z * GameManager.get_attack_dir_z(p.team) > 0.25)):
			_clear_restart()
			p.apply_command(cmd,delta)
			return
		if p != human_player and human_player and human_player.team == p.team and touch_controls:
			var request := touch_controls.build_player_command(camera_rig)
			if request.kick_pass:
				receiver = human_player
				restart_left = 0
	if restart_left>0 and not (cmd.kick_pass or cmd.kick_cross or cmd.kick_shoot):
		return
	var kind := _restart_kind
	if kind=="FREE_KICK" and not p.is_human and not wall_players.is_empty():
		var opening:=_free_kick_aim(p)
		if not opening.is_zero_approx() or not receiver:
			cmd.aim_dir=opening if not opening.is_zero_approx() else p._facing_dir
			cmd.kick_shoot=true
			cmd.shoot_power=1.48
	var aim := p._facing_dir
	if receiver:
		aim = p.position.direction_to(receiver.position)
	if cmd.kick_shoot and not cmd.aim_dir.is_zero_approx():
		aim = cmd.aim_dir
	if kind == "KICKOFF":
		p.position = -aim*0.38
	p._facing_dir = aim
	p.rotation.y = atan2(-aim.x,-aim.z)
	_clear_restart()
	if kind=="THROW_IN":
		ball.position.x = signf(ball.position.x)*(GameManager.get_pitch_width()*0.5-0.36)
		if receiver:
			ball.deliver_lob(p,receiver,true)
		else:
			ball.kick(aim*9+Vector3.UP*3,p)
		p.passes_played += 1

	elif cmd.kick_shoot:
		p._perform_shoot(aim,cmd.shoot_power,cmd.curve_input)
	elif cmd.kick_cross or (kind=="CORNER" and not cmd.kick_pass and receiver and p.position.distance_to(receiver.position)>7):
		if receiver:
			ball.deliver_lob(p,receiver,false)
			p.passes_played += 1
		else:
			ball.kick(aim*16+Vector3.UP*8,p)
		p._strike_clip = "Shoot_Right"
		p._pro_clip = "Anim_Cross"
		p._strike_duration = 0.40
		p._strike_strength = 0.9
		p._kick_anim_timer = 0.4
		AudioManager.play_kick(1.05,"cross")
	else:
		p.pass_receiver = receiver
		p._perform_pass(aim)
		if receiver:
			ball.plan_reception(receiver,receiver.global_position)
	if p==human_player:
		human_shots = p.shot_attempts
		human_passes = p.passes_played
		if match_hud:
			match_hud.set_human_stats(human_goals_scored,human_shots,human_passes)
	GameManager.is_match_active = true


func _build_formation_specs(t_size: int, is_blue: bool) -> Array:
	var half_l: float = (float(GameManager.get_pitch_length()) if (GameManager != null and GameManager.has_method("get_pitch_length")) else MatchRules.PITCH_LENGTH) * 0.5
	var half_w: float = (float(GameManager.get_pitch_width()) if (GameManager != null and GameManager.has_method("get_pitch_width")) else MatchRules.PITCH_WIDTH) * 0.5
	var zs: float = 1.0 if is_blue else -1.0
	var specs: Array = [{"role": "GK", "sub_role": "GK", "pos": Vector3(0.0, 0.5, zs * (half_l - 2.2)), "human": false}]

	if t_size == 7:
		# 7v7: GK, LB, CB, RB, LM, RM, ST
		specs.append({"role": "DEF", "sub_role": "LB", "pos": Vector3(-half_w * 0.62, 0.5, zs * half_l * 0.60), "human": false})
		specs.append({"role": "DEF", "sub_role": "CB", "pos": Vector3(0.0, 0.5, zs * half_l * 0.66), "human": false})
		specs.append({"role": "DEF", "sub_role": "RB", "pos": Vector3(half_w * 0.62, 0.5, zs * half_l * 0.60), "human": false})
		specs.append({"role": "MID", "sub_role": "LM", "pos": Vector3(-half_w * 0.58, 0.5, zs * half_l * 0.30), "human": false})
		specs.append({"role": "MID", "sub_role": "RM", "pos": Vector3(half_w * 0.58, 0.5, zs * half_l * 0.30), "human": false})
		specs.append({"role": "FWD", "sub_role": "ST", "pos": Vector3(0.0, 0.5, zs * half_l * 0.13), "human": false})
	elif t_size == 11:
		# 11v11: GK, LB, LCB, RCB, RB, CDM, LCM, RCM, LW, RW, ST
		specs.append({"role": "DEF", "sub_role": "LB",  "pos": Vector3(-half_w * 0.72, 0.5, zs * half_l * 0.64), "human": false})
		specs.append({"role": "DEF", "sub_role": "LCB", "pos": Vector3(-half_w * 0.26, 0.5, zs * half_l * 0.68), "human": false})
		specs.append({"role": "DEF", "sub_role": "RCB", "pos": Vector3(half_w * 0.26, 0.5, zs * half_l * 0.68), "human": false})
		specs.append({"role": "DEF", "sub_role": "RB",  "pos": Vector3(half_w * 0.72, 0.5, zs * half_l * 0.64), "human": false})
		specs.append({"role": "MID", "sub_role": "CDM", "pos": Vector3(0.0, 0.5, zs * half_l * 0.46), "human": false})
		specs.append({"role": "MID", "sub_role": "LCM", "pos": Vector3(-half_w * 0.34, 0.5, zs * half_l * 0.32), "human": false})
		specs.append({"role": "MID", "sub_role": "RCM", "pos": Vector3(half_w * 0.34, 0.5, zs * half_l * 0.32), "human": false})
		specs.append({"role": "FWD", "sub_role": "LW",  "pos": Vector3(-half_w * 0.72, 0.5, zs * half_l * 0.16), "human": false})
		specs.append({"role": "FWD", "sub_role": "RW",  "pos": Vector3(half_w * 0.72, 0.5, zs * half_l * 0.16), "human": false})
		specs.append({"role": "FWD", "sub_role": "ST",  "pos": Vector3(0.0, 0.5, zs * half_l * 0.10), "human": false})
	else:
		# 5v5: GK, CB, LM, RM, ST
		specs.append({"role": "DEF", "sub_role": "CB", "pos": Vector3(0.0, 0.5, zs * 12.0), "human": false})
		specs.append({"role": "MID", "sub_role": "LM", "pos": Vector3(-5.5, 0.5, zs * 6.0), "human": false})
		specs.append({"role": "MID", "sub_role": "RM", "pos": Vector3(5.5, 0.5, zs * 6.0), "human": false})
		specs.append({"role": "FWD", "sub_role": "ST", "pos": Vector3(0.0, 0.5, zs * (2.5)), "human": false})
	if not is_blue:
		for spec in specs:
			spec.pos.x *= -1.0
	return specs

func _apply_slot_stats(p: Node3D, slot_idx: int, offline_attrs: Dictionary, is_offline_human: bool) -> void:
	if _is_online and NetworkManager != null and NetworkManager.slot_profiles.has(slot_idx):
		var prof: Variant = NetworkManager.slot_profiles[slot_idx]
		if prof is Dictionary:
			if prof.has("attributes"):
				var eff_attrs: Dictionary = ProfileManager.get_effective_attributes(prof) if (ProfileManager != null and ProfileManager.has_method("get_effective_attributes")) else prof["attributes"]
				p.set("stats", PlayerStats.from_dict(eff_attrs))
			if prof.has("appearance") and p.has_method("apply_appearance"):
				var dna: Dictionary = prof["appearance"].duplicate(true)
				dna["jersey_number"] = int(prof.get("jersey_number", 10))
				dna["jersey_name"] = prof.get("name", "")
				p.apply_appearance(dna)
	elif not _is_online and is_offline_human:
		if ProfileManager != null:
			var active_prof: Dictionary = EconomyGateway.match_profile()
			var eff_attrs: Dictionary = ProfileManager.get_effective_attributes(active_prof) if ProfileManager.has_method("get_effective_attributes") else offline_attrs
			if not eff_attrs.is_empty():
				p.set("stats", PlayerStats.from_dict(eff_attrs))
			if active_prof.has("appearance") and p.has_method("apply_appearance"):
				var dna: Dictionary = active_prof["appearance"].duplicate(true)
				dna["jersey_number"] = int(active_prof.get("jersey_number", 10))
				dna["jersey_name"] = active_prof.get("name", "")
				p.apply_appearance(dna)
		elif not offline_attrs.is_empty():
			p.set("stats", PlayerStats.from_dict(offline_attrs))

# Keep packed models alive only while constructing this roster.
var _spawn_models := {}

func _spawn_player(p_team: int, p_role: String, p_pos: Vector3, p_is_human: bool, p_name: String, slot_idx: int, peer_id: int) -> Node3D:
	if _player_scene == null:
		_player_scene = load("res://entities/player/Player.tscn") as PackedScene
	var p: Node3D = _player_scene.instantiate() as Node3D
	p.name = p_name
	p.set("team", p_team)
	p.set("kit_materials", team_materials[p_team])
	p.set("spawn_models",_spawn_models)
	p.set("role", p_role)
	p.set("is_human", p_is_human)
	p.set("ball_ref", ball)
	p.set("net_slot_id", slot_idx)
	p.set("peer_owner_id", peer_id)
	players_container.add_child(p)
	p_pos.y = 0.0
	p.global_position = p_pos
	kickoff_positions[p] = p_pos
	return p

func _setup_ai() -> void:
	blue_tactics = TeamTacticalBrain.new()
	blue_tactics.name = "BlueTacticalBrain"
	ai_container.add_child(blue_tactics)
	blue_tactics.setup(MatchRules.TEAM_BLUE, blue_players, red_players, ball)

	red_tactics = TeamTacticalBrain.new()
	red_tactics.name = "RedTacticalBrain"
	ai_container.add_child(red_tactics)
	red_tactics.setup(MatchRules.TEAM_RED, red_players, blue_players, ball)
	if not _is_online and not _is_boss_duel and not _is_practice:
		red_tactics.rival_style = ProfileManager.STYLES[ProfileManager.rival_index()]

	# Create a PlayerAIBrain for every slot so any online peer disconnect can instantly backfill to AI
	for slot_idx in range(all_players.size()):
		var p: Node3D = all_players[slot_idx]
		var tactics: TeamTacticalBrain = blue_tactics if int(p.get("team")) == MatchRules.TEAM_BLUE else red_tactics
		var brain: PlayerAIBrain = PlayerAIBrain.new()
		brain.name = "AI_" + p.name
		ai_container.add_child(brain)
		brain.setup(p, ball, tactics, slot_idx)
		slot_to_brain[slot_idx] = brain
		if not _is_online and p.get("is_human") != true:
			ai_brains.append(brain)

func _wire_ui_and_camera() -> void:
	if camera_rig != null:
		camera_rig.setup(human_player, ball)
	if touch_controls != null and camera_rig != null:
		touch_controls.camera_cycle_requested.connect(camera_rig.cycle_camera)
	if match_hud != null:
		if camera_rig != null:
			match_hud.camera_switch_pressed.connect(camera_rig.cycle_camera)
		match_hud.play_again_pressed.connect(_on_play_again)
		if match_hud.has_signal("replay_skip_pressed"):
			match_hud.replay_skip_pressed.connect(_stop_goal_replay)
		if match_hud.has_method("set_match_refs"):
			match_hud.set_match_refs(human_player, blue_players, red_players, ball)

const Metrics = preload("res://core/MatchMetrics.gd")
var metrics := Metrics.new()
var metrics_tick := 0

func _physics_process(delta: float) -> void:
	if _is_server and NetworkManager.lan_playing and not NetworkManager.guest_ready:
		_wait_guest+=delta
		if _wait_guest>25.0:
			NetworkManager.lan_notice="Guest loading timed out"
			NetworkManager.disconnect_match()
		return
	if _finished:
		if _is_online and _is_server:
			_tick_server_snapshot(delta)
		return
	if not _is_online and not _is_practice and is_instance_valid(ball) and not _goal_celebration_active:
		metrics_tick += 1
		metrics.sample(self,GameManager,metrics_tick)
	if is_instance_valid(_restart_taker):
		_play_restart(delta)
		return
	if _is_online and not NetworkManager.is_online():
		return
	if _is_online and not _is_server:
		_process_online_client(delta)
		return

	# Practice Mode brief goal/out-of-bounds reset pause
	if _practice_reset_timer > 0.0:
		_practice_reset_timer -= delta
		if _practice_reset_timer <= 0.0:
			if match_hud != null and match_hud.has_method("hide_banner"):
				match_hud.hide_banner()
			_reset_positions_for_kickoff()
		return

	if drill and drill.tick(delta):
		return
	# Set piece (Corner Kick / Goal Kick) brief pause & placement
	if _set_piece_timer > 0.0:
		_set_piece_timer -= delta
		if _set_piece_timer <= 0.0:
			_execute_pending_set_piece()
		return

	# Multi-Angle Instant Replay playback
	if _is_playing_replay:
		return

	# Freeze all human & AI movement during goal celebration (scorer still plays celebration anim)
	if _goal_celebration_active:
		if _is_online and _is_server:
			_tick_server_snapshot(delta)
		return

	# Record 20 Hz replay ring buffer during active offline play
	if not _is_online and not _is_practice and not _countdown_active and GameManager.is_match_active and not GameManager.is_penalty_shootout:
		_replay_rec_timer += delta
		if _replay_rec_timer >= REPLAY_SAMPLE_INTERVAL:
			_replay_rec_timer = 0.0
			_record_replay_frame()

	# Freeze movement and timer during 3-2-1 kickoff countdown
	if _countdown_active:
		_countdown_timer -= delta
		if _countdown_timer <= 0.0:
			_countdown_active = false
			_prepare_center_pass()
			if GameManager != null:
				GameManager.is_match_active = true
			if match_hud != null:
				match_hud.show_countdown("KICKOFF!", 0.6)
			if AudioManager != null and AudioManager.has_method("play_whistle"):
				AudioManager.play_whistle(false)
			if _is_boss_duel and EventBus.has_signal("match_event"):
				EventBus.match_event.emit("BOSS DUEL VS %s!" % _boss_name.to_upper(), Color(1.0, 0.75, 0.15))
		else:
			var sec: int = int(ceilf(_countdown_timer))
			if sec != _last_countdown_sec and sec >= 1:
				_last_countdown_sec = sec
				if match_hud != null:
					match_hud.show_countdown(str(sec), 0.0)
		if _is_online and _is_server:
			_tick_server_snapshot(delta)
		return

	if not _is_online:
		# Track live ball possession %
		if ball != null:
			var b_owner: Variant = ball.get("owner_player")
			if b_owner != null and is_instance_valid(b_owner):
				if int(b_owner.get("team")) == MatchRules.TEAM_BLUE:
					blue_possession_time += delta
				else:
					red_possession_time += delta
				if match_hud != null and match_hud.has_method("set_possession_pct"):
					match_hud.set_possession_pct(get_blue_possession_pct())

		# Penalty Shootout mode: only human kicker and Red GK act
		if GameManager != null and GameManager.get("is_penalty_shootout") == true:
			_process_penalty_shootout(delta)
			return

		# Offline mode: 1 human + 9 AI bots
		if human_player != null and is_instance_valid(human_player) and touch_controls != null:
			var human_cmd: PlayerCommand = touch_controls.build_player_command(camera_rig)
			_apply_human_context(human_cmd, human_player)
			_update_pass_target_highlight(human_cmd.aim_dir)
			if human_player.has_method("apply_command"):
				var prior_shots: int = human_player.shot_attempts
				var prior_passes: int = human_player.passes_played
				if _is_practice:
					human_player.apply_command(human_cmd,delta)
				else:
					_step_bots(ai_brains,delta,human_cmd)
				if prior_shots != human_player.shot_attempts or prior_passes != human_player.passes_played:
					human_shots += human_player.shot_attempts - prior_shots
					human_passes += human_player.passes_played - prior_passes
					if match_hud != null:
						match_hud.set_human_stats(human_goals_scored, human_shots, human_passes)
					if human_passes == 3 and prior_passes != human_player.passes_played:
						human_player.ignite_on_fire(12.0)
				if drill and GameManager.drill==2 and not drill.attempt and human_player.shot_attempts>drill.baseline:
					drill.tick(0)

		if _is_practice or not is_instance_valid(human_player) or touch_controls == null:
			_step_bots(ai_brains,delta)
	else:
		# Online authoritative server/host
		_backfills.clear()
		for slot_idx in range(all_players.size()):
			var p: Node3D = all_players[slot_idx]
			if p == null or not is_instance_valid(p) or not p.has_method("apply_command"):
				continue
			var peer_id: int = int(p.get("peer_owner_id"))
			if peer_id == 1 and touch_controls != null and not DisplayServer.get_name() == "headless":
				var host_cmd: PlayerCommand = touch_controls.build_player_command(camera_rig)
				_apply_human_context(host_cmd, p)
				p.apply_command(host_cmd, delta)
			elif peer_id > 1 and NetworkManager != null:
				var cmd_dict: Variant = NetworkManager.pending_inputs.get(peer_id, null)
				if NetworkManager.lan_duel and Time.get_ticks_msec()-NetworkManager.input_time>350:
					cmd_dict=null
				var peer_cmd: PlayerCommand = _dict_to_command(cmd_dict)
				peer_cmd.move_dir=peer_cmd.move_dir.limit_length(1.0)
				p.apply_command(peer_cmd, delta)
			else:
				var brain: PlayerAIBrain = slot_to_brain.get(slot_idx, null)
				if brain != null:
					_backfills.append(brain)
		_step_bots(_backfills,delta)
		_tick_server_snapshot(delta)

var _participants: Array[PlayerController] = []
var _tie_team := 0
var _contacts: Array[PlayerController] = []

func _nearer_contact(a: PlayerController, b: PlayerController) -> bool:
	if a.contact_distance != b.contact_distance:
		return a.contact_distance < b.contact_distance
	if a.team != b.team:
		return a.team == _tie_team
	return a.net_slot_id < b.net_slot_id

func _commit_players(players: Array, delta: float) -> void:
	# Separation and steering have read the same pre-move transforms.
	var flat_bounds := Vector2(GameManager.get_pitch_width(),GameManager.get_pitch_length()) * 0.5 - Vector2.ONE
	_contacts.clear()
	var ball_position := ball.global_position
	for actor in players:
		actor.commit_motion(delta,flat_bounds)
		var offset: Vector3 = actor.global_position-ball_position
		actor.contact_distance = offset.x*offset.x + offset.z*offset.z
		if actor.needs_contact():
			_contacts.append(actor)
	_contacts.sort_custom(_nearer_contact)
	for actor in _contacts:
		actor.commit_contact(delta)
	_tie_team = 1-_tie_team


var _positions := PackedVector2Array()

func _collect_neighbours() -> void:
	# Preserve roster order in each list and evaluate both directions on one snapshot.
	_positions.resize(all_players.size())
	for i in all_players.size():
		var actor: PlayerController = all_players[i]
		var pos := actor.global_position
		_positions[i] = Vector2(pos.x,pos.z)
		actor.close_players.clear()
		for j in i:
			if _positions[j].distance_squared_to(_positions[i]) < 0.85*0.85:
				var other: PlayerController = all_players[j]
				actor.close_players.append(other)
				other.close_players.append(actor)


var probe_enabled := false
var probe_us := PackedInt64Array([0,0,0,0])

func _step_bots(brains: Array, delta: float, local_cmd: PlayerCommand = null) -> void:
	var started := Time.get_ticks_usec() if probe_enabled else 0
	_bot_commands.resize(brains.size())
	for i in brains.size():
		_bot_commands[i] = brains[i].compute_command(delta)
	if not _is_online and not _is_practice:
		var decided := Time.get_ticks_usec() if probe_enabled else 0
		_collect_neighbours()
		_participants.clear()
		if local_cmd != null:
			human_player.apply_command(local_cmd,delta,true,true)
			_participants.append(human_player)
		for i in brains.size():
			var actor: PlayerController = brains[i].player_ref
			actor.apply_command(_bot_commands[i],delta,true,true)
			_participants.append(actor)
		var steered := Time.get_ticks_usec() if probe_enabled else 0
		_commit_players(_participants,delta)
		if probe_enabled:
			probe_us[0] += decided-started
			probe_us[1] += steered-decided
			probe_us[2] += Time.get_ticks_usec()-steered
			probe_us[3] += 1
		return
	for i in brains.size():
		var index := brains.size()-1-i if _reverse_order else i
		brains[index].player_ref.apply_command(_bot_commands[index],delta)
	_reverse_order = not _reverse_order


func _process_online_client(delta: float) -> void:
	_input_send_timer -= delta
	if _input_send_timer <= 0.0:
		_input_send_timer += INPUT_SEND_INTERVAL
		if touch_controls != null and NetworkManager != null:
			var cmd: PlayerCommand = touch_controls.build_player_command(camera_rig)
			_apply_human_context(cmd, human_player)
			var cmd_dict: Dictionary = {
				"mx": cmd.move_dir.x,
				"my": cmd.move_dir.y,
				"sp": cmd.sprint,
				"kp": cmd.kick_pass,
				"kc": cmd.kick_cross,
				"ks": cmd.kick_shoot,
				"spw": cmd.shoot_power,
				"tk": cmd.tackle,
				"cp": cmd.call_pass,
				"sd": cmd.skill_dash,
				"cv": cmd.curve_input,
				"ax": cmd.aim_dir.x,
				"az": cmd.aim_dir.z
			}
			NetworkManager.submit_client_input.rpc_id(1, cmd_dict)

func _apply_human_context(cmd: PlayerCommand, player: Node3D) -> void:
	if player == null or not is_instance_valid(player):
		return
	var owns_ball: bool = (ball != null and ball.get("owner_player") == player)
	if touch_controls != null and touch_controls.has_method("set_has_ball"):
		touch_controls.set_has_ball(owns_ball)
	if cmd.kick_pass and not owns_ball:
		cmd.call_pass = true
		if not _is_online and ball and ball.intended_receiver == player and cmd.move_dir.length()>0.35 and ball.position.distance_squared_to(player.position)<16:
			player.queue_first_pass(cmd.aim_dir)
			cmd.call_pass = false
		# Calling for an incoming pass must not also start a return kick.
		if not _is_online and ball and (ball.owner_player != null or ball.intended_receiver == player):
			cmd.kick_pass = false
	if cmd.tackle and owns_ball:
		cmd.skill_dash = true
		cmd.tackle = false
		cmd.call_pass = false
	# Movement controls aim. Never add sidespin from the same stick.
	if _is_online or not cmd.kick_shoot:
		cmd.curve_input = 0.0
		cmd.chip_shot = false
	if _is_online:
		cmd.through_pass = false

func _update_pass_target_highlight(aim_dir: Vector3) -> void:
	var target: Node3D = null
	if ball != null and human_player != null and is_instance_valid(human_player):
		if ball.get("owner_player") == human_player and human_player.has_method("find_best_pass_target"):
			target = human_player.find_best_pass_target(aim_dir)
	for p in blue_players:
		if p != null and is_instance_valid(p) and p != human_player and p.has_method("set_pass_target_highlighted"):
			p.set_pass_target_highlighted(p == target)

func _tick_server_snapshot(delta: float) -> void:
	_snapshot_timer -= delta
	if _snapshot_timer > 0.0:
		return
	_snapshot_timer += SNAPSHOT_INTERVAL
	if NetworkManager == null:
		return

	var p_states: Array = []
	for p in all_players:
		if p != null and p.has_method("get_net_state"):
			p_states.append(p.get_net_state())
		else:
			p_states.append({})

	var snapshot: Dictionary = {
		"b": ball.get_net_state() if (ball != null and ball.has_method("get_net_state")) else {},
		"p": p_states,
		"sb": GameManager.score_blue if GameManager != null else 0,
		"sr": GameManager.score_red if GameManager != null else 0,
		"t": GameManager.match_time_left if GameManager != null else 0.0,
		"h": GameManager.current_half if GameManager != null else 1,
		"act": GameManager.is_match_active if GameManager != null else false,
		"cd": ceili(_countdown_timer) if _countdown_active else 0,
		"end": (GameManager != null and not GameManager.is_match_active and GameManager.match_time_left <= 0.0)
	}
	NetworkManager.receive_world_snapshot.rpc(snapshot)

func _on_world_snapshot_received(snapshot: Dictionary) -> void:
	if _is_server:
		return
	if ball != null and ball.has_method("apply_net_state") and snapshot.has("b"):
		ball.apply_net_state(snapshot["b"])
		if NetworkManager.lan_duel:
			var holder := int(snapshot.b.get("o",-1))
			ball.owner_player=all_players[holder] if holder>=0 and holder<all_players.size() else null
			var count := int(snapshot.get("cd",0))
			if count!=_last_countdown_sec:
				_last_countdown_sec=count
				if match_hud:
					match_hud.show_countdown(str(count) if count>0 else "KICKOFF!",0.0 if count>0 else 0.6)

	var p_states: Array = snapshot.get("p", [])
	for i in range(mini(p_states.size(), all_players.size())):
		var p: Node3D = all_players[i]
		if p != null and p.has_method("apply_net_state"):
			p.apply_net_state(p_states[i])

	if GameManager != null:
		var sb: int = int(snapshot.get("sb", GameManager.score_blue))
		var sr: int = int(snapshot.get("sr", GameManager.score_red))
		var t: float = float(snapshot.get("t", GameManager.match_time_left))
		var h: int = int(snapshot.get("h", GameManager.current_half))
		var act: bool = bool(snapshot.get("act", GameManager.is_match_active))
		var ended: bool = bool(snapshot.get("end", false))
		if GameManager.has_method("apply_net_match_state"):
			GameManager.apply_net_match_state(sb, sr, t, h, act, ended)
		else:
			GameManager.score_blue = sb
			GameManager.score_red = sr
			GameManager.match_time_left = t
			GameManager.current_half = h
			if EventBus.has_signal("match_time_updated"):
				EventBus.match_time_updated.emit(GameManager.match_time_left, GameManager.current_half)

func _resume_control(slot:int,id:int) -> void:
	all_players[slot].peer_owner_id=id
	all_players[slot].is_human=true

func _on_peer_bot_backfill(slot_idx: int) -> void:
	if slot_idx >= 0 and slot_idx < all_players.size():
		var p: Node3D = all_players[slot_idx]
		if p != null and is_instance_valid(p):
			p.set("peer_owner_id", 0)
			p.set("is_human", false)

func _dict_to_command(d: Variant) -> PlayerCommand:
	var cmd: PlayerCommand = PlayerCommand.new()
	cmd.move_dir = Vector2.ZERO
	cmd.sprint = false
	cmd.kick_pass = false
	cmd.kick_shoot = false
	cmd.tackle = false
	cmd.call_pass = false
	cmd.aim_dir = Vector3(0.0, 0.0, -1.0)
	cmd.shoot_power = 1.0
	cmd.skill_dash = false
	cmd.curve_input = 0.0
	if not (d is Dictionary):
		return cmd

	var dict: Dictionary = d as Dictionary
	cmd.move_dir = Vector2(float(dict.get("mx", 0.0)), float(dict.get("my", 0.0)))
	cmd.sprint = bool(dict.get("sp", false))
	cmd.kick_pass = bool(dict.get("kp", false))
	cmd.kick_cross = bool(dict.get("kc", false))
	cmd.kick_shoot = bool(dict.get("ks", false))
	cmd.shoot_power = float(dict.get("spw", 1.0))
	cmd.tackle = bool(dict.get("tk", false))
	cmd.call_pass = bool(dict.get("cp", false))
	cmd.skill_dash = bool(dict.get("sd", false))
	cmd.curve_input = float(dict.get("cv", 0.0))
	cmd.aim_dir = Vector3(float(dict.get("ax", 0.0)), 0.0, float(dict.get("az", -1.0)))
	# A network sample lasts multiple physics frames. Retain axes, consume taps once.
	for action in ["kp", "kc", "ks", "tk", "cp", "sd"]:
		dict.erase(action)
	return cmd

func _reset_positions_for_kickoff() -> void:
	if not _is_server or _finished:
		return
	_clear_restart()
	_pending_set_piece.clear()
	_set_piece_timer = 0
	var cur_frame: int = Engine.get_physics_frames()
	# A goal ending in this frame is a distinct reset, even after a previous countdown.
	if cur_frame == _last_kickoff_frame and not _goal_celebration_active:
		return
	_last_kickoff_frame = cur_frame
	if _kickoff_half != GameManager.current_half:
		_kickoff_half = GameManager.current_half
		_kickoff_team = 1-_opening_team if _kickoff_half==2 else _opening_team
	_stop_goal_replay()
	for brain in ai_brains:
		brain.reset_steering()
	if _is_online:
		NetworkManager.pending_inputs.clear()
	_replay_buffer.clear()
	_replay_rec_timer = 0.0
	if touch_controls != null:
		touch_controls.reset_input()
	_goal_celebration_active = false
	if GameManager != null and GameManager.get("is_penalty_shootout") == true:
		_setup_penalty_round()
		return
	if ball != null and ball.has_method("reset_to_center"):
		ball.reset_to_center()
	var half_sign: float = 1.0
	if GameManager != null and GameManager.has_method("get_attack_dir_z"):
		half_sign = -float(GameManager.get_attack_dir_z(MatchRules.TEAM_BLUE))
	_center_player = null
	var preferred: bool = not _is_online and is_instance_valid(human_player) and human_player.team == _kickoff_team and human_player.role == "FWD"
	var starters:Array=blue_players if _kickoff_team==0 else red_players
	var fallback:Variant=starters.back() if not starters.is_empty() else null
	for candidate in starters:
		if candidate.get_meta("sub_role",candidate.role) in ["ST","FWD"]:
			fallback=candidate
			break
	for p in kickoff_positions.keys():
		if p != null and is_instance_valid(p):
			var base_pos: Vector3 = kickoff_positions[p]
			var target_pos: Vector3 = Vector3(base_pos.x * half_sign, base_pos.y, base_pos.z * half_sign)
			var p_team: int = int(p.get("team"))
			if not _is_practice and p_team == _kickoff_team and _center_player == null and (p == human_player if preferred else p==fallback):
				var team_side: float = half_sign if p_team == MatchRules.TEAM_BLUE else -half_sign
				target_pos = Vector3(0.0, 0.0, (0.85 if _is_online else 0.38) * team_side)
				_center_player = p
			elif not _is_practice and p_team != _kickoff_team:
				var clearance: float = MatchRules.markings(GameManager.get_pitch_length()).circle + 0.35
				var flat_dist: float = Vector2(target_pos.x, target_pos.z).length()
				if flat_dist < clearance:
					var push_z: float = (half_sign if p_team == MatchRules.TEAM_BLUE else -half_sign) * clearance
					target_pos.z = push_z
			p.global_position = target_pos
			if p is PlayerController:
				p.reset_for_kickoff()
	_stage_center_pair()
	_start_kickoff_countdown()

func _start_kickoff_countdown() -> void:
	if _is_practice:
		if drill:
			drill.prepare()
		_countdown_active = false
		if GameManager != null:
			GameManager.is_match_active = true
		return
	_countdown_active = true
	_countdown_timer = 3.0
	_last_countdown_sec = 3
	if GameManager != null:
		GameManager.is_match_active = false
	if match_hud != null:
		match_hud.show_countdown("3", 0.0)

var _penalty_aim := Vector3.ZERO
var _penalty_power := 1.0
var _keeper_guess := 0.0

func _setup_penalty_round() -> void:
	_countdown_active = false
	_penalty_shot_taken = false
	_penalty_resolve_timer = 0.0
	_penalty_kicker_scored = false
	penalty_axis=0.0
	if match_hud != null and match_hud.has_method("hide_banner"):
		match_hud.hide_banner()

	var kicker_team: int = int(GameManager.get("penalty_kicker_team")) if GameManager != null else MatchRules.TEAM_BLUE
	var is_blue_turn: bool = (kicker_team == MatchRules.TEAM_BLUE)
	var direction := float(GameManager.get_attack_dir_z(kicker_team))
	var half_length := float(GameManager.get_pitch_length())*0.5
	var spot_z := direction*(half_length-float(MatchRules.markings(half_length*2).spot))
	ball.reset_to_center()
	ball.position.z = spot_z
	if touch_controls!=null:
		touch_controls.reset_input()
		touch_controls._last_aim_dir = Vector3(0,0,direction)
	for brain in ai_brains:
		brain.reset_steering()
	var squad := blue_players if is_blue_turn else red_players
	var kicker: Node3D = human_player if is_blue_turn and human_player!=null else squad.back()
	# Choose once per attempt, with identical placement and power ranges for both sides.
	# The keeper commits independently, before the strike direction is available.
	_keeper_guess = 0.0 if randf()<0.32 else (-1.65 if randf()<0.5 else 1.65)
	var corner := -1.0 if randf()<0.5 else 1.0
	var placement := randf_range(1.05,2.95)
	_penalty_power = randf_range(1.12,1.58)
	_penalty_aim = ball.position.direction_to(Vector3(corner*placement,ball.position.y,direction*half_length))
	var idx: int = 0
	for p in all_players:
		if p == null or not is_instance_valid(p):
			continue
		p.reset_for_kickoff()
		if p==kicker:
			p.position = Vector3(0,0,spot_z-direction*0.38)
		elif p.team!=kicker_team and p.role=="GK":
			p.position = Vector3(0,0,direction*(half_length-0.8))
		else:
			var angle: float = float(idx) * (TAU / maxf(1.0, float(all_players.size() - 2)))
			p.global_position = Vector3(cos(angle) * 3.5, 0.5, sin(angle) * 2.0)
			idx += 1

	if GameManager != null:
		GameManager.is_match_active = true

func _process_penalty_shootout(delta: float) -> void:
	var kicker_team: int = int(GameManager.get("penalty_kicker_team")) if GameManager != null else MatchRules.TEAM_BLUE
	var is_blue_turn: bool = (kicker_team == MatchRules.TEAM_BLUE)
	var squad := blue_players if is_blue_turn else red_players
	var kicker: Node3D = human_player if is_blue_turn and human_player!=null else squad.back()
	var defense := red_players if is_blue_turn else blue_players
	var keeper: Node3D = defense.front()
	var before: int = ball.strike_id
	if not _penalty_shot_taken:
		var cmd := PlayerCommand.new()
		if kicker==human_player:
			cmd = touch_controls.build_player_command(camera_rig)
			_aim_penalty(cmd,kicker_team)
			cmd.kick_shoot = cmd.kick_shoot or cmd.kick_pass
			cmd.kick_pass = false
			cmd.kick_cross = false
			cmd.move_dir = Vector2.ZERO
		else:
			cmd.aim_dir = _penalty_aim
			cmd.kick_shoot = true
			cmd.shoot_power = _penalty_power
		kicker.apply_command(cmd,delta)
		if ball.strike_id!=before:
			if _keeper_guess!=0:
				keeper.trigger_gk_dive(_keeper_guess,1.05)
			_penalty_shot_taken = true
			_penalty_resolve_timer = 2.2
	if _penalty_shot_taken:
		if not ball.goal_locked and ball.owner_player!=keeper:
			keeper.apply_command(slot_to_brain[keeper.net_slot_id].compute_command(delta),delta)
		_penalty_resolve_timer -= delta
		if _penalty_resolve_timer <= 0.0:
			_penalty_shot_taken = false
			var finished: bool = false
			if GameManager != null and GameManager.has_method("record_penalty_kick"):
				var res: Dictionary = GameManager.record_penalty_kick(kicker_team, _penalty_kicker_scored)
				finished = bool(res.get("finished", false))
			if not finished:
				_setup_penalty_round()

func _exit_tree() -> void:
	if not _lan_settings.is_empty():
		for key in _lan_settings:
			GameManager.set(key,_lan_settings[key])
		GameManager.is_match_active=false
		if EventBus.net_disconnected.is_connected(_lan_lost):
			EventBus.net_disconnected.disconnect(_lan_lost)
		NetworkManager.disconnect_match()
	GameManager.replay_active = false
	if _previous_format != 0:
		GameManager.team_size = _previous_format
		GameManager.ai_difficulty = _previous_difficulty
	GameManager.match_speed = 1.0
	Engine.time_scale = 1.0

func _play_network_celebration(slot: int, style: String) -> void:
	if _is_online and slot >= 0 and slot < all_players.size() and is_instance_valid(all_players[slot]):
		all_players[slot].trigger_celebration(1.4, style)


func _celebrate_goal(scorer:PlayerController) -> void:
	scorer.trigger_celebration(1.4)
	if _is_practice or _is_online or GameManager.graphics_level<=GameManager.Graphics.LITE:
		return
	var squad:Array=blue_players if scorer.team==0 else red_players
	var mates:=squad.filter(func(p): return p!=scorer and p.role!="GK")
	mates.sort_custom(func(a,b): return a.position.distance_squared_to(scorer.position)<b.position.distance_squared_to(scorer.position))
	var limit:=1 if GameManager.graphics_level==GameManager.Graphics.LOW else 3
	for i in mini(limit,mates.size()):
		var mate:PlayerController=mates[i]
		mate.trigger_celebration(1.0+i*0.16,"TeamCheer")

func _on_goal_scored(scoring_team: int) -> void:
	if _finished:
		return
	if drill:
		drill.finish_attempt(scoring_team==MatchRules.TEAM_BLUE)
	if GameManager != null and GameManager.get("is_penalty_shootout") == true:
		var kicker_team: int = int(GameManager.get("penalty_kicker_team"))
		if scoring_team == kicker_team:
			_penalty_kicker_scored = true
			_penalty_shot_taken = true
			_penalty_resolve_timer = 0.8
		return
	if AudioManager != null and AudioManager.has_method("play_goal_cheer"):
		AudioManager.play_goal_cheer()
	_goal_celebration_active = true
	_kickoff_team = MatchRules.TEAM_RED if scoring_team == MatchRules.TEAM_BLUE else MatchRules.TEAM_BLUE
	if AudioManager != null and AudioManager.has_method("vibrate_haptic"):
		AudioManager.vibrate_haptic(60)
	if camera_rig != null and camera_rig.has_method("add_shake"):
		camera_rig.add_shake(0.35, 0.3)
	if camera_rig != null and camera_rig.has_method("trigger_goal_zoom"):
		camera_rig.trigger_goal_zoom(1.1)
	if ball != null:
		var scorer: Variant = ball.get("last_touch_player")
		if scorer != null and is_instance_valid(scorer) and scorer.has_method("trigger_celebration") and scorer.team == scoring_team:
			if _is_online:
				if _is_server and NetworkManager.is_online():
					var slot := int(scorer.net_slot_id)
					var style := str(NetworkManager.slot_profiles.get(slot, {}).get("celebration", "SiuJump"))
					NetworkManager.receive_celebration.rpc(slot, style)
			elif not _is_practice and GameManager.is_match_active and _replay_buffer.size() >= 6:
				_celebrating_player = scorer
			else:
				_celebrate_goal(scorer)
	if not _is_online and get_tree() != null:
		Engine.time_scale = 0.35
		get_tree().create_timer(0.65, true, false, true).timeout.connect(apply_game_speed)
	if ball != null and EventBus.has_signal("match_event"):
		var kmh: int = int(ball.get("last_goal_speed_kmh"))
		if kmh > 0:
			if kmh >= 90:
				EventBus.match_event.emit("âš¡ %d KM/H ROCKET!" % kmh, Color(1.0, 0.72, 0.15))
			else:
				EventBus.match_event.emit("âš½ %d KM/H FINISH!" % kmh, Color(0.32, 0.95, 0.62))
	if not _is_online and not _is_practice and GameManager.is_match_active and _replay_buffer.size() >= 6:
		_start_goal_replay(scoring_team)
	if scoring_team == MatchRules.TEAM_BLUE and ball != null and human_player != null:
		if ball.get("last_touch_player") == human_player:
			human_goals_scored += 1
			if match_hud != null and match_hud.has_method("set_human_stats"):
				match_hud.set_human_stats(human_goals_scored, human_shots, human_passes)
			if human_goals_scored == 2 and human_player.has_method("ignite_on_fire"):
				human_player.ignite_on_fire(12.0)
			if human_goals_scored == 3 and EventBus.has_signal("match_event"):
				EventBus.match_event.emit("HAT-TRICK!", Color(1.0, 0.85, 0.2))
	if _is_practice:
		if GameManager != null:
			GameManager.is_match_active = false
		_practice_reset_timer = 1.1

func _record_replay_frame() -> void:
	_replay_buffer.append(Replay.capture(self))
	if _replay_buffer.size() > REPLAY_MAX_FRAMES:
		_replay_buffer.pop_front()

func bookmark_frames() -> Array:
	var samples := []
	for frame in _replay_playback_frames:
		var points := [roundi(frame.b.x*100),roundi(frame.b.z*100)]
		for actor in frame.actors:
			var pos: Vector3 = actor[0].origin
			points.append(roundi(pos.x*100))
			points.append(roundi(pos.z*100))
		samples.append(points)
	return samples


func _start_goal_replay(scoring_team: int) -> void:
	_is_playing_replay = true
	_record_replay_frame()
	_replay_playback_frames = _replay_buffer.duplicate()
	GameManager.replay_active = true
	replay = Replay.new()
	replay.start(self,_replay_playback_frames,REPLAY_SAMPLE_INTERVAL)
	if match_hud != null and match_hud.has_method("show_replay_controls"):
		var rdata: Dictionary = {
			"scoring_team": scoring_team,
			"speed_kmh": int(ball.get("last_goal_speed_kmh")) if ball != null else 0,
			"frames": _replay_playback_frames.size(),
			"samples": bookmark_frames(),
			"width": GameManager.get_pitch_width(),
			"length": GameManager.get_pitch_length(),
			"opponent": "Boss duel" if _is_boss_duel else ProfileManager.rival_name()
		}
		match_hud.show_replay_controls(true, rdata)

func _process(delta: float) -> void:
	if not _is_playing_replay or replay.paused:
		return
	replay.time += delta * replay.speed
	if replay.time >= replay.duration:
		if replay.loop:
			replay.time = fmod(replay.time,replay.duration)
		else:
			_stop_goal_replay()
			return
	replay.draw_frame(self)
	match_hud._replay_bar.sync()

func _stop_goal_replay() -> void:
	if not _is_playing_replay:
		return
	_is_playing_replay = false
	GameManager.replay_active = false
	replay.finish(self)
	replay = null
	if is_instance_valid(_celebrating_player):
		_celebrate_goal(_celebrating_player)
		_celebrating_player = null
	_replay_playback_frames.clear()
	if match_hud != null and match_hud.has_method("show_replay_controls"):
		match_hud.show_replay_controls(false)

var fouls := [0,0]
var yellows := [0,0]
var reds := [0,0]
var dismissed: Array[PlayerController] = []
var pending_red: PlayerController

func _dismiss(p:PlayerController) -> void:
	var squad: Array=blue_players if p.team==0 else red_players
	squad.erase(p)
	all_players.erase(p)
	kickoff_positions.erase(p)
	ai_brains.erase(slot_to_brain.get(p.net_slot_id))
	dismissed.append(p)
	_replay_buffer.clear()
	p.hide()
	p.process_mode=Node.PROCESS_MODE_DISABLED
	p.set_deferred("collision_layer",0)
	p.set_deferred("collision_mask",0)
	if p==human_player:
		p.is_human=false
		human_player=squad.back()
		human_player.is_human=true
		ai_brains.erase(slot_to_brain.get(human_player.net_slot_id))
		human_player.apply_visual_setup()
		camera_rig.setup(human_player,ball)
		match_hud.set_match_refs(human_player,blue_players,red_players,ball)
		touch_controls.reset_input()
	for tactics in [blue_tactics,red_tactics]:
		tactics.pass_request_target=null
		tactics.runner=null
		tactics.support=null
		tactics.cover=null
		tactics.marker=null
		tactics.threat=null

func _on_foul_committed(fouler: Node3D, victim_team: int, spot: Vector3, reckless: bool) -> void:
	if _finished or not _is_server or _is_practice or _is_online or _is_boss_duel or _set_piece_timer>0 or is_instance_valid(_restart_taker) or not GameManager.is_match_active or GameManager.is_penalty_shootout:
		return
	if not all_players.has(fouler) or fouler.team==victim_team:
		return
	var team:int=fouler.team
	var squad:Array=blue_players if team==0 else red_players
	var count:=int(fouler.get_meta("offences",0))+1
	fouler.set_meta("offences",count)
	fouls[team]+=1
	var card := "FOUL"
	var tint := Color.WHITE
	var length:=float(GameManager.get_pitch_length())
	var attack:=float(GameManager.get_attack_dir_z(victim_team))
	var box:Vector2=MatchRules.markings(length).box
	var depth:=length*0.5-spot.z*attack
	var penalty:=depth>=0 and depth<=box.y and absf(spot.x)<=box.x*0.5
	var last_man:=reckless and depth>0 and depth<box.y+3 and absf(spot.x)<3.5
	for defender in squad:
		if defender!=fouler and defender.role!="GK" and (defender.position.z-spot.z)*attack>0 and absf(defender.position.x-spot.x)<4:
			last_man=false
	var caution:=reckless or count%3==0
	if caution and not last_man:
		yellows[team]+=1
		card="YELLOW"
		tint=Color("ffdf44")
		fouler.set_meta("cautions",int(fouler.get_meta("cautions",0))+1)
	if last_man or int(fouler.get_meta("cautions",0))>=2:
		if squad.size()>2 and fouler.role!="GK":
			pending_red=fouler
			reds[team]+=1
			card="RED" if last_man else "2ND YELLOW / RED"
			tint=Color("ff5353")
	AudioManager.play_whistle(true)
	var label: String=str(fouler.get_meta("sub_role",fouler.role))
	EventBus.match_event.emit("%s %s  /  %s  /  %s" % ["BLUE" if team==0 else "RED",label,card,"PENALTY" if penalty else "FREE KICK"],tint)
	var half_w: float = (float(GameManager.get_pitch_width()) if (GameManager != null and GameManager.has_method("get_pitch_width")) else MatchRules.PITCH_WIDTH) * 0.5
	var half_l: float = (float(GameManager.get_pitch_length()) if (GameManager != null and GameManager.has_method("get_pitch_length")) else MatchRules.PITCH_LENGTH) * 0.5
	var clamped_spot: Vector3 = Vector3(clampf(spot.x, -half_w + 1.5, half_w - 1.5), BallController.BALL_RADIUS, clampf(spot.z, -half_l + 2.0, half_l - 2.0))
	if GameManager != null:
		GameManager.is_match_active = false
	ball.restart_frozen = true
	if penalty:
		clamped_spot=Vector3(0,BallController.BALL_RADIUS,attack*(length*0.5-MatchRules.markings(length).spot))
	_pending_set_piece={"type":"PENALTY" if penalty else "FREE_KICK","team":victim_team,"spot":clamped_spot}
	_set_piece_timer=1.55

func _on_set_piece_triggered(piece_type: String, team: int, spot: Vector3) -> void:
	if _finished or _set_piece_timer>0 or is_instance_valid(_restart_taker):
		return
	if GameManager.is_penalty_shootout:
		_penalty_resolve_timer = 0.1
		return
	if drill:
		drill.finish_attempt(false)
	if not _is_server:
		return
	if _is_practice:
		if EventBus.has_signal("match_event"):
			EventBus.match_event.emit("OUT OF BOUNDS", Color(0.95, 0.85, 0.35))
		if GameManager != null:
			GameManager.is_match_active = false
		_practice_reset_timer = 0.7
		return
	var callout: String = {"CORNER":"CORNER KICK!","THROW_IN":"THROW-IN!"}.get(piece_type,"GOAL KICK!")
	if EventBus.has_signal("match_event"):
		EventBus.match_event.emit(callout, Color(0.32, 0.95, 0.62))
	if GameManager != null:
		GameManager.is_match_active = false
	ball.restart_frozen = true
	_pending_set_piece = {"type": piece_type, "team": team, "spot": spot}
	_set_piece_timer = 0.85

func _execute_pending_set_piece() -> void:
	if _finished:
		return
	_clear_restart()
	if _pending_set_piece.is_empty():
		if GameManager != null:
			GameManager.is_match_active = true
		return
	if pending_red:
		_dismiss(pending_red)
		pending_red=null
	var piece_type: String = str(_pending_set_piece.get("type", "GOAL_KICK"))
	var team: int = int(_pending_set_piece.get("team", MatchRules.TEAM_BLUE))
	var spot: Vector3 = _pending_set_piece.get("spot", Vector3.ZERO)
	_pending_set_piece.clear()

	if ball != null:
		ball.reset_to_center()
		ball.set("goal_locked", false)
		ball.set("owner_player", null)
		ball.set("velocity", Vector3.ZERO)
		ball.global_position = Vector3(spot.x, BallController.BALL_RADIUS, spot.z)

	var team_list: Array = blue_players if team == MatchRules.TEAM_BLUE else red_players
	var taker: Node3D = null
	if piece_type == "GOAL_KICK":
		for p in team_list:
			if p != null and is_instance_valid(p) and str(p.get("role")) == "GK":
				taker = p
				break
	elif (piece_type in ["CORNER","FREE_KICK","PENALTY"]) and team == MatchRules.TEAM_BLUE and human_player != null and is_instance_valid(human_player) and human_player.role!="GK":
		taker = human_player

	if taker == null and not team_list.is_empty():
		var best_d: float = INF
		for p in team_list:
			if p != null and is_instance_valid(p) and p.role!="GK":
				var d: float = p.global_position.distance_squared_to(spot)
				if d < best_d:
					best_d = d
					taker = p

	if taker != null and is_instance_valid(taker):
		var offset_dir: Vector3 = Vector3(-signf(spot.x) * 0.4, 0.0, -signf(spot.z) * 0.4).normalized()
		if offset_dir.length_squared() < 0.01:
			offset_dir = Vector3(0.0, 0.0, 1.0)
		taker.global_position = Vector3(spot.x - offset_dir.x * 0.9, 0.5, spot.z - offset_dir.z * 0.9)
		if taker is CharacterBody3D:
			(taker as CharacterBody3D).velocity = Vector3.ZERO
		if not _is_online:
			for player in all_players:
				player.reset_for_kickoff()
			for brain in ai_brains:
				brain.reset_steering()
			ball.steal_immunity = 0
			ball.force_claim(taker)
			_stage_restart(piece_type,spot,taker)

	if GameManager != null:
		GameManager.is_match_active = not is_instance_valid(_restart_taker)
	if AudioManager != null and AudioManager.has_method("play_whistle"):
		AudioManager.play_whistle(false)

func _on_match_event(text: String, _color: Color) -> void:
	if (text == "POWER SHOT!" or text in ["SKILL DASH!","DRAG BACK!","BODY FEINT!"]) and AudioManager != null and AudioManager.has_method("vibrate_haptic"):
		AudioManager.vibrate_haptic(25)

func match_summary() -> Dictionary:
	var shots := [0, 0]
	var passes := [0, 0]
	for player in all_players+dismissed:
		shots[player.team] += player.shot_attempts
		passes[player.team] += player.passes_played
	return {"bench_used":used_reserves.duplicate(),"fouls":fouls.duplicate(),"yellow":yellows.duplicate(),"red":reds.duplicate(),"on_target":ball.shot_totals.on_target.duplicate(),"saves":ball.shot_totals.saves.duplicate(),
		"blocks":ball.shot_totals.blocks.duplicate(),"shots":shots,"passes":passes,"control":get_blue_possession_pct(),
		"xg":metrics.xg.duplicate(),"size":GameManager.team_size,"seconds":int(GameManager.half_seconds()),
		"difficulty":GameManager.ai_difficulty,"venue":GameManager.get_stadium_name()}

func team_report() -> String:
	if _is_online or _is_practice:
		return ""
	var report := match_summary()
	var shots: Array = report.shots
	var passes: Array = report.passes
	return "BLUE   %d  shots  %d   RED\n%d  passes  %d" % [shots[0], shots[1], passes[0], passes[1]]


func get_blue_possession_pct() -> int:
	var total: float = blue_possession_time + red_possession_time
	if total < 0.01:
		return 50
	return clampi(roundi(100.0 * blue_possession_time / total), 0, 100)

func _on_match_ended(_score_blue: int, _score_red: int) -> void:
	if _finished:
		return
	_finished = true
	_stop_goal_replay()
	_clear_restart()
	_pending_set_piece.clear()
	_set_piece_timer = 0
	_countdown_active = false
	apply_game_speed()
	ball.velocity = Vector3.ZERO
	for p in all_players:
		p.velocity = Vector3.ZERO
	for node in [ball,blue_tactics,red_tactics,players_container]:
		if is_instance_valid(node):
			node.process_mode = Node.PROCESS_MODE_DISABLED
	if match_hud != null and match_hud.has_method("set_possession_pct"):
		match_hud.set_possession_pct(get_blue_possession_pct())
	if AudioManager != null and AudioManager.has_method("play_whistle"):
		AudioManager.play_final_whistle()

func _on_play_again() -> void:
	if not _lan_settings.is_empty():
		get_tree().change_scene_to_file("res://ui/OnlineLobby.tscn")
		return
	_finished = false
	for node in [ball,blue_tactics,red_tactics,players_container]:
		if is_instance_valid(node):
			node.process_mode = Node.PROCESS_MODE_INHERIT
	apply_game_speed()
	if not _is_online and not _is_practice and not _is_boss_duel:
		# A new opponent needs a clean squad, stamina, cards and bench.
		# Settings and career progress live in the autoloads.
		if get_tree().reload_current_scene() == OK:
			return
	metrics = Metrics.new()
	ball.reset_shot_totals()
	metrics_tick = 0
	for player in all_players:
		player.shot_attempts = 0
		player.passes_played = 0
	_kickoff_half = 0
	if drill:
		_practice_reset_timer = 0
		drill.reset()
	if not _is_online and not _is_practice and not _is_boss_duel:
		red_tactics.rival_style = ProfileManager.STYLES[ProfileManager.rival_index()]
	human_goals_scored = 0
	human_shots = 0
	human_passes = 0
	blue_possession_time = 0.0
	red_possession_time = 0.0
	if _is_server:
		if match_hud != null:
			match_hud.reset_hud()
		if GameManager != null and GameManager.has_method("start_match"):
			GameManager.start_match()
