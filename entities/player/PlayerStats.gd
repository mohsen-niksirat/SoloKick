class_name PlayerStats
extends Resource

@export_range(1, 99) var speed: int = 70
@export_range(1, 99) var shot: int = 70
@export_range(1, 99) var pass_stat: int = 70
@export_range(1, 99) var dribble: int = 70
@export_range(1, 99) var stamina: int = 70
@export_range(1, 99) var tackling: int = 70


static func from_dict(attrs: Dictionary) -> PlayerStats:
	var s := PlayerStats.new()
	s.speed = clampi(int(attrs.get("speed", 50)), 1, 99)
	s.shot = clampi(int(attrs.get("shot", 50)), 1, 99)
	s.pass_stat = clampi(int(attrs.get("pass", attrs.get("pass_stat", 50))), 1, 99)
	s.dribble = clampi(int(attrs.get("dribble", 50)), 1, 99)
	s.stamina = clampi(int(attrs.get("stamina", 50)), 1, 99)
	s.tackling = clampi(int(attrs.get("tackling", 50)), 1, 99)
	return s


func _norm(val: int) -> float:
	return clampf(float(val - 1) / 98.0, 0.0, 1.0)


func get_max_speed() -> float:
	return lerpf(5.2, 8.2, _norm(speed))


func get_sprint_multiplier() -> float:
	return lerpf(1.22, 1.42, _norm(speed))


func get_kick_power() -> float:
	return lerpf(14.0, 23.0, _norm(shot))


func get_pass_power() -> float:
	return lerpf(11.0, 17.5, _norm(pass_stat))


func get_dribble_control() -> float:
	return lerpf(0.75, 0.96, _norm(dribble))


func get_stamina_drain_rate() -> float:
	return lerpf(28.0, 14.0, _norm(stamina))


func get_stamina_regen_rate() -> float:
	return lerpf(12.0, 24.0, _norm(stamina))


func get_tackle_reach() -> float:
	return lerpf(1.25, 1.95, _norm(tackling))
