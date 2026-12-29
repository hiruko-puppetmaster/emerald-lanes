shader_type canvas_item;
// Subtle CRT look: one nearest screen-texture read plus faint scanlines and a
// gentle vignette. Scanlines are counted in virtual viewport rows (not device
// pixels), so the pattern stays phase-locked to the 480x270 art grid and never
// shimmers as the camera scrolls or on high-DPI phones.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;
uniform float virtual_height = 270.0;
uniform float scanline_strength : hint_range(0.0, 0.4) = 0.085;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.22;

void fragment() {
	vec3 col = texture(screen_tex, SCREEN_UV).rgb;
	// One soft dark line per virtual pixel row. The 0.25 phase lands the dark
	// trough on a physical pixel centre at 2x integer scaling, so scanlines
	// stay visible on 960x540 instead of cancelling to a flat tint. Below 2
	// physical pixels per virtual row, fade the scanlines out to avoid aliasing.
	float scan = 0.5 + 0.5 * cos((UV.y * virtual_height - 0.25) * 6.2831853);
	float px_per_row = (1.0 / SCREEN_PIXEL_SIZE.y) / virtual_height;
	float fade = smoothstep(1.5, 2.0, px_per_row);
	col *= 1.0 - scanline_strength * scan * fade;
	// Edge falloff only: the middle of the lane stays untouched and readable.
	vec2 q = UV * 2.0 - 1.0;
	float vig = smoothstep(0.45, 1.65, dot(q, q));
	col *= 1.0 - vignette_strength * vig;
	COLOR = vec4(col, 1.0);
}
