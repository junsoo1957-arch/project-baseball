shader_type canvas_item;
// PB-ART-004-R1 club kit recolour for rig parts. The colour atlas paints uniform areas in neutral grey with
// their shading; the mask atlas (same layout) marks main (R), accent (G) and pants (B) areas.
// Colours are passed as sRGB values, like the 2D canvas they draw on.
// Grey 0.62 becomes the kit colour itself, darker greys shade it and lighter greys lift it toward white.

uniform sampler2D mask_atlas : filter_linear_mipmap, repeat_disable;
uniform vec4 main_color = vec4(0.78, 0.45, 0.06, 1.0);
uniform vec4 accent_color = vec4(1.0, 0.88, 0.54, 1.0);
uniform vec4 pants_color = vec4(0.93, 0.95, 0.97, 1.0);

const float NEUTRAL = 0.62;

// Modulate only: in fragment() COLOR already holds the texture colour.
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

vec3 paint(vec3 kit, float shade) {
	float s = shade / NEUTRAL;
	return s <= 1.0 ? kit * s : mix(kit, vec3(1.0), clamp((s - 1.0) * 1.6, 0.0, 1.0));
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	vec3 mask = texture(mask_atlas, UV).rgb;
	float shade = dot(base.rgb, vec3(0.299, 0.587, 0.114));
	vec3 color = base.rgb;
	color = mix(color, paint(main_color.rgb, shade), mask.r);
	color = mix(color, paint(accent_color.rgb, shade), mask.g);
	color = mix(color, paint(pants_color.rgb, shade), mask.b);
	COLOR = vec4(color, base.a) * tint;
}
