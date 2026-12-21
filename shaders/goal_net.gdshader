shader_type spatial;
render_mode cull_disabled;

uniform vec3 cord_color : source_color = vec3(0.95, 0.97, 1.0);
uniform float grid_scale = 14.0;
uniform float cord_thickness = 0.13;

uniform vec3 hit_point;
uniform float strength = 0.0;
uniform float age = 1.0;

void vertex() {
	if (age < 1.0) {
		vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float d = distance(world.xy, hit_point.xy);
		float t = max(age - d * 0.052, 0.0);
		float pin = smoothstep(0.0, 0.32, min(2.9 - abs(world.x), min(world.y, 2.5 - world.y)));
		float bend = sin(t * 22.0) * exp(-6.0 * t - 1.8 * d * d);
		if (abs(world.z - hit_point.z) < 0.1) {
			VERTEX.z += sign(hit_point.z) * pin * bend * strength * 0.64;
		}
	}
}

void fragment() {
	vec2 g = abs(fract(UV * grid_scale) - 0.5);
	float line = max(step(0.5 - cord_thickness, g.x), step(0.5 - cord_thickness, g.y));
	ALBEDO = cord_color;
	ROUGHNESS = 0.72;
	SPECULAR = 0.2;
	ALPHA = line;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
