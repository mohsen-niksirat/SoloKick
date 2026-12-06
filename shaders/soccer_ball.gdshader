shader_type spatial;

uniform int ball_style = 0;

varying vec3 local_dir;

void vertex() {
	local_dir = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(local_dir);
	// 6 antipodal icosahedron axes -> 12 symmetric soccer pentagon patches
	const float a = 0.5257311;
	const float b = 0.8506508;

	float m = 0.0;
	m = max(m, abs(dot(d, vec3(0.0, a, b))));
	m = max(m, abs(dot(d, vec3(0.0, -a, b))));
	m = max(m, abs(dot(d, vec3(a, b, 0.0))));
	m = max(m, abs(dot(d, vec3(-a, b, 0.0))));
	m = max(m, abs(dot(d, vec3(b, 0.0, a))));
	m = max(m, abs(dot(d, vec3(b, 0.0, -a))));

	float patch = smoothstep(0.868, 0.882, m);
	float seam = smoothstep(0.854, 0.868, m) * (1.0 - smoothstep(0.878, 0.892, m));

	if (ball_style == 1) {
		// Gold Pro
		vec3 base_col = mix(vec3(1.0, 0.80, 0.16), vec3(0.10, 0.10, 0.12), patch);
		ALBEDO = base_col * (1.0 - seam * 0.25);
		METALLIC = mix(0.75, 0.25, patch);
		ROUGHNESS = mix(0.24, 0.40, patch);
		SPECULAR = 0.6;
	} else if (ball_style == 2) {
		// Neon Cyber
		vec3 base_col = mix(vec3(0.09, 0.12, 0.18), vec3(0.04, 0.06, 0.10), patch);
		ALBEDO = base_col;
		EMISSION = vec3(0.05, 0.90, 1.0) * (seam * 1.8 + patch * 0.25);
		METALLIC = 0.35;
		ROUGHNESS = 0.28;
		SPECULAR = 0.55;
	} else {
		// Classic stitched black-and-white soccer ball
		vec3 base_col = mix(vec3(0.96, 0.96, 0.94), vec3(0.10, 0.11, 0.13), patch);
		ALBEDO = base_col * (1.0 - seam * 0.22);
		METALLIC = 0.0;
		ROUGHNESS = 0.36;
		SPECULAR = 0.5;
	}
}
