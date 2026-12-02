shader_type canvas_item;
render_mode unshaded;

// The Rejection over the whole screen (rejection_tear.gd). The old reality greys and stalls;
// cracks crawl out from the Wanderer (`mask`, drawn by crack_web.gd: R the open core, B the
// burning rim, G the glow round it) and part, the old world pushed away from them, and
// through them the next map shows — the real one, drawn ahead (`preview`), or black while
// it is not there yet. After the change (`arrive`) a shockwave runs out from the Wanderer
// over the new map, bending it, in a flash that fades.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D mask : repeat_disable, filter_nearest;
uniform sampler2D preview : repeat_disable, filter_nearest;
uniform bool has_preview = false;
// The Wanderer, in screen UV.
uniform vec2 origin = vec2(0.5);
uniform float time = 0.0;
// 0..1: the old reality greys, darkens and stalls.
uniform float omen = 0.0;
// 0..1: the cracks part; the old world is pushed away.
uniform float widen = 0.0;
// 0..1: colour fringes while the cracks crawl and the screen shakes.
uniform float glitch = 0.0;
// 0..1 after the change: the shockwave's run; 0 before.
uniform float arrive = 0.0;
uniform float flash = 0.0;

const vec3 CRACK = vec3(0.95, 0.9, 1.0);
const vec3 GLOW = vec3(0.62, 0.38, 1.0);
const vec3 DEEP = vec3(0.02, 0.01, 0.04);

#include "res://locations/shared/pixel_noise.gdshaderinc"

vec3 fringed(vec2 uv, float amount) {
	vec3 c;
	c.r = textureLod(screen_texture, uv + vec2(amount, 0.0), 0.0).r;
	c.g = textureLod(screen_texture, uv, 0.0).g;
	c.b = textureLod(screen_texture, uv - vec2(amount, 0.0), 0.0).b;
	return c;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 d = (uv - origin) * vec2(aspect, 1.0);
	float r = length(d);
	vec2 away = r > 0.0001 ? d / r : vec2(0.0);
	vec3 color;

	if (arrive > 0.0) {
		// The new map: a ring runs out, bending the picture and splitting its colours.
		float radius = arrive * 1.5;
		float ring = max(0.0, 1.0 - abs(r - radius) / 0.07) * (1.0 - arrive);
		vec2 bent = uv - away * ring * 0.035 / vec2(aspect, 1.0);
		color = fringed(bent, ring * 0.012);
		color += GLOW * ring * 0.55;
		// Inside the ring the world is still a little violet, settling.
		color = mix(color, color * vec3(0.85, 0.8, 1.05), step(r, radius) * (1.0 - arrive) * 0.6);
		color = mix(color, CRACK, flash);
		COLOR = vec4(color, 1.0);
	} else {
		vec4 m = textureLod(mask, UV, 0.0);
		// At the very end what is left of the old world goes too, from the Wanderer out:
		// at widen = 1 nothing of it is left.
		vec2 cell = floor(FRAGCOORD.xy / 6.0);
		float end = smoothstep(0.72, 1.0, widen);
		float fill = end > 0.0 ? end * 2.3 - (value_noise(cell * 0.15) - 0.5) * 0.12 : -1.0;
		if (r < fill - 0.04) {
			m = vec4(1.0);
		} else if (r < fill) {
			m.b = 1.0;
		}
		if (m.r > 0.5) {
			// Through the open core: the next map, or the black between realities.
			if (has_preview) {
				color = textureLod(preview, uv, 0.0).rgb;
			} else {
				vec2 cell = floor(FRAGCOORD.xy / 4.0);
				color = DEEP + vec3(0.04, 0.02, 0.08) * step(0.996, hash12(cell));
			}
		} else if (m.b > 0.5) {
			// The burning rim of a crack: each art pixel of it flickers on its own, two shades.
			vec2 spot = floor(FRAGCOORD.xy / 6.0);
			float flicker = step(0.45, hash12(spot + floor(time * 14.0)));
			color = mix(GLOW, CRACK, 0.35 + 0.65 * flicker);
		} else {
			// The old world, pushed away from the Wanderer as the cracks part.
			vec2 pushed = origin + (uv - origin) * (1.0 - widen * widen * 0.08);
			color = fringed(pushed, glitch * 0.006);
			float grey = dot(color, vec3(0.3, 0.55, 0.15));
			color = mix(color, vec3(grey) * vec3(0.85, 0.78, 1.0), omen * 0.55);
			color *= 1.0 - omen * 0.22 - widen * 0.25;
			if (m.g > 0.5) {
				color = mix(color, GLOW, 0.6);
			}
		}
		color = mix(color, CRACK, flash);
		COLOR = vec4(color, 1.0);
	}
}
