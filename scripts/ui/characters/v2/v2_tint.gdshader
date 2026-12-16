shader_type canvas_item;
// PB-VISUAL-002 tint of the prerendered common player (tools/visual2/tint.py does the same maths for previews).
// Team-coloured surfaces render in neutral grey; the mask atlas (same layout, half size) marks them in R, skin in G
// and hair in B. A kit pixel takes the team colour scaled by its brightness against KIT_REF and lifts toward white
// above it; skin and hair scale by the new colour over the rendered one. Colours are sRGB, like the 2D canvas.

uniform sampler2D mask_atlas : filter_linear_mipmap, repeat_disable;
uniform vec4 team_color = vec4(0.114, 0.173, 0.322, 1.0);
uniform vec4 skin_color = vec4(0.988, 0.753, 0.627, 1.0);
uniform vec4 hair_color = vec4(0.165, 0.129, 0.157, 1.0);
uniform vec4 base_skin = vec4(0.988, 0.753, 0.627, 1.0);
uniform vec4 base_hair = vec4(0.165, 0.129, 0.157, 1.0);
const float KIT_REF = 0.56;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec3 mask = texture(mask_atlas, UV).rgb;
	vec3 color = base.rgb;
	float shade = dot(color, vec3(0.299, 0.587, 0.114)) / KIT_REF;
	vec3 kit = shade <= 1.0 ? team_color.rgb * shade
		: mix(team_color.rgb, vec3(1.0), clamp((shade - 1.0) / (1.0 / KIT_REF - 1.0), 0.0, 1.0));
	color = mix(color, kit, mask.r);
	color = mix(color, clamp(color * skin_color.rgb / max(base_skin.rgb, vec3(0.001)), 0.0, 1.0), mask.g);
	color = mix(color, clamp(color * hair_color.rgb / max(base_hair.rgb, vec3(0.001)), 0.0, 1.0), mask.b);
	COLOR = vec4(color, base.a) * tint;
}
