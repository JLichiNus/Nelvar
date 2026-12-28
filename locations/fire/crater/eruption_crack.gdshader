shader_type canvas_item;
render_mode unshaded;

// A crack the lava shines through before the volcano throws the Wanderer out
// (eruption_crack.gd). The texture is its map, a texel per art pixel: R how far along the
// crack the pixel lies (0 the middle, 1 the tips), G what it is (1 the open core, 0.6 its
// charred rim, 0.3 the rock warmed round it), A 0 where there is no crack.

// How far it has opened, in the units of R.
uniform float reach = 0.0;
// 0..1: how hot it burns.
uniform float heat = 0.5;
uniform float time = 0.0;

const vec3 LAVA[6] = vec3[6](vec3(118.0, 26.0, 20.0) / 255.0, vec3(170.0, 44.0, 24.0) / 255.0,
	vec3(214.0, 80.0, 32.0) / 255.0, vec3(246.0, 132.0, 52.0) / 255.0,
	vec3(255.0, 196.0, 96.0) / 255.0, vec3(255.0, 238.0, 164.0) / 255.0);
const vec3 RIM = vec3(24.0, 14.0, 18.0) / 255.0;
const vec3 WARM = vec3(150.0, 48.0, 26.0) / 255.0;
const vec3 VOID_GLOW = vec3(0.62, 0.38, 1.0);
const vec3 VOID_CORE = vec3(0.95, 0.9, 1.0);

#include "res://locations/shared/pixel_noise.gdshaderinc"

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	float open = reach - texel.r;
	if (texel.a < 0.5 || open < 0.0) {
		discard;
	}
	vec2 p = floor(UV / TEXTURE_PIXEL_SIZE);
	float churn = value_noise(p * 0.35 + vec2(0.0, time * 1.8));
	vec4 color;
	if (texel.g > 0.8) {
		// White-hot where it has only just opened; the Void glints in it here and there.
		float level = heat * 0.75 + (churn - 0.5) * 0.7 + smoothstep(0.14, 0.0, open) * 0.8;
		color = vec4(LAVA[int(clamp(level, 0.0, 0.999) * 6.0)], 1.0);
		float vein = value_noise(p * 0.16 + vec2(time * 0.5, 7.0));
		if (vein > 0.68) {
			color.rgb = hash12(p + floor(time * 9.0)) > 0.7 ? VOID_CORE : VOID_GLOW;
		}
	} else if (texel.g > 0.45) {
		color = vec4(heat * churn > 0.42 ? LAVA[0] : RIM, 1.0);
	} else {
		float glow = heat * (0.35 + 0.4 * churn);
		color = vec4(WARM, step(bayer(p) + 0.5, glow * 16.0) * 0.55);
	}
	COLOR = color;
}
