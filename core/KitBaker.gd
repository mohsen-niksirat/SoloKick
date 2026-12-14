extends Node2D

const PATTERNS: Array[String] = ["solid", "stripes", "hoops", "sash", "half", "chevron", "gradient"]
const OPTIONS := {
	"collar": ["crew", "v_neck", "polo"],
	"crest": ["none", "shield", "diamond"],
	"sponsor": ["none", "solokick", "apex"],
	"density": ["6", "4", "8"]
}
const COLORS := {
	"primary": "#1E88E5", "secondary": "#FFFFFF", "shorts": "#141820",
	"socks": "#FFFFFF", "trim": "#FFFFFF", "gk_base": "#19B8D9", "gk_sec": "#182938"
}
var kit: Dictionary

static func normalize(raw: Variant) -> Dictionary:
	var data: Dictionary = raw if raw is Dictionary else {}
	var result := {"enabled": data.get("enabled") == true}
	for key in COLORS:
		var value := str(data.get(key, COLORS[key]))
		result[key] = value if value.length() == 7 and value.begins_with("#") and Color.html_is_valid(value) else COLORS[key]
	for key in OPTIONS:
		var value := str(data.get(key, ""))
		result[key] = value if value in OPTIONS[key] else OPTIONS[key][0]
	var pattern := str(data.get("pattern", "stripes")).to_lower()
	result.pattern = pattern if pattern in PATTERNS else "stripes"
	return result


static func clash(a: Color, b: Color) -> bool:
	return Vector3(a.r, a.g, a.b).distance_to(Vector3(b.r, b.g, b.b)) < 0.35


static func resolve_teams(home: Dictionary, away: Dictionary) -> Array:
	var kits := [normalize(home), normalize(away)]
	var base := Color(kits[0].primary)
	if clash(base, Color(kits[1].primary)):
		var alt := "#FFFFFF" if base.get_luminance() < 0.45 else "#141820"
		kits[1].merge({"primary": alt, "pattern": "solid", "socks": alt}, true)
	for team in kits:
		for choice in [team.gk_base, "#FFD600", "#22DB78", "#AD42FF"]:
			if not clash(Color(choice), base) and not clash(Color(choice), Color(kits[1].primary)):
				team.gk_base = choice
				break
	return kits


static func bake(parent: Node, data: Dictionary) -> Texture2D:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(512, 512)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	parent.add_child(viewport)
	var painter = new()
	painter.kit = normalize(data)
	viewport.add_child(painter)
	return viewport.get_texture()


static func materials(parent: Node, data: Dictionary) -> Dictionary:
	var result := {}
	for key in ["primary", "trim", "shorts", "socks", "gk_base", "gk_sec"]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(data[key])
		mat.roughness = 0.72
		result[key] = mat
	var jersey := ShaderMaterial.new()
	jersey.shader = preload("res://shaders/baked_kit.gdshader")
	jersey.set_shader_parameter("atlas", bake(parent, data))
	result.jersey = jersey
	return result


func _draw() -> void:
	var base := Color(kit.primary)
	var accent := Color(kit.secondary)
	var trim := Color(kit.trim)
	draw_rect(Rect2(0, 0, 512, 512), base)
	var step := 256.0 / float(kit.density)
	for x in [0, 256]:
		draw_set_transform(Vector2(x, 0))
		match kit.pattern:
			"stripes", "hoops":
				for i in range(0, int(kit.density), 2):
					var band := Rect2(i * step, 0, step, 256) if kit.pattern == "stripes" else Rect2(0, i * step, 256, step)
					draw_rect(band, accent)
			"sash":
				draw_colored_polygon([Vector2(0, 192), Vector2(205, 0), Vector2(256, 0), Vector2(0, 243)], accent)
			"half":
				draw_rect(Rect2(0, 0, 128, 256), accent)
			"chevron":
				draw_polyline([Vector2(8, 44), Vector2(128, 115), Vector2(248, 44)], accent, 28, true)
			"gradient":
				draw_polygon([Vector2.ZERO, Vector2(256, 0), Vector2(256, 256), Vector2(0, 256)], [base, base, accent, accent])
		if kit.collar == "crew":
			draw_arc(Vector2(128, 0), 36, 0, PI, 28, trim, 10, true)
		else:
			draw_polyline([Vector2(88, 4), Vector2(128, 48), Vector2(168, 4)], trim, 10, true)
			if kit.collar == "polo":
				draw_rect(Rect2(123, 42, 10, 26), trim)
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(0, 466, 256, 24), trim)
	draw_rect(Rect2(256, 256, 256, 128), Color(kit.shorts))
	draw_rect(Rect2(256, 384, 256, 128), Color(kit.socks))
	for y in [364, 395]:
		draw_rect(Rect2(256, y, 256, 9), trim)
	if kit.crest != "none":
		for point in [Vector2(182, 77), Vector2(450, 330)]:
			draw_set_transform(point)
			draw_circle(Vector2.ZERO, 22, Color("#162237"))
			if kit.crest == "shield":
				draw_colored_polygon([Vector2(-16,-16),Vector2(16,-16),Vector2(14,7),Vector2(0,19),Vector2(-14,7)], trim)
			else:
				draw_colored_polygon([Vector2(0,-20),Vector2(17,0),Vector2(0,20),Vector2(-17,0)], trim)
			draw_circle(Vector2.ZERO, 8, Color("#162237"))
	if kit.sponsor != "none":
		draw_set_transform(Vector2.ZERO)
		draw_rect(Rect2(47, 126, 162, 38), Color("#101827"))
		draw_string(ThemeDB.fallback_font, Vector2(47, 154), kit.sponsor.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 162, 25, Color.WHITE)
