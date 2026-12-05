shader_type canvas_item;

// The Soul Devourer's sprite (soul_devourer_body.gd): a flash toward `flash_color` — a hit
// taken, a soul swallowed, Exodus going off — and `heat`, how hot its own fire burns (souls
// in store): its fire pixels — cracks, column, flames — brighten toward white-hot, the coal
// stays as it is. Pixels stay whole; nothing new is drawn.

uniform vec4 flash_color : source_color = vec4(1.0);
uniform float flash = 0.0;
uniform float heat = 0.0;

void fragment() {
	// COLOR comes in as the texture times the modulate.
	vec4 color = COLOR;
	// Fire is bright and red over blue: the coal and the bone are not.
	float fire = step(0.5, color.r) * step(color.b * 1.6 + 0.12, color.r - 0.1);
	color.rgb = mix(color.rgb, min(color.rgb * 1.25 + vec3(0.06, 0.04, 0.0), vec3(1.0)), fire * heat);
	color.rgb = mix(color.rgb, flash_color.rgb, flash);
	COLOR = color;
}
