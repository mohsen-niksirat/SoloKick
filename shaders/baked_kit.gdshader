shader_type spatial;
uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform bool faces_positive_z = false;
varying vec3 position;

void vertex() {
	position = VERTEX;
	if (faces_positive_z) {
		position.xz = -position.xz;
		position.y = 0.93 + (position.y - 1.03) * 1.09;
	}
}

void fragment() {
	// The default rig faces -Z. Map the jersey and sleeve panels separately.
	vec2 panel = vec2(-position.x / 0.44 + 0.5, (1.49 - position.y) / 0.56);
	vec2 tile = vec2(0.0);
	if (abs(position.x) > 0.22) {
		panel = vec2(position.z / 0.28 + 0.5, (1.49 - position.y) / 0.25);
		tile.y = 1.0;
	} else if (position.z > 0.0) {
		tile.x = 1.0;
		panel.x = 1.0 - panel.x;
	}
	vec2 kit_uv = (tile + clamp(panel, vec2(0.004), vec2(0.996))) * 0.5;
	ALBEDO = texture(atlas, kit_uv).rgb;
	ROUGHNESS = 0.72;
	SPECULAR = 0.28;
}
