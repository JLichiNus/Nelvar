shader_type canvas_item;
render_mode unshaded;

// Sea of clouds far below the islands: the air reality of the main menu seen from
// above. Puffs sit in staggered rows and each lower puff overlaps the one above it;
// every puff is lit like a sphere from the upper right and Bayer-dithered on the
// sea's own pixel grid. Sparse spots leave small gaps where the sky shows through.
//
// The shader runs in a small viewport with one fragment per cloud pixel; cloud_sea.gd
// picks the window of the sea under the camera (parallax and wind drift included) and
// stretches the result over the screen with a sub-pixel offset, so it slides smoothly.

uniform vec2 base_pixel;             // sea pixel at the viewport's top-left corner
uniform vec2 sea_size;               // viewport size in sea pixels
uniform vec2 seed_offset;            // integer pixel offset: a different sea per world

#include "res://locations/shared/cloud_sea.gdshaderinc"

void fragment() {
	vec2 pixel = base_pixel + floor(UV * sea_size) + seed_offset;
	COLOR = vec4(sea_color(pixel + 0.5, pixel), 1.0);
}
