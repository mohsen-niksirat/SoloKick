shader_type spatial;

uniform vec3 primary_color : source_color = vec3(0.16, 0.48, 0.96);
uniform vec3 secondary_color : source_color = vec3(0.96, 0.98, 1.0);
uniform float stripe_count = 6.0;
uniform bool is_striped = true;
uniform int pattern_mode = 1; // 0=solid, 1=vertical stripes, 2=hoops, 3=diagonal sash, 4=half-and-half

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	int mode = pattern_mode;
	if (!is_striped && mode == 1) {
		mode = 0;
	}

	float band = 0.0;
	if (mode == 1) {
		// Vertical stripes
		band = mod(floor((local_pos.x + 1.0) * stripe_count), 2.0);
	} else if (mode == 2) {
		// Horizontal hoops
		band = mod(floor((local_pos.y + 1.0) * stripe_count), 2.0);
	} else if (mode == 3) {
		// Diagonal sash
		float d = abs((local_pos.x * 1.15) - (local_pos.y * 0.65));
		band = step(d, 0.16);
	} else if (mode == 4) {
		// Half-and-half
		band = step(0.0, local_pos.x);
	}

	ALBEDO = mix(primary_color, secondary_color, band);
	ROUGHNESS = 0.72;
	SPECULAR = 0.28;
}
