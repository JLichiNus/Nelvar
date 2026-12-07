shader_type canvas_item;
render_mode unshaded;

// The Sculptor's Твердь (firmness_bar.gd): a bar beside the HP bar, framed the same way —
// white frame, dark glass — and behind the glass `count` stone blocks with a 1-pixel seam
// between them. `fill` (0..1) of them is solid stone in strata, lit from the top, filling
// from the left (the last block in part); the rest dark sockets of soil. A full bar flares.
//
// Drawn in art pixels on a rect `cells` art pixels big: a 1-pixel frame, a 1-pixel gap,
// then the blocks.

uniform vec2 cells = vec2(127.0, 14.0);
uniform float count = 5.0;
uniform float fill = 0.0;
uniform float flare = 0.0;

const vec4 BACK = vec4(0.05, 0.06, 0.08, 0.75);
const vec3 FRAME = vec3(1.0);
const vec3 SEAM = vec3(0.06, 0.05, 0.04);
const vec3 SOCKET = vec3(0.13, 0.1, 0.08);
const vec3 SOCKET_LOW = vec3(0.09, 0.07, 0.06);
const vec3 STONE[5] = vec3[5](
	vec3(0.2, 0.2, 0.2), vec3(0.33, 0.32, 0.3), vec3(0.5, 0.48, 0.44),
	vec3(0.68, 0.64, 0.56), vec3(0.85, 0.8, 0.7)
);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 at = floor(UV * cells);
	vec2 inner_from = vec2(2.0);
	vec2 inner_to = cells - 3.0;
	bool frame = at.x == 0.0 || at.y == 0.0 || at.x == cells.x - 1.0 || at.y == cells.y - 1.0;
	vec4 color = BACK;
	if (frame) {
		color = vec4(FRAME, 1.0);
	} else if (all(greaterThanEqual(at, inner_from)) && all(lessThanEqual(at, inner_to))) {
		vec2 local = at - inner_from;
		float width = inner_to.x - inner_from.x + 1.0;
		float rows = inner_to.y - inner_from.y + 1.0;
		float block = floor(local.x * count / width);
		float start = ceil(block * width / count);
		float end = ceil((block + 1.0) * width / count) - 1.0;
		float within = local.x - start;
		float down = (local.y + 0.5) / rows;
		// Filled up to here, from the left (art pixels).
		float solid = fill * width;
		if (local.x >= end && block < count - 1.0) {
			color = vec4(SEAM, 1.0);
		} else if (local.x < solid - 0.01) {
			float band = floor(local.y / 3.0 + hash(vec2(block, floor(within / 4.0))) * 0.6);
			float tone = 3.0 - down * 2.2 + (mod(band, 2.0) == 0.0 ? 0.4 : -0.3);
			if (local.y == 0.0) tone += 1.0;
			if (within == 0.0) tone += 0.6;
			if (hash(at) > 0.86) tone -= 1.0;
			tone += flare * 1.5;
			color = vec4(STONE[int(clamp(tone, 0.0, 4.0))], 1.0);
		} else {
			color = vec4(down > 0.6 ? SOCKET_LOW : SOCKET, 1.0);
		}
	}
	COLOR = color;
}
