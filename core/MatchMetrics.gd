extends RefCounted
# Coordinates face the attacking goal. One 6x8 map per roster slot.
var maps := {}
var shots := []
var turnovers := []
var xg := [0.0,0.0]
var counts := {}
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
	var shooter: Variant = game.ball.last_kicker
	if is_instance_valid(shooter) and shooter.shot_attempts > counts.get(shooter.net_slot_id,0):
		counts[shooter.net_slot_id] = shooter.shot_attempts
		var side: int = shooter.team
		var dir: float = gm.get_attack_dir_z(side)
		var x: float = -dir*shooter.position.x
		var depth: float = dir*shooter.position.z
		var distance := maxf(0.1,length*0.5-depth)
		var goal_width := float(preload("res://core/MatchRules.gd").GOAL_WIDTH)
		var angle := atan2(goal_width*distance,distance*distance+x*x-goal_width*goal_width*0.25)
		var pressure := 5.0
		for defender in (game.red_players if side == 0 else game.blue_players):
			if defender.role != "GK":
				pressure = minf(pressure,defender.position.distance_to(shooter.position))
		# Heuristic only. No fitted match data yet.
		var quality := 1.0/(1.0+exp(0.14*Vector2(x,distance).length()-1.6*angle+0.36*maxf(0,3-pressure)))
		xg[side] += quality
		shots.append([side,half,tick,x,depth,pressure,shooter.current_stamina,quality])
		previous = -1
	var owner: Variant = game.ball.owner_player
	if is_instance_valid(owner):
		if previous >= 0 and previous != owner.team:
			var direction: float = gm.get_attack_dir_z(previous)
			turnovers.append([previous,half,tick,-last.x*direction,last.z*direction])
		previous = owner.team
		last = owner.position

func report() -> Dictionary:
	return {"xg":xg,"shots":shots,"turnovers":turnovers,"heat":maps}
