class_name RadarChart
extends Control

const AXES: Array[Dictionary] = [
	{"key": "speed",    "label": "SPD"},
	{"key": "shot",     "label": "SHO"},
	{"key": "pass",     "label": "PAS"},
	{"key": "dribble",  "label": "DRI"},
	{"key": "stamina",  "label": "STA"},
	{"key": "tackling", "label": "TAC"}
]

var _values_10: Array[float] = [5.0, 5.0, 5.0, 5.0, 5.0, 5.0]
var _ovr_10: float = 5.0

func _ready() -> void:
	custom_minimum_size = Vector2(240, 200)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_stats(effective_attrs: Dictionary, ovr_10: float) -> void:
	_ovr_10 = clampf(ovr_10, 1.0, 10.0)
	for i in range(AXES.size()):
		var raw: float = float(effective_attrs.get(AXES[i]["key"], 50))
		_values_10[i] = clampf(raw / 10.0, 1.0, 10.0)
	queue_redraw()

func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.34
	if radius < 16.0:
		return

	var font: Font = ThemeDB.fallback_font
	var grid_color: Color = Color(0.55, 0.68, 0.85, 0.25)
	var axis_color: Color = Color(0.55, 0.68, 0.85, 0.35)
	var fill_color: Color = Color(0.15, 0.82, 1.0, 0.32)
	var line_color: Color = Color(0.28, 0.94, 1.0, 0.95)
	var dot_color: Color = Color(1.0, 0.86, 0.30, 1.0)

	# 1. Five concentric hexagon grid rings (2, 4, 6, 8, 10)
	for ring in range(1, 6):
		var r: float = radius * (float(ring) / 5.0)
		var ring_pts: PackedVector2Array = PackedVector2Array()
		for i in range(6):
			var ang: float = -PI * 0.5 + float(i) * (TAU / 6.0)
			ring_pts.append(center + Vector2(cos(ang), sin(ang)) * r)
		ring_pts.append(ring_pts[0])
		draw_polyline(ring_pts, grid_color, 1.0, true)

	# 2. Six radial axis lines + vertex labels
	var stat_pts: PackedVector2Array = PackedVector2Array()
	for i in range(6):
		var ang: float = -PI * 0.5 + float(i) * (TAU / 6.0)
		var dir: Vector2 = Vector2(cos(ang), sin(ang))
		draw_line(center, center + dir * radius, axis_color, 1.0, true)

		var norm_val: float = clampf(_values_10[i] / 10.0, 0.1, 1.0)
		stat_pts.append(center + dir * (radius * norm_val))

		# Vertex label: e.g. "SPD 5.8"
		var txt: String = "%s %.1f" % [AXES[i]["label"], _values_10[i]]
		var label_pos: Vector2 = center + dir * (radius + 24.0)
		var txt_size: Vector2 = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
		draw_string(font, label_pos - Vector2(txt_size.x * 0.5, -4.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.92, 0.96, 1.0, 0.95))

	# 3. Filled stat polygon + bright outline + glowing vertex dots
	if stat_pts.size() == 6:
		draw_colored_polygon(stat_pts, fill_color)
		var closed_pts: PackedVector2Array = stat_pts.duplicate()
		closed_pts.append(stat_pts[0])
		draw_polyline(closed_pts, line_color, 2.5, true)
		for pt in stat_pts:
			draw_circle(pt, 3.8, dot_color)

	# 4. Center OVR badge
	draw_circle(center, 22.0, Color(0.06, 0.10, 0.18, 0.88))
	draw_arc(center, 22.0, 0.0, TAU, 24, Color(1.0, 0.84, 0.25, 0.95), 2.0, true)
	var ovr_lbl: String = "OVR"
	var ovr_val: String = "%.1f" % _ovr_10
	var s1: Vector2 = font.get_string_size(ovr_lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
	var s2: Vector2 = font.get_string_size(ovr_val, HORIZONTAL_ALIGNMENT_CENTER, -1, 15)
	draw_string(font, center + Vector2(-s1.x * 0.5, -3.0), ovr_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 0.85, 0.95, 0.9))
	draw_string(font, center + Vector2(-s2.x * 0.5, 12.0), ovr_val, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.88, 0.30, 1.0))
