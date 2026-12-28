// The lava's surface: swirled brighter and darker in broad flat bands. The lake
// (crater_ground.gdshader) and the lava that floods the map before the eruption
// (eruption_lava.gdshader) are the same, so the flood has no seam at the shore.
//
// Include it after fire_common.gdshaderinc.

const vec3 VOID_GLOW = vec3(0.62, 0.38, 1.0);
const vec3 VOID_CORE = vec3(0.95, 0.9, 1.0);

float lava_swirl(vec2 np) {
	return value_noise(np / 22.0) * 0.7 + value_noise(np / 9.0 + 3.0) * 0.3;
}

vec3 lava_tone(float heat) {
	return heat < 0.4 ? PAL[LAVA + 2] : (heat < 0.64 ? PAL[LAVA + 3] : (heat < 0.84 ? PAL[LAVA + 4] : PAL[LAVA + 5]));
}

// The lava rising, `rise` 0..1: brighter, churning, bubbles bursting all over it, and veins of
// the Void opening in it. `heat` is that of the lava lying still there.
vec3 risen_lava(vec2 np, float heat, float rise, float now) {
	float churn = value_noise(np / 7.0 + vec2(now * 0.7, -now * 1.1)) - 0.5;
	vec3 color = lava_tone(heat + rise * (0.14 + churn * 0.42));
	// Bubbles: a dark ring opening round a bright one, each in its own cell and time.
	vec2 cell = floor(np / 14.0);
	vec3 h = hash32(cell + 5.0);
	float turn = now * (0.7 + h.z * 0.9) + h.x * 9.0;
	float age = fract(turn);
	if (hash12(cell + floor(turn) * 3.7) < rise * 0.26) {
		vec2 middle = (cell + 0.35 + h.xy * 0.3) * 14.0;
		float d = length((np - middle) * vec2(1.0, 1.25)) - age * (2.0 + h.y * 4.0);
		if (abs(d) < 0.7) {
			color = age < 0.75 ? PAL[LAVA + 5] : PAL[LAVA + 4];
		} else if (d < 0.0 && age < 0.75) {
			color = PAL[LAVA + 3];
		} else if (d < 1.6) {
			color = PAL[LAVA + 2];
		}
	}
	float vein = abs(value_noise(np * vec2(0.036, 0.047) + vec2(now * 0.12, 70.0)) - 0.5);
	float here = value_noise(np * 0.017 + 23.0) + rise * 0.45;
	if (here > 0.86) {
		float wide = 0.019 * min((here - 0.86) * 9.0, 1.0);
		if (vein < wide * 0.4) {
			color = VOID_CORE;
		} else if (vein < wide) {
			color = VOID_GLOW;
		}
	}
	return color;
}

// The lava swollen over the brim: a lip along the shore, `depth` art pixels from it, bright on
// its crest, its face in shade. It heaves; the shore stays where it is.
vec3 swollen_shore(vec3 color, vec2 np, float depth, float rise, float now) {
	float heave = value_noise(np * 0.06 + vec2(now * 0.5, 0.0));
	float crest = (1.4 + 4.6 * heave) * smoothstep(0.0, 0.7, rise);
	if (depth < crest - 0.8) {
		return PAL[LAVA + 2];
	}
	if (depth < crest + 0.6) {
		return heave > 0.42 ? PAL[LAVA + 5] : PAL[LAVA + 4];
	}
	if (depth < crest + 3.0) {
		return PAL[LAVA + 4];
	}
	return color;
}
