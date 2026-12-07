extends Node

signal goal_scored(scoring_team: int)
signal match_time_updated(seconds_left: float, half: int)
signal match_ended(score_blue: int, score_red: int)
signal camera_mode_changed(mode_name: String)
signal pass_requested(requester: Node3D)
signal kickoff_reset()

# Phase 3 Online Multiplayer signals
signal lobby_updated(roster: Dictionary)
signal net_connected()
signal net_disconnected()
signal peer_bot_backfill(slot_index: int)
signal world_snapshot_received(snapshot: Dictionary)

# Phase 6 / v0.6.0 Juice & Commentary signals
signal match_event(text: String, color: Color)
signal camera_shake_requested(intensity: float, duration: float)
signal set_piece_triggered(piece_type: String, team: int, spot: Vector3)
signal foul_committed(fouler: Node3D, victim_team: int, spot: Vector3, is_yellow_card: bool)
