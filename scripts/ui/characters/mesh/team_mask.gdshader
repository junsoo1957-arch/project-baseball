shader_type canvas_item;
// Team colours of the 2.5D mesh rig (PB-ANIM-003-R2, game since PB-INTEGRATION-007): the skin's mask atlas (R navy coat, G gold trim) lines up with
// its colour atlas, so the coat takes the team colour with the drawn shading kept (value relative to the B01 navy).
uniform sampler2D team_mask : filter_linear_mipmap;
uniform vec4 main_color : source_color = vec4(0.17, 0.16, 0.28, 1.0);
uniform vec4 accent_color : source_color = vec4(0.98, 0.79, 0.32, 1.0);
uniform float navy_value = 0.29;
uniform float gold_value = 0.98;
// The vertex colour and modulate alone (fragment COLOR already holds the texture).
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec4 m = texture(team_mask, UV);
	float v = max(max(c.r, c.g), c.b);
	vec3 coat = clamp(main_color.rgb * (v / navy_value), 0.0, 1.0);
	vec3 trim = clamp(accent_color.rgb * (v / gold_value), 0.0, 1.0);
	vec3 rgb = mix(c.rgb, coat, m.r * m.a);
	rgb = mix(rgb, trim, m.g * m.a);
	COLOR = vec4(rgb, c.a) * tint;
}
