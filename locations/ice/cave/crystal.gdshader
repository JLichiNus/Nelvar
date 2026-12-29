shader_type canvas_item;
render_mode unshaded;

// The ice crystals the cave seals the Wanderer in (cave_expulsion.gd): hexagonal prisms with a
// pointed top, flat faces lit from the upper right, seen aslant as the game sees everything. The
// great one is clear: the view is drawn twice, behind the Wanderer (`front` off: the ones behind
// them and the great one's far side) and before them (on: its near side, the ones in front).
// Drawn in a view of its own, a fragment per art pixel.

const int MOST = 14;

// The view and the Wanderer's feet in it, art pixels.
uniform vec2 size = vec2(176.0, 150.0);
uniform vec2 center = vec2(88.0, 116.0);
uniform bool front = false;
// Far to near. Each: its foot from the Wanderer's feet (xy), its lean, its half-width; its
// length, its point's, how much of it is out (0..1).
uniform int count = 0;
uniform vec4 spots[MOST];
uniform vec3 bodies[MOST];
// Which of them holds the Wanderer.
uniform int great = 0;
// 0..1: the glint passing over; the Void's cracks out from the Wanderer.
uniform float glint = 0.0;
uniform float cracks = 0.0;
uniform float salt = 0.0;
uniform float time = 0.0;

#include "res://locations/shared/pixel_noise.gdshaderinc"

const vec3 VOID_GLOW = vec3(0.68, 0.46, 1.0);
const vec3 VOID_CORE = vec3(1.0, 0.95, 1.0);

const vec3 ICE[9] = vec3[9](vec3(10.0, 18.0, 38.0) / 255.0, vec3(18.0, 32.0, 60.0) / 255.0,
	vec3(30.0, 52.0, 88.0) / 255.0, vec3(48.0, 80.0, 122.0) / 255.0, vec3(78.0, 124.0, 174.0) / 255.0,
	vec3(106.0, 156.0, 200.0) / 255.0, vec3(140.0, 190.0, 222.0) / 255.0, vec3(180.0, 220.0, 238.0) / 255.0,
	vec3(222.0, 242.0, 250.0) / 255.0);
// Where the cracks come from: the Wanderer's middle.
const vec2 HEART = vec2(0.0, -24.0);
const int RAYS = 9;

// How far aside ray `k` is `r` from where it begins: straight runs, sharp turns.
float jag(float r, float k) {
	float t = r / 11.0;
	float i = floor(t);
	return (mix(hash12(vec2(i, k + salt)), hash12(vec2(i + 1.0, k + salt)), t - i) - 0.5) * 11.0 * min(t, 1.0);
}

// How far `q` is from the cracks that run through the ice from the Wanderer out, `far` 0..1.
float crack_off(vec2 q, float far) {
	vec2 rel = q - HEART;
	float best = 99.0;
	for (int i = 0; i < RAYS; i++) {
		float k = float(i) * 7.0;
		float angle = (float(i) + 0.7 * hash12(vec2(k, salt))) * 6.2831 / float(RAYS);
		vec2 way = vec2(cos(angle), sin(angle));
		vec2 side = vec2(-way.y, way.x);
		float r = dot(rel, way);
		float reach = (52.0 + 44.0 * hash12(vec2(k + 1.0, salt))) * far;
		if (r > 5.0 && r < reach) {
			best = min(best, abs(dot(rel, side) - jag(r, k)));
		}
		// It forks once, to one side.
		float fork = 14.0 + 16.0 * hash12(vec2(k + 2.0, salt));
		float turn = hash12(vec2(k + 3.0, salt)) < 0.5 ? 0.75 : -0.75;
		vec2 from = rel - way * fork - side * jag(fork, k);
		vec2 off = vec2(cos(angle + turn), sin(angle + turn));
		float along = dot(from, off);
		if (along > 0.0 && along < (reach - fork) * 0.7) {
			best = min(best, abs(dot(from, vec2(-off.y, off.x)) - jag(along, k + 4.0)));
		}
	}
	return best;
}

vec3 ice(float level, vec2 pixel) {
	return ICE[int(clamp(level * 8.0 + (bayer(pixel) + 0.5) / 16.0, 0.0, 8.0))];
}

// Crystal `i` at this pixel; a = 0: not there.
vec4 crystal(int i, vec2 pixel, vec2 q) {
	float out_of = bodies[i].z;
	if (out_of <= 0.02) {
		return vec4(0.0);
	}
	float wide = max(spots[i].w * min(0.45 + 0.55 * out_of, 1.1), 1.5);
	float tall = bodies[i].x * out_of;
	float point = bodies[i].y * min(out_of, 1.0);
	vec2 axis = normalize(vec2(spots[i].z, -1.0));
	vec2 p = q - spots[i].xy;
	float u = dot(p, axis);
	float v = dot(p, vec2(-axis.y, axis.x));
	if (abs(v) >= wide || u >= tall + point) {
		return vec4(0.0);
	}
	// The near edge of its foot, and of its shoulders: a hexagon seen aslant.
	float brink = -0.42 * wide * clamp((wide - abs(v)) / (wide * 0.55), 0.0, 1.0);
	if (u < brink) {
		return vec4(0.0);
	}
	float apex = wide * 0.16;
	float t = clamp((u - tall) / point, 0.0, 1.0);
	float left = mix(-wide, apex, t);
	float right = mix(wide, apex, t);
	if (v <= left || v >= right) {
		return vec4(0.0);
	}
	bool on_point = u > tall + brink;
	float ti = clamp((u - tall + 0.42 * wide) / (point + 0.42 * wide), 0.0, 1.0);
	float ridge_a = mix(-0.45 * wide, apex, ti);
	float ridge_b = mix(0.45 * wide, apex, ti);
	bool is_great = i == great;
	bool rim = v - left < 1.0 || right - v < 1.0 || u - brink < 1.0;
	int face = v < ridge_a ? 0 : (v < ridge_b ? 1 : 2);
	float level = face == 0 ? 0.36 : (face == 1 ? 0.56 : 0.78);
	if (on_point) {
		level += face == 0 ? 0.12 : 0.24;
	}
	float seed = float(i) * 17.0 + salt;
	// Clouds and planes in the ice, along it.
	float streak = value_noise(vec2(v * 0.42 + seed, u * 0.05));
	level += (streak - 0.5) * 0.3;
	bool plane = fract((u + v * (face == 0 ? -1.3 : 1.3) + seed) / 27.0) < 0.07;
	if (plane && wide > 6.0) {
		level += 0.16;
	}
	// Dark at the heart of it, rimed at the foot.
	level -= 0.1 * smoothstep(0.0, 0.5, u / max(tall, 1.0)) * (1.0 - t);
	level += 0.34 * smoothstep(9.0, 0.0, u - brink);
	bool ridge = wide > 3.5 && (abs(v - ridge_a) < 0.6 || abs(v - ridge_b) < 0.6
		|| (on_point && u - tall - brink < 1.0));
	bool lit = abs(u + v * 0.7 - glint * 170.0 + 30.0) < 4.0 && glint > 0.0 && glint < 1.0;
	vec3 color = ice(level + (lit ? 0.35 : 0.0), pixel);
	float alpha = 1.0;
	if (is_great) {
		if (front) {
			alpha = face == 0 ? 0.4 : (face == 1 ? 0.06 : 0.34);
			alpha += (on_point ? 0.35 : 0.0) + (streak > 0.7 && face != 1 ? 0.22 : 0.0) + (lit || plane ? 0.26 : 0.0)
				+ 0.5 * smoothstep(9.0, 0.0, u - brink);
		} else {
			// Its far side: the depth the Wanderer is seen against.
			// and the pale light round them.
			float halo = smoothstep(27.0, 9.0, length((q - HEART) * vec2(1.25, 1.0)));
			color = ice(level * 0.6 + 0.04 + 0.42 * halo, pixel);
		}
	}
	if (ridge && !(is_great && !front)) {
		color = ICE[face == 0 && !on_point ? 6 : 8];
		alpha = is_great ? 0.85 : 1.0;
	}
	if (rim) {
		color = v >= right - 1.0 && on_point ? ICE[8] : ICE[1];
		alpha = 1.0;
	}
	if (cracks > 0.0 && (front || !is_great)) {
		// The Void's light through the ice, and the cracks it breaks along.
		float from = length(q - HEART);
		float reach = cracks * 105.0 + (value_noise(q * 0.09 + salt) - 0.5) * 26.0;
		float off = crack_off(q, cracks);
		if (off < 0.65) {
			return vec4(from < 60.0 * cracks ? VOID_CORE : VOID_GLOW, 1.0);
		}
		if (off < 1.7 && from < 46.0 * cracks) {
			return vec4(VOID_GLOW, 1.0);
		}
		if (from < reach && !rim) {
			float glow = (1.0 - from / reach) * cracks * 0.75;
			if (glow * 16.0 > bayer(pixel)) {
				color = mix(color, VOID_GLOW, 0.6);
				alpha = max(alpha, 0.5);
			}
		}
	}
	return vec4(color, min(alpha, 1.0));
}

void fragment() {
	vec2 pixel = floor(UV * size);
	vec2 q = pixel + 0.5 - center;
	vec4 color = vec4(0.0);
	for (int i = 0; i < count; i++) {
		if (front ? i < great : i > great) {
			continue;
		}
		vec4 here = crystal(i, pixel, q);
		if (here.a > 0.0) {
			float a = here.a + color.a * (1.0 - here.a);
			color = vec4((here.rgb * here.a + color.rgb * color.a * (1.0 - here.a)) / a, a);
		}
	}
	if (!front && color.a == 0.0) {
		// Their shadow, down to the left.
		float out_of = bodies[great].z;
		float r = length((q + vec2(9.0, -3.0)) / vec2(52.0, 21.0));
		if (r < 1.0 && (1.0 - r) * 26.0 * out_of > bayer(pixel)) {
			color = vec4(ICE[0], 0.45);
		}
	}
	COLOR = color;
}
