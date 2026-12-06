shader_type spatial;

uniform vec3 color_light : source_color = vec3(0.20, 0.70, 0.25);
uniform vec3 color_dark : source_color = vec3(0.14, 0.56, 0.19);
uniform float stripe_count = 8.0;
uniform float pitch_length = 40.0;
uniform float richness = 0.0;

varying vec3 world_pos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float z_norm = (world_pos.z + pitch_length * 0.5) / pitch_length;
	float stripe = mod(floor(z_norm * stripe_count), 2.0);
	vec3 base_col = mix(color_light, color_dark, stripe);
	base_col.g = clamp(base_col.g + richness * 0.10, 0.0, 1.0);

	// Subtle procedural micro-blade grass grain (zero texture bandwidth)
	float grain = (hash12(floor(world_pos.xz * 16.0)) - 0.5) * 0.045;
	ALBEDO = clamp(base_col + vec3(grain * 0.5, grain, grain * 0.4), vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(0.84 - richness * 0.10, 0.68, 0.88);
	SPECULAR = 0.25;
}
