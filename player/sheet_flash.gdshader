shader_type canvas_item;

// A sheet body's sprite (sheet_body.gd: the Sculptor, the Frostbound): a flash toward
// `flash_color` — a hit taken, a layer grown. Pixels stay whole; nothing new is drawn. The
// shadow or frost baked into the sheets (half-transparent pixels) does not flash.
// `hide_shadow` drops the baked ground shadow (the Sculptor's: black, half-transparent)
// where a shadow of its own lies under the body — the Wanderer choice in the menu.

uniform vec4 flash_color : source_color = vec4(1.0);
uniform float flash = 0.0;
uniform bool hide_shadow = false;

void fragment() {
	// COLOR comes in as the texture times the modulate.
	vec4 color = COLOR;
	vec4 texel = texture(TEXTURE, UV);
	if (hide_shadow && texel.a < 0.5 && max(texel.r, max(texel.g, texel.b)) < 0.02) {
		color.a = 0.0;
	}
	color.rgb = mix(color.rgb, flash_color.rgb, flash * step(0.5, texel.a));
	COLOR = color;
}
