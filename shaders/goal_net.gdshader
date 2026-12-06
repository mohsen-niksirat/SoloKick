shader_type spatial;
render_mode cull_disabled;

uniform vec3 cord_color : source_color = vec3(0.95, 0.97, 1.0);
uniform float grid_scale = 14.0;
uniform float cord_thickness = 0.13;

void fragment() {
	vec2 g = abs(fract(UV * grid_scale) - 0.5);
	float line = max(step(0.5 - cord_thickness, g.x), step(0.5 - cord_thickness, g.y));
	ALBEDO = cord_color;
	ROUGHNESS = 0.72;
	SPECULAR = 0.2;
	ALPHA = line;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
