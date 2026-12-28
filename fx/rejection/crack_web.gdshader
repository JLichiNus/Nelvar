shader_type canvas_item;
render_mode unshaded;
// The Rejection's cracks (NelvarCrackWeb), all of them one mesh whose vertices are placed
// here: CORNERS a segment and layer (its line, then the square filling its joint), the
// layers one after another (halo, rim, core: each over the last). The vertices hold
// nothing, their number says which corner they are.

const int CORNERS = 12;
// The corners of a quad's two triangles: which end, which side.
const vec2 QUAD[6] = {vec2(0.0, 0.0), vec2(0.0, 1.0), vec2(1.0, 1.0), vec2(0.0, 0.0), vec2(1.0, 1.0), vec2(1.0, 0.0)};

// Two texels a segment: its ends; how far along the web they are and its width (a share).
uniform sampler2D segments : filter_nearest, repeat_disable;
uniform int count = 1;
uniform float reach = 0.0;
uniform float widen = 0.0;
uniform float art = 4.0;
uniform float full_width = 600.0;
uniform float longest = 1.0;

varying flat vec3 ink;

vec4 texel(int index) {
	int across = textureSize(segments, 0).x;
	return texelFetch(segments, ivec2(index % across, index / across), 0);
}

void vertex() {
	int in_layer = VERTEX_ID % (count * CORNERS);
	int layer = VERTEX_ID / (count * CORNERS);
	int segment = in_layer / CORNERS;
	int corner = in_layer % CORNERS;
	vec4 ends = texel(segment * 2);
	vec4 run = texel(segment * 2 + 1);
	vec2 a = ends.xy;
	vec2 b = ends.zw;
	if (run.y > reach) {
		b = mix(a, b, (reach - run.x) / max(run.y - run.x, 0.001));
	}
	// Crawling, a crack is a pixel wide, thinner at its tip; parting, wider the nearer the
	// Wanderer and the heavier the crack.
	float near = clamp(1.0 - run.y / max(longest, 1.0) * 0.55, 0.3, 1.0);
	float width = art + widen * widen * full_width * near * run.z;
	if (layer == 0) {
		width += art * 2.0;
		ink = vec3(0.0, 1.0, 0.0);
	} else if (layer == 1) {
		ink = vec3(0.0, 1.0, 1.0);
	} else {
		width -= art * 2.0;
		ink = vec3(1.0);
	}
	vec2 side = QUAD[corner % 6];
	// The joints filled with a square: the mask is art pixels, a circle would look no rounder.
	bool joint = corner >= 6;
	if (run.x >= reach || width <= 0.0 || (joint && width <= art * 1.5)) {
		// Not out yet, or too thin: nothing.
		VERTEX = vec2(0.0);
	} else if (joint) {
		VERTEX = b + (side - 0.5) * width;
	} else {
		vec2 along = b - a;
		vec2 across = vec2(along.y, -along.x) / max(length(along), 0.00001);
		VERTEX = mix(a, b, side.x) + across * (side.y - 0.5) * width;
	}
}

void fragment() {
	COLOR = vec4(ink, 1.0);
}
