shader_type canvas_item;

// The Pterodactyl's shadow (pterodactyl_shadow.gd): a wing-shaped silhouette on the
// figures' texel grid, `tint` inside and `rim` on the texels just outside it. Drawn on a
// plain white rect round the node's origin; the node's own modulate still fades it.

uniform vec4 tint = vec4(0.0, 0.0, 0.0, 0.34);
uniform vec4 rim = vec4(1.0, 1.0, 1.0, 0.14);
uniform float texel = 3.0;
// The view's squash of the ground plane down the screen.
uniform float squash = 0.7;
// Across the way it looks and along it (world units), and that way on the ground plane.
uniform float half_span = 60.0;
uniform float tall = 16.0;
uniform float heading = 0.0;
// Wings open: a lens with its tips drawn out; folded it is an ellipse.
uniform bool winged = true;

varying vec2 at;


void vertex() {
	at = VERTEX;
}


bool covers(vec2 cell, float c, float s) {
	vec2 point = cell * texel;
	point.y /= squash;
	vec2 along = vec2(point.x * c + point.y * s, point.y * c - point.x * s);
	vec2 n = vec2(along.y / half_span, along.x * squash / tall);
	if (dot(n, n) > 1.0) {
		return false;
	}
	return !winged || abs(n.y) <= 0.3 + 0.7 * (1.0 - abs(n.x));
}


void fragment() {
	vec2 cell = floor(at / texel + 0.5);
	float c = cos(heading);
	float s = sin(heading);
	vec4 shade = vec4(0.0);
	if (covers(cell, c, s)) {
		shade = tint;
	} else if (covers(cell + vec2(1.0, 0.0), c, s) || covers(cell - vec2(1.0, 0.0), c, s)
			|| covers(cell + vec2(0.0, 1.0), c, s) || covers(cell - vec2(0.0, 1.0), c, s)) {
		shade = rim;
	}
	COLOR *= shade;
}
