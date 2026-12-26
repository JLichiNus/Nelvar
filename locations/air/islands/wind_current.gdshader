shader_type canvas_item;
// The wind of a current of the islands (NelvarWindCurrent): its streaks, chevrons and leaves,
// the Wanderer's shadow on it and the swirls at its mouths. Every art pixel of them is a quad
// of one mesh (NelvarWindCurrent._wind_mesh()), put in its place here: found in GDScript and
// drawn as hundreds of rectangles a frame, four currents in view took a weak PC milliseconds.
//
// A vertex: VERTEX its corner of the quad (0..1), UV.x what it is a pixel of (KIND_*), UV.y
// whose wind (WIND_*), COLOR its colour, CUSTOM0 and CUSTOM1 what is said at each kind below.

const float KIND_STREAK = 0.0;
const float KIND_CHEVRON = 1.0;
const float KIND_LEAF = 2.0;
const float KIND_SHADOW = 3.0;

/// Calm, out from the first end and from the second; carrying, its whole length.
const float WIND_FIRST = 0.0;
const float WIND_SECOND = 1.0;

/// An art pixel, world units.
uniform float texel = 4.0;
uniform float half_width = 32.0;
uniform float chevron_every = 56.0;
/// The swirl's radius, and how fast it turns (radians a second).
uniform float swirl = 22.0;
uniform float swirl_turn = 8.8;
/// Its points, a texel each: x, y, how far along it the point is.
uniform sampler2D path : filter_nearest, repeat_disable;
uniform int path_points = 2;
uniform float whole = 1.0;
/// The swirls' middles: at the first end (xy) and at the second (zw).
uniform vec4 mouths = vec4(0.0);
/// How far its wind has run, carrying and calm; which way it carries; how much of it carries.
uniform float run = 0.0;
uniform float calm = 0.0;
uniform float sense = 1.0;
uniform float blow = 0.0;
uniform float clock = 0.0;
/// The Wanderer's ground point while it carries them.
uniform vec2 rider = vec2(0.0);
uniform bool ridden = false;

/// The segment of the path `along` it: the point it starts at.
int segment(float along) {
	int last = path_points - 2;
	int i = clamp(int(along / whole * float(path_points - 1)), 0, last);
	while (i > 0 && texelFetch(path, ivec2(i, 0), 0).z >= along) {
		i--;
	}
	while (i < last && texelFetch(path, ivec2(i + 1, 0), 0).z < along) {
		i++;
	}
	return i;
}

vec2 point_at(float along) {
	along = clamp(along, 0.0, whole);
	int i = segment(along);
	vec3 a = texelFetch(path, ivec2(i, 0), 0).xyz;
	vec3 b = texelFetch(path, ivec2(i + 1, 0), 0).xyz;
	return mix(a.xy, b.xy, (along - a.z) / max(b.z - a.z, 0.0001));
}

vec2 way_at(float along) {
	int i = segment(clamp(along, 0.0, whole));
	return normalize(texelFetch(path, ivec2(i + 1, 0), 0).xy - texelFetch(path, ivec2(i, 0), 0).xy);
}

vec2 left_of(vec2 way) {
	return vec2(way.y, -way.x);
}

/// It comes up near the end it blows from and dies down by `reach`.
float faded(float gone, float reach) {
	return smoothstep(20.0, 80.0, gone) * smoothstep(0.0, 70.0, reach - gone);
}

void vertex() {
	float kind = UV.x;
	vec2 at = vec2(0.0);
	bool seen = true;
	if (kind < KIND_SHADOW) {
		bool is_calm = UV.y <= WIND_SECOND;
		float to = is_calm ? (UV.y == WIND_FIRST ? 1.0 : -1.0) : sense;
		float reach = is_calm ? whole * 0.5 : whole;
		float gone_by = is_calm ? calm : run;
		float strength = is_calm ? 1.0 - blow : blow;
		float from = to > 0.0 ? 0.0 : whole;
		float fade = 0.0;
		if (kind == KIND_STREAK) {
			// CUSTOM0: phase, side, speed share, art px long; CUSTOM1.x: which px, 0 its head.
			float gone = mod(CUSTOM0.x * reach + gone_by * CUSTOM0.z, reach);
			fade = faded(gone, reach) * strength;
			at = point_at(from + (gone - CUSTOM1.x * texel) * to)
				+ left_of(way_at(from + gone * to)) * CUSTOM0.y * half_width;
			COLOR.a = fade * (1.0 - 0.6 * CUSTOM1.x / CUSTOM0.w);
		} else if (kind == KIND_CHEVRON) {
			// CUSTOM0.x: which chevron; CUSTOM1: px from the tip, wing (-1, 1).
			float tip = mod(gone_by * 0.5, chevron_every) + CUSTOM0.x * chevron_every;
			seen = tip < reach;
			fade = faded(tip, reach) * strength;
			vec2 way = way_at(from + tip * to) * to;
			at = point_at(from + tip * to) + (left_of(way) * CUSTOM1.y - way) * CUSTOM1.x * texel;
			COLOR.a *= fade;
		} else {
			// CUSTOM0: phase, side, wobble phase; CUSTOM1.x: 1 its second px, tumbling round.
			float gone = mod(CUSTOM0.x * reach + gone_by * 0.9, reach);
			fade = faded(gone, reach) * strength;
			float wobble = sin(clock * 5.0 + CUSTOM0.z) * 0.3;
			at = point_at(from + gone * to)
				+ left_of(way_at(from + gone * to)) * (CUSTOM0.y + wobble) * half_width;
			if (CUSTOM1.x > 0.0) {
				bool lying = mod(clock * 6.0 + CUSTOM0.z, TAU) < PI;
				at += (lying ? vec2(1.0, 0.0) : vec2(0.0, 1.0)) * texel;
			}
			COLOR.a = fade;
		}
		seen = seen && strength > 0.0 && fade > 0.05;
	} else if (kind == KIND_SHADOW) {
		// CUSTOM0.xy: art px off the rider.
		seen = ridden;
		at = rider + CUSTOM0.xy * texel;
	} else {
		// A swirl. CUSTOM0: which mouth, which dash (0..5), which px of it.
		float angle = clock * swirl_turn + TAU * CUSTOM0.y / 6.0;
		float radius = swirl * (0.55 + 0.45 * sin(clock * 3.0 + CUSTOM0.y));
		angle -= CUSTOM0.z * 0.22;
		at = (CUSTOM0.x < 0.5 ? mouths.xy : mouths.zw) + vec2(cos(angle), sin(angle)) * radius * vec2(1.0, 0.6);
	}
	// Unseen, all its corners fall together.
	VERTEX = floor(at / texel) * texel + (seen ? VERTEX * texel : vec2(0.0));
}

void fragment() {
	// No texture: the colour of the quad.
	COLOR = COLOR;
}
