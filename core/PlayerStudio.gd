extends RefCounted

const MODEL := "res://assets/models/skins/studio_001.glb"
const HAIR: Array[String] = ["Bald", "Spiky", "Buzz fade", "Curly afro", "Man bun", "Headband", "Dreadlocks", "Mohawk", "Side part", "Long flow", "Cornrows"]
const BEARD: Array[String] = ["None", "Full", "Goatee", "Mustache", "Chin strap", "Stubble", "Van Dyke", "Sideburns", "Soul patch"]
const GEAR := ["Sports glasses", "Face mask", "Cap", "Wrist tape", "Captain band", "Knee sleeve"]
const FACE := ["Jaw_Width", "Chin_Length", "Cheekbones", "Nose_Length", "Nose_Width", "Brow_Ridge", "Mouth_Width", "Head_Scale", "Ear_Size", "Eye_Spacing", "Forehead_Height"]
const BODY := ["Slim", "Muscular", "Heavy", "Shoulder_Width", "Neck_Thickness", "Leg_Muscle", "Arm_Muscle"]

static func normalize(raw: Variant) -> Dictionary:
	var source: Dictionary = raw if raw is Dictionary else {}
	var result := {"hair": clampi(int(source.get("hair", 1)), 0, HAIR.size()-1),
		"beard": clampi(int(source.get("beard", 0)), 0, BEARD.size()-1),
		"gear": clampi(int(source.get("gear", 0)), 0, 63)}
	for key in FACE + BODY:
		var value := float(source.get(key, 0.0))
		if is_finite(value) and value > 0:
			result[key] = snappedf(minf(value, 1.0), 0.01)
	return result

static func apply(model: Node3D, dna: Dictionary, team_color: Color, baked: bool) -> void:
	var config := normalize(dna.get("studio"))
	var hair := Color.from_string(dna.get("hair_color", "#1E1E1E"), Color.BLACK)
	var colors := {"P_Jersey": team_color, "P_Shorts": Color.WHITE, "P_Socks": team_color, "M_Hair": hair, "Mat_Hair_Custom": hair,
		"Mat_FacialHair_Custom": hair, "M_Skin": Color.from_string(dna.get("skin_tone", "#E0AC69"), Color.TAN),
		"M_Shoes": Color.from_string(dna.get("boot_color", "#FF3B30"), Color.RED)}
	for piece: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var parts := String(piece.name).split("_")
		if parts.size() >= 3:
			var index := int(parts[1])
			match parts[0]:
				"Hair": piece.visible = index == config.hair and (config.gear & 4) == 0
				"Beard": piece.visible = index == config.beard
				"Acc": piece.visible = (config.gear & (1 << (index - 1))) != 0
		if not piece.visible:
			continue
		# Each attachment has its own subset and ordering of facial shapes.
		for i in piece.get_blend_shape_count():
			var full := String(piece.mesh.get_blend_shape_name(i))
			piece.set_blend_shape_value(i, config.get(full.substr(full.find("_")+1), 0.0))
		for i in piece.mesh.get_surface_count():
			var original := piece.mesh.surface_get_material(i) as StandardMaterial3D
			if original == null or not colors.has(original.resource_name) or (baked and original.resource_name.begins_with("P_")):
				continue
			if original.resource_name == "M_Skin" and preload("res://core/FaceScan.gd").apply_skin(piece, i, original, dna, colors.M_Skin):
				continue
			var tint := piece.get_surface_override_material(i) as StandardMaterial3D
			if tint == null:
				tint = original.duplicate() as StandardMaterial3D
				piece.set_surface_override_material(i, tint)
			tint.albedo_color = colors[original.resource_name]
