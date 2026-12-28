shader_type canvas_item;
// The frost on the ground under the Slide's crystals (NelvarSlideCrystals): scattered texels
// of the strip along the slide. Worked out here, a texel at a time: found in GDScript and
// drawn as thousands of rectangles it stopped the frame the slide ended in.

/// A texel of the world grid, pixels.
uniform float texel = 3.0;
/// The strip's segment from the node, and its half width over the ground (depth counts double).
uniform vec2 from = vec2(0.0);
uniform vec2 to = vec2(0.0);
uniform float half_width = 54.0;
/// The share of the strip's texels under frost, and another pattern each slide.
uniform float share = 0.55;
uniform int pattern = 0;
uniform vec4 frost : source_color = vec4(0.85, 0.93, 1.0, 0.32);
uniform float fade = 1.0;

varying vec2 local;

/// 0..1 for a texel, the same every frame.
float roll(ivec2 cell) {
	uint h = uint(cell.x) * 374761393u + uint(cell.y) * 668265263u + uint(pattern) * 2246822519u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	h = (h ^ (h >> 16u)) * 2654435769u;
	return float((h ^ (h >> 15u)) & 65535u) / 65536.0;
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec2 cell = floor(local / texel);
	vec2 squash = vec2(1.0, 2.0);
	vec2 point = ((cell + 0.5) * texel - from) * squash;
	vec2 path = (to - from) * squash;
	float along = clamp(dot(point, path) / max(dot(path, path), 0.001), 0.0, 1.0);
	bool bare = distance(point, path * along) > half_width || roll(ivec2(cell)) >= share;
	COLOR = bare ? vec4(0.0) : vec4(frost.rgb, frost.a * fade);
}
