shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform float energy = 0.0;
uniform float supporters = -1.0;
uniform float movement = 1.0;
varying vec3 paint;

void vertex() {
	float seed = INSTANCE_CUSTOM.r;
	float phase = seed * 6.283185;
	float group = INSTANCE_CUSTOM.g;
	float cheer = energy * (abs(group - supporters) < 0.1 ? 1.0 : 0.14);
	float beat = TIME * (8.0 + seed * 3.0) + phase;
	float sway = sin(TIME * 1.7 + phase);
	float lift = movement * cheer * (0.55 + 0.45 * sin(beat));
	vec3 skin = mix(vec3(0.24,0.10,0.052),vec3(0.94,0.66,0.42),INSTANCE_CUSTOM.b);
	paint = COLOR.rgb;
	if (UV.x == 1.0 || UV.x == 5.0) { paint = skin; }
	if (UV.x == 2.0) { paint = mix(vec3(0.035,0.018,0.014),vec3(0.29,0.16,0.055),seed); }
	if (UV.x == 3.0) { paint = vec3(0.036,0.06,0.11); }
	if (UV.x > 3.5) {
		float angle = 0.35 + movement * (0.12*sway + cheer*1.95) + lift*0.68;
		mat2 bend = mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle)));
		VERTEX.yz = bend * (VERTEX.yz - vec2(0.21,0.0)) + vec2(0.21,0.0);
		NORMAL.yz = bend * NORMAL.yz;
	}
	VERTEX.x += movement * (0.026 + 0.04*cheer) * sway * (VERTEX.y + 0.37);
	VERTEX.y += lift * 0.26;
}

void fragment() {
	ALBEDO = paint;
	ROUGHNESS = 0.94;
}
