shader_type canvas_item;
render_mode unshaded;

// A splash of lava over the volcano's shore (NelvarLavaSplashes), in art pixels round
// the spot where it comes over: first the lava there bulges and bubbles; then a tongue
// of fresh lava lies on the rock, churning; it sets into a dark crust whose seams glow
// and dim; the crust fades away. Drawn over the floor (or a floe), discarded elsewhere.
// A fire hopper's blot (round_px > 0) is a disc instead: while it warns, glowing cracks
// spread over the rock from its middle; then the same lava, crust and fading. A Fire Giant's
// crack (crack_width_px > 0) is a strip along crack_px: while it warns a thin glowing crack
// runs along it from its start; then the lava comes out along the whole strip.

uniform float time = 0.0;
uniform float age = 0.0;
// Inland, away from the lava; the tongue's reach and width, art pixels; the decal's side.
uniform vec2 direction = vec2(0.0, 1.0);
uniform float reach_px = 20.0;
uniform float width_px = 30.0;
uniform float size_px = 41.0;
uniform vec2 seed_offset;
// The warning's length (WARN_TIME for the shore's splashes); a blot's radius, 0 for a tongue.
uniform float warn_time = 1.3;
uniform float round_px = 0.0;
// How long the crust cools and fades (a blot's are shorter).
uniform float cool_time = 8.0;
uniform float fade_time = 20.0;
// A crack: its end from the origin and its width, art pixels (0: not a crack).
uniform vec2 crack_px = vec2(0.0);
uniform float crack_width_px = 0.0;

#include "res://locations/fire/common/fire_common.gdshaderinc"

const float FRESH_TIME = 3.0;

void fragment() {
	vec2 cell = floor(UV * size_px);
	vec2 p = cell - floor(size_px * 0.5) + 0.5;
	vec2 np = cell + seed_offset;
	float u = dot(p, direction);
	float v = dot(p, vec2(-direction.y, direction.x));
	// The tongue: half an ellipse inland from the shore, with a ragged front.
	float rag = (value_noise(np * 0.35) - 0.5) * 0.35 + (value_noise(vec2(v * 0.5, 3.0)) - 0.5) * 0.25;
	float along = max(u, 0.0) / reach_px;
	float across = v / (width_px * 0.5);
	float shape = along * along + across * across + rag;
	bool round_blot = round_px > 0.0;
	if (round_blot) {
		float d = length(p) / round_px;
		shape = d * d + rag * 0.8;
		u = 0.0;
	}
	bool crack = crack_width_px > 0.0;
	float crack_t = 0.0;
	float crack_line = 0.0;
	if (crack) {
		float len2 = max(dot(crack_px, crack_px), 0.0001);
		crack_t = clamp(dot(p, crack_px) / len2, 0.0, 1.0);
		vec2 off = p - crack_px * crack_t;
		vec2 normal = normalize(vec2(-crack_px.y, crack_px.x));
		float jag = (value_noise(vec2(crack_t * sqrt(len2) * 0.35, 7.0)) - 0.5) * 2.2;
		crack_line = abs(dot(off, normal) - jag);
		float d = crack_line / (crack_width_px * 0.5);
		if (crack_t <= 0.0 || crack_t >= 1.0) {
			d = max(d, length(off) / (crack_width_px * 0.5));
		}
		shape = d * d + rag * 0.5;
		u = 0.0;
	}
	if (crack && age < warn_time) {
		// A thin crack glows along the line, running out from its start.
		float swell = age / warn_time;
		if (crack_line > 0.9 || crack_t > swell * 1.15 + 0.04) {
			discard;
		}
		float flicker = hash12(cell + floor(time * 9.0) * 5.3);
		COLOR = vec4(flicker < 0.3 + swell * 0.4 ? PAL[LAVA + 5] : PAL[LAVA + 3], 1.0);
	} else if (round_blot && age < warn_time) {
		// The rock cracks from the middle out; the seams glow brighter as it comes.
		float swell = age / warn_time;
		float d = length(p) / round_px + (value_noise(np * 0.5) - 0.5) * 0.2;
		vec3 c = cells(np / 3.0);
		// A dim broken ring shows the reach from the start; the dashes close up.
		float rim = abs(length(p) - round_px);
		float dash = fract(atan(p.y, p.x) / 6.2832 * round_px * 0.5);
		if (rim < 0.6 && dash < 0.45 + swell * 0.55) {
			COLOR = vec4(PAL[LAVA + 1], 1.0);
		} else {
			if (d > 0.15 + swell * 0.9 || c.y > 0.05 + swell * 0.05) {
				discard;
			}
			float flicker = hash12(cell + floor(time * 9.0) * 5.3);
			COLOR = vec4(flicker < 0.2 + swell * 0.4 ? PAL[LAVA + 5] : PAL[LAVA + 3], 1.0);
		}
	} else if (age < warn_time) {
		// The lava at the shore swells and bubbles; nothing is on the rock yet.
		float swell = age / warn_time;
		float bulge = length(vec2(min(u, 0.0) / (width_px * 0.35), across));
		if (u > 1.0 || bulge > 0.4 + swell * 0.6) {
			discard;
		}
		float churn = hash12(cell + floor(time * (5.0 + swell * 8.0)) * 3.7);
		if (churn > 0.25 + swell * 0.55) {
			discard;
		}
		COLOR = vec4(churn < 0.12 + swell * 0.2 ? PAL[LAVA + 5] : PAL[LAVA + 4], 1.0);
	} else {
		if (shape > 1.0 || u < -2.0) {
			discard;
		}
		float t = age - warn_time;
		vec3 color;
		if (t < FRESH_TIME) {
			// Fresh lava, churning, its front darker as it slows.
			vec3 floe = cells((np + direction * t * 3.0) / 4.0);
			float level = 0.75 - shape * 0.35 - t / FRESH_TIME * 0.2 + (value_noise(np * 0.3 + t) - 0.5) * 0.3;
			color = ramp(LAVA, 6, level, cell);
			if (floe.y < 0.06) {
				color = PAL[LAVA + 5];
			}
			if (shape > 0.82) {
				color = PAL[LAVA + 1];
			}
		} else {
			// A crust with glowing seams that dim as it cools, then fades away.
			float cool = clamp((t - FRESH_TIME) / cool_time, 0.0, 1.0);
			vec3 c = cells(np / 3.0);
			color = ramp(CRUST, 3, 0.2 + c.z * 0.6, cell);
			if (c.y < 0.1 * (1.0 - cool) + 0.02) {
				color = cool < 0.4 ? PAL[LAVA + 2] : (cool < 0.8 ? PAL[LAVA + 1] : PAL[LAVA]);
			}
			if (shape > 0.86) {
				color = PAL[CRUST];
			}
			float gone = clamp((t - FRESH_TIME - cool_time) / fade_time, 0.0, 1.0);
			if (gone * 16.0 > bayer(cell) + 0.5 - shape * 4.0) {
				discard;
			}
		}
		COLOR = vec4(color, 1.0);
	}
}
