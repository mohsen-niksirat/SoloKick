class_name PlayerCommand
extends RefCounted

var through_pass := false
var chip_shot := false
var move_dir: Vector2 = Vector2.ZERO
var sprint: bool = false
var kick_pass: bool = false
var kick_cross: bool = false
var kick_shoot: bool = false
var shoot_power: float = 1.0
var tackle: bool = false
var skill_dash: bool = false
var call_pass: bool = false
var aim_dir: Vector3 = Vector3.FORWARD
var curve_input: float = 0.0
