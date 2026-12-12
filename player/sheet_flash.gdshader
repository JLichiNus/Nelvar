shader_type canvas_item;

// The Sculptor's sprite (sculptor_body.gd): a flash toward `flash_color` — a hit taken, a
// layer grown. Pixels stay whole; nothing new is drawn. The shadow baked into the sheets
// (half-transparent pixels) does not flash.

uniform vec4 flash_color : source_color = vec4(1.0);
uniform float flash = 0.0;

void fragment() {
	// COLOR comes in as the texture times the modulate.
	vec4 color = COLOR;
	color.rgb = mix(color.rgb, flash_color.rgb, flash * step(0.5, texture(TEXTURE, UV).a));
	COLOR = color;
}
