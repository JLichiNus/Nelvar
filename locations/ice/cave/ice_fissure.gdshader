shader_type canvas_item;
render_mode unshaded;

// A crack running over the cave's floor as the reality tears (ice_fissure.gd). The texture is
// its map, a texel per art pixel: R how far along the crack the pixel lies (0 where it starts,
// 1 its tip), G what it is (1 the open crack, 0.6 the lit lip under it, 0.3 the shade over it),
// A 0 where there is no crack.

// How far it has run, in the units of R.
uniform float reach = 0.0;
// 0..1: how bright the Void shines in it.
uniform float glow = 0.4;
uniform float time = 0.0;

const vec3 DEEP = vec3(10.0, 16.0, 38.0) / 255.0;
const vec3 LIP = vec3(226.0, 244.0, 252.0) / 255.0;
const vec3 SHADE = vec3(24.0, 40.0, 72.0) / 255.0;
const vec3 VOID_DIM = vec3(0.38, 0.22, 0.72);
const vec3 VOID_GLOW = vec3(0.68, 0.46, 1.0);
const vec3 VOID_CORE = vec3(1.0, 0.95, 1.0);

#include "res://locations/shared/pixel_noise.gdshaderinc"

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	float open = reach - texel.r;
	if (texel.a < 0.5 || open < 0.0) {
		discard;
	}
	vec2 p = floor(UV / TEXTURE_PIXEL_SIZE);
	// White where it has only just split.
	float fresh = smoothstep(0.1, 0.0, open);
	vec4 color;
	if (texel.g > 0.8) {
		float level = glow * 0.9 + (value_noise(p * 0.17 + vec2(time * 0.7, time * 0.4)) - 0.5) * 0.9 + fresh;
		color.rgb = level > 0.92 ? VOID_CORE : (level > 0.55 ? VOID_GLOW : (level > 0.25 ? VOID_DIM : DEEP));
		color.a = 1.0;
	} else if (texel.g > 0.45) {
		color = vec4(LIP, 0.85);
	} else {
		color = vec4(mix(SHADE, LIP, fresh), 0.7);
	}
	COLOR = color;
}
