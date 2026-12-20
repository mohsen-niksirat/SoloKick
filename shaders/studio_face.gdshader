shader_type spatial;
uniform sampler2D skin : source_color, filter_linear_mipmap;
uniform sampler2D portrait : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 center = vec2(0.5);
uniform vec2 crop = vec2(1.0);
uniform float angle = 0.0;
uniform float aspect = 1.0;
uniform float amount = 0.8;

void fragment() {
	// Bind-pose coordinates stay attached through bone motion and facial morphs.
	vec2 p = COLOR.rg - vec2(0.5);
	vec2 ratio = vec2(aspect,1.0);
	vec2 delta = p * crop * ratio;
	vec2 uv = center + mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle))) * delta / ratio;
	float edge = 1.0 - smoothstep(0.34, 0.49, length(p));
	vec2 border = min(uv, vec2(1.0) - uv);
	float mask = edge * COLOR.b * smoothstep(0.0, 0.035, min(border.x, border.y));
	vec3 base = texture(skin, UV).rgb * tint.rgb;
	vec3 photo = texture(portrait, uv).rgb;
	ALBEDO = mix(base, photo, amount * mask);
	ROUGHNESS = 0.83;
	SPECULAR = 0.19;
}
