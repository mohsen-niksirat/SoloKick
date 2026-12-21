class_name MatchRules
extends RefCounted

const PITCH_LENGTH: float = 40.0
const PITCH_WIDTH: float = 24.0
const GOAL_WIDTH: float = 5.8
const GOAL_HEIGHT: float = 2.5
const GOAL_DEPTH: float = 2.0
const POST_RADIUS := 0.08

const TEAM_BLUE: int = 0 # Attacks toward -Z
const TEAM_RED: int = 1  # Attacks toward +Z


# The dimensions measure post centres. Test the centre at the plane, after
# the swept sphere has already resolved contact with the bars.
static func inside_goal_plane(point: Vector3) -> bool:
	return absf(point.x) < GOAL_WIDTH*0.5-POST_RADIUS and point.y < GOAL_HEIGHT-POST_RADIUS

static func get_attack_direction(team: int) -> Vector3:
	return Vector3(0.0, 0.0, -1.0) if team == TEAM_BLUE else Vector3(0.0, 0.0, 1.0)


static func get_target_goal_pos(team: int) -> Vector3:
	var z: float = -PITCH_LENGTH * 0.5 if team == TEAM_BLUE else PITCH_LENGTH * 0.5
	return Vector3(0.0, 0.0, z)
