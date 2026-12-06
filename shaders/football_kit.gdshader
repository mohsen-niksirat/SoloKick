shader_type spatial;

uniform vec4 primary_color : source_color = vec4(0.14, 0.44, 0.95, 1.0);
uniform vec4 secondary_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float stripe_count = 6.0;
uniform bool is_striped = false;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec3 col = primary_color.rgb;
	if (is_striped) {
		float s = sin(local_pos.x * stripe_count * 12.0);
		float mask = smoothstep(-0.08, 0.08, s);
		col = mix(primary_color.rgb, secondary_color.rgb, mask);
	}
	ALBEDO = col;
	ROUGHNESS = 0.72;
	SPECULAR = 0.25;
}
