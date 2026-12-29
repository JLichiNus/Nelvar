shader_type canvas_item;
render_mode unshaded;

// The giant fly agaric the forest throws the Wanderer out with (thicket_expulsion.gd): it
// pushes up out of the floor under them, a pale egg whose veil tears into the white warts,
// grows into a red cap on a stem, squats and springs. Seen aslant as the game sees everything:
// height goes up the screen, the ground is squashed by SLANT. Drawn in a view of its own, a
// fragment per art pixel; each pixel's ray is followed to the cap's surface.

// The view and the mushroom's foot in it, art pixels.
uniform vec2 size = vec2(160.0, 190.0);
uniform vec2 center = vec2(80.0, 150.0);
// The cap: its radius, the height of its rim over the ground, of its dome over the rim, and
// how deep the Wanderer's weight presses it in the middle. Art pixels.
uniform float wide = 58.0;
uniform float lift = 60.0;
uniform float dome = 30.0;
uniform float dent = 0.0;
uniform float stem = 8.0;
// 1: the veil covers all of it; 0: only the warts are left.
uniform float veil = 0.0;
// The radius of the torn earth round it, art pixels.
uniform float soil = 0.0;
// 0..1: the Void's light in its cracks and warts.
uniform float veins = 0.0;
// The light it stands in: the crowns' dusk at first.
uniform vec3 tint : source_color = vec3(1.0);
uniform float salt = 0.0;
uniform float time = 0.0;

#include "res://locations/shared/pixel_noise.gdshaderinc"

const float SLANT = 0.5;
const int MARCH = 28;
// The rim is this thick, the warts' cells a radius.
const float RIM = 4.0;
const float WARTS = 4.2;
const vec3 SUNWARD = vec3(0.48, -0.2, 0.85);

const vec3 RED[6] = vec3[6](vec3(70.0, 10.0, 18.0) / 255.0, vec3(112.0, 18.0, 20.0) / 255.0,
	vec3(164.0, 30.0, 24.0) / 255.0, vec3(208.0, 50.0, 34.0) / 255.0, vec3(240.0, 98.0, 68.0) / 255.0,
	vec3(255.0, 158.0, 112.0) / 255.0);
const vec3 CREAM[5] = vec3[5](vec3(92.0, 80.0, 74.0) / 255.0, vec3(150.0, 140.0, 122.0) / 255.0,
	vec3(204.0, 196.0, 178.0) / 255.0, vec3(234.0, 228.0, 212.0) / 255.0, vec3(255.0, 252.0, 240.0) / 255.0);
const vec3 EARTH[4] = vec3[4](vec3(30.0, 20.0, 16.0) / 255.0, vec3(56.0, 38.0, 26.0) / 255.0,
	vec3(88.0, 62.0, 40.0) / 255.0, vec3(126.0, 94.0, 60.0) / 255.0);
const vec3 MOSS = vec3(84.0, 116.0, 46.0) / 255.0;
const vec3 OUTLINE = vec3(40.0, 22.0, 26.0) / 255.0;
const vec3 VOID_DIM = vec3(0.38, 0.22, 0.72);
const vec3 VOID_GLOW = vec3(0.68, 0.46, 1.0);
const vec3 VOID_CORE = vec3(1.0, 0.95, 1.0);

vec3 red(float level, vec2 pixel) {
	return RED[int(clamp(level * 6.0 + (bayer(pixel) + 0.5) / 16.0 - 0.5, 0.0, 5.0))];
}

vec3 cream(float level, vec2 pixel) {
	return CREAM[int(clamp(level * 5.0 + (bayer(pixel) + 0.5) / 16.0 - 0.5, 0.0, 4.0))];
}

// The cap's height over its rim at `at` (from its middle, over the ground's plan).
float cap(vec2 at) {
	float r = length(at) / wide;
	if (r >= 1.0) {
		return 0.0;
	}
	return dome * pow(1.0 - pow(r, 2.3), 0.62) - dent * exp(-r * r * 7.0);
}

// The nearest wart: xy the way from its middle in cells, z how far inside it (negative: out).
vec3 wart(vec2 at) {
	vec2 p = at / wide * WARTS + salt;
	vec2 cell = floor(p);
	vec3 best = vec3(0.0, 0.0, -9.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = cell + vec2(float(i), float(j));
			vec3 h = hash32(c + 3.0);
			vec2 off = p - c - 0.2 - h.xy * 0.6;
			float reach = mix(0.14 + h.z * 0.2, 0.86, veil * veil);
			float inside = reach * (0.86 + 0.28 * value_noise(p * 5.0)) - length(off);
			if (inside > best.z) {
				best = vec3(off / reach, inside);
			}
		}
	}
	return best;
}

// The cap at this pixel's ray (`q` from the foot); a = 0: missed.
vec4 cap_color(vec2 pixel, vec2 q) {
	if (abs(q.x) >= wide) {
		return vec4(0.0);
	}
	// The near edge of the rim, then away from the eye: height falls along the ray by SLANT.
	float edge = sqrt(wide * wide - q.x * q.x);
	float over = -q.y - lift;
	float front = edge * SLANT + over;
	if (front < 0.0) {
		// Under the rim: its own thickness, the ends of the gills in it.
		float down = -front;
		if (down > RIM || down > lift + edge * SLANT) {
			return vec4(0.0);
		}
		if (down > RIM - 1.0) {
			return vec4(OUTLINE, 1.0);
		}
		return vec4(down < 1.0 ? red(0.22, pixel) : cream(mod(pixel.x, 3.0) < 1.0 ? 0.15 : 0.42 + 0.15 * q.x / wide, pixel), 1.0);
	}
	float y = edge;
	float before = y;
	float pace = 2.0 * edge / float(MARCH);
	bool hit = false;
	for (int i = 0; i <= MARCH; i++) {
		if (y * SLANT + over <= cap(vec2(q.x, y))) {
			hit = true;
			break;
		}
		before = y;
		y -= pace;
	}
	if (!hit) {
		return vec4(0.0);
	}
	for (int i = 0; i < 5; i++) {
		float middle = (before + y) * 0.5;
		if (middle * SLANT + over <= cap(vec2(q.x, middle))) {
			y = middle;
		} else {
			before = middle;
		}
	}
	vec2 at = vec2(q.x, y);
	// Still under the ground.
	if (lift + cap(at) <= 0.0) {
		return vec4(0.0);
	}
	vec3 normal = normalize(vec3(cap(at - vec2(1.0, 0.0)) - cap(at + vec2(1.0, 0.0)),
		cap(at - vec2(0.0, 1.0)) - cap(at + vec2(0.0, 1.0)), 2.0));
	if (dot(normal, vec3(0.0, 1.0, SLANT)) < 0.1 || abs(q.x) > wide - 1.2) {
		return vec4(OUTLINE, 1.0);
	}
	float lit = dot(normal, normalize(SUNWARD));
	float r = length(at) / wide;
	vec3 white = wart(at);
	float level = 0.12 + lit * 0.62 + (value_noise(at * 0.12 + salt) - 0.5) * 0.14 - 0.16 * smoothstep(0.75, 1.0, r);
	vec3 color;
	if (white.z > 0.0) {
		// A scrap of the veil, raised: lit from the upper right.
		float raised = dot(white.xy, vec2(0.6, -0.6)) * (1.0 - veil);
		color = cream(0.28 + lit * 0.5 + raised * 0.4, pixel);
		if (veins > 0.0 && white.z < 0.1 && veins > hash12(floor(white.xy * 3.0) + floor(at * 0.2)) * 0.8) {
			color = VOID_GLOW;
		}
	} else {
		color = red(level, pixel);
		if (white.z > -0.09 && dot(white.xy, vec2(-0.6, 0.6)) > 0.3) {
			color = red(level - 0.28, pixel);
		}
		// The gaps between the veil's scraps, and later cracks from the middle out.
		float gap = veil > 0.05 ? smoothstep(-0.14, -0.02, white.z) * veil : 0.0;
		vec2 bent = at + (value_noise(at * 0.12) - 0.5) * 14.0;
		float line = abs(value_noise(bent * 0.075 + 40.0 + salt) - 0.5);
		float here = veins * 1.5 - r * 0.6 - value_noise(at * 0.05 + 9.0) * 0.5;
		if (here > 0.0) {
			float broad = min(here * 0.07, 0.036);
			if (line < broad * 0.4) {
				color = VOID_CORE;
			} else if (line < broad) {
				color = VOID_GLOW;
			} else if (line < broad * 2.2) {
				color = mix(color, VOID_DIM, 0.6);
			}
		}
		if (gap > 0.35) {
			color = mix(RED[1], VOID_GLOW, 0.75);
		}
	}
	return vec4(color, 1.0);
}

vec4 stem_color(vec2 pixel, vec2 q) {
	float up = -q.y;
	// The skirt, what is left of the veil round the stem.
	float skirt_at = lift * 0.68;
	float broad = stem * 1.75;
	if (lift > 24.0 && abs(q.x) < broad) {
		float bow = sqrt(1.0 - q.x * q.x / (broad * broad));
		float top = skirt_at - bow * broad * SLANT * 0.6;
		float hem = top - 6.0 - 1.5 * sin(q.x * 1.1);
		if (up < top && up > hem) {
			if (up < hem + 1.0) {
				return vec4(OUTLINE, 1.0);
			}
			return vec4(cream(0.62 + 0.3 * q.x / broad - (mod(pixel.x, 4.0) < 1.0 ? 0.22 : 0.0), pixel), 1.0);
		}
		if (up <= hem && up > hem - 3.0 && abs(q.x) < stem) {
			return vec4(cream(0.16 + 0.12 * q.x / stem, pixel), 1.0);
		}
	}
	float here = stem + 5.0 * exp(-max(up, 0.0) / 9.0);
	if (abs(q.x) >= here || up > lift || up < -sqrt(1.0 - q.x * q.x / (here * here)) * here * SLANT) {
		return vec4(0.0);
	}
	float u = q.x / here;
	if (abs(q.x) > here - 1.0) {
		return vec4(OUTLINE, 1.0);
	}
	float level = 0.52 + 0.34 * u + (value_noise(vec2(q.x * 0.9, up * 0.09) + salt) - 0.5) * 0.3
		- 0.34 * smoothstep(lift - 16.0, lift, up);
	// Rings of scales at the bulb.
	if (up < 14.0 && mod(up + floor(value_noise(vec2(q.x * 0.4, 2.0)) * 3.0), 5.0) < 1.0) {
		level -= 0.24;
	}
	float line = abs(value_noise(vec2(q.x * 0.22, up * 0.05) + 70.0 + salt) - 0.5);
	if (line < 0.035 * veins && up < lift * veins * 1.4) {
		return vec4(line < 0.014 ? VOID_CORE : VOID_GLOW, 1.0);
	}
	return vec4(cream(level, pixel), 1.0);
}

// The torn earth: a ring of clods, `near` the half of it in front of the mushroom.
vec4 soil_color(vec2 pixel, vec2 q, bool near) {
	if (soil <= 1.0) {
		return vec4(0.0);
	}
	float clod = value_noise(q * vec2(0.24, 0.4) + salt + 20.0);
	// The clods stand up from the ground they lie on.
	vec2 ground = vec2(q.x, (q.y + 2.0 + clod * 4.0) / SLANT);
	if ((ground.y > 0.0) != near) {
		return vec4(0.0);
	}
	float r = length(ground) / soil;
	float outer = 1.0 + (value_noise(q * 0.3 + salt) - 0.5) * 0.5;
	if (r > outer || r < 0.45) {
		return vec4(0.0);
	}
	if (hash12(floor(q / 2.0) + salt) > 1.6 - r * 0.9) {
		return vec4(0.0);
	}
	float level = clod * 0.9 + 0.12 * q.x / soil + (r < 0.62 ? -0.25 : 0.1);
	if (level > 0.62 && hash12(floor(q / 3.0) + 5.0) < 0.4) {
		return vec4(MOSS, 1.0);
	}
	return vec4(EARTH[int(clamp(level * 4.0 + (bayer(pixel) + 0.5) / 16.0 - 0.5, 0.0, 3.0))], 1.0);
}

void fragment() {
	vec2 pixel = floor(UV * size);
	vec2 q = pixel + 0.5 - center;
	vec4 color = cap_color(pixel, q);
	if (color.a == 0.0) {
		color = soil_color(pixel, q, true);
	}
	if (color.a == 0.0 && lift > 0.0) {
		color = stem_color(pixel, q);
	}
	if (color.a == 0.0) {
		color = soil_color(pixel, q, false);
	}
	color.rgb *= tint;
	if (color.a == 0.0) {
		// Its shadow, down to the left, paler as it goes up.
		vec2 ground = vec2(q.x, q.y / SLANT) + vec2(0.35, -0.3) * max(lift, 0.0);
		float r = length(ground) / (wide * 1.05);
		if (r < 1.0 && lift + dome > 6.0 && (1.25 - r) * 16.0 > bayer(pixel)) {
			color = vec4(0.03, 0.04, 0.05, mix(0.5, 0.34, clamp(lift / 70.0, 0.0, 1.0)));
		}
	}
	COLOR = color;
}
