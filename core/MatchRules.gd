class_name MatchRules
extends RefCounted

const PITCH_LENGTH: float = 40.0
const PITCH_WIDTH: float = 24.0
const GOAL_WIDTH: float = 5.0
const GOAL_HEIGHT: float = 2.4
const GOAL_DEPTH: float = 2.0

const TEAM_BLUE: int = 0 # Attacks toward -Z
const TEAM_RED: int = 1  # Attacks toward +Z


static func get_attack_direction(team: int) -> Vector3:
	return Vector3(0.0, 0.0, -1.0) if team == TEAM_BLUE else Vector3(0.0, 0.0, 1.0)


static func get_target_goal_pos(team: int) -> Vector3:
	var z: float = -PITCH_LENGTH * 0.5 if team == TEAM_BLUE else PITCH_LENGTH * 0.5
	return Vector3(0.0, 0.0, z)
