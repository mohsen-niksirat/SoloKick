extends RefCounted
# Coordinates face the attacking goal. One 6x8 map per roster slot.
var maps := {}
var shots := []
var turnovers := []
var xg := [0.0,0.0]
var contacts: Array[Dictionary] = []
var receptions := {}

func record_reception(receiver: Node3D, event: String) -> void:
	var slot: int = receiver.net_slot_id
	if not receptions.has(slot):
		receptions[slot] = {"team":receiver.team,"role":receiver.get_meta("sub_role",receiver.role),
			"targeted":0,"reached":0,"first":0,"controlled":0,"cut":0}
	receptions[slot][event] += 1

var previous := -1
var last := Vector3.ZERO
var half := 0

func sample(game: Node, gm: Node, tick: int) -> void:
	if not gm.is_match_active or gm.is_penalty_shootout:
		previous = -1
		return
	var width: float = gm.get_pitch_width()
	var length: float = gm.get_pitch_length()
	if half != gm.current_half:
		half = gm.current_half
		previous = -1
	if tick % 12 == 0:
		for p in game.all_players:
			var id: int = p.net_slot_id
			if not maps.has(id):
				var bins := []
				bins.resize(48)
				bins.fill(0)
				maps[id] = bins
			var dir: float = gm.get_attack_dir_z(p.team)
			var col := clampi(floori(3.0 - p.position.x*dir*6.0/width),0,5)
			var row := clampi(floori(4.0 + p.position.z*dir*8.0/length),0,7)
			maps[id][row*6+col] += 1
	var owner: Variant = game.ball.owner_player
	if is_instance_valid(owner):
		if previous >= 0 and previous != owner.team:
			var direction: float = gm.get_attack_dir_z(previous)
			turnovers.append([previous,half,tick,-last.x*direction,last.z*direction])
		previous = owner.team
		last = owner.position

func report() -> Dictionary:
	return {"receptions":receptions,"contacts":contacts,"xg":xg,"shots":shots,"turnovers":turnovers,"heat":maps}


func record_shot(game: Node, gm: Node, tick: int, shooter: Node3D, detail: Dictionary) -> void:
	var side: int = shooter.team
	var dir: float = gm.get_attack_dir_z(side)
	var origin: Vector3 = game.ball.global_position
	var x := -dir*origin.x
	var depth := dir*origin.z
	var remaining := maxf(0.1,gm.get_pitch_length()*0.5-depth)
	var distance := Vector2(x,remaining).length()
	var width := float(preload("res://core/MatchRules.gd").GOAL_WIDTH)
	var angle := atan2(width*remaining,remaining*remaining+x*x-width*width*0.25)
	var nearest := 5.0
	var pressure := 0.0
	var flight: Vector3 = game.ball.velocity.slide(Vector3.UP).normalized()
	for defender in (game.red_players if side == 0 else game.blue_players):
		var offset: Vector3 = (defender.global_position-origin).slide(Vector3.UP)
		if defender.role == "GK":
			detail["keeper_x"] = -dir*defender.global_position.x
			detail["keeper_depth"] = gm.get_pitch_length()*0.5-dir*defender.global_position.z
			continue
		var gap := offset.length()
		nearest = minf(nearest,gap)
		var facing := offset.normalized().dot(flight)
		var weight := lerpf(0.48,1.0,smoothstep(-1.0,0.25,facing))
		pressure = maxf(pressure,weight*(1.0-smoothstep(0.65,2.6,gap)))
	# Initial horizontal line only, before spin, bounces and interceptions.
	if flight.z*dir > 0.01:
		detail["aim_x"] = x-flight.x*remaining/flight.z
	detail["pressure"] = pressure
	detail["distance"] = distance
	contacts.append(detail)
	var quality := 1.0/(1.0+exp(0.14*distance-1.6*angle+0.36*maxf(0,3-nearest)))
	xg[side] += quality
	shots.append([side,gm.current_half,tick,x,depth,nearest,shooter.current_stamina,quality])
	previous = -1
