class_name MatchRules
extends RefCounted

const PITCH_LENGTH: float = 40.0
const PITCH_WIDTH: float = 24.0
const GOAL_WIDTH: float = 5.8
const GOAL_HEIGHT: float = 2.5
const GOAL_DEPTH: float = 2.0
const POST_RADIUS := 0.08

# Metres, measured inward from either goal line. Shared by matches, previews and maps.
const SMALL := {"box":Vector2(11,6), "goal_area":Vector2(8,2.5), "spot":4.5, "circle":4.0, "arc":3.0, "corner":0.85, "stroke":0.14}
const MEDIUM := {"box":Vector2(18,10), "goal_area":Vector2(10,3.5), "spot":7.0, "circle":5.5, "arc":4.8, "corner":1.0, "stroke":0.17}
const LARGE := {"box":Vector2(27,15), "goal_area":Vector2(13,5), "spot":11.0, "circle":7.5, "arc":6.2, "corner":1.2, "stroke":0.21}

static func markings(length: float) -> Dictionary:
	if length >= 72.0:
		return LARGE
	return MEDIUM if length >= 54.0 else SMALL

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
