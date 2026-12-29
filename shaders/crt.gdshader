shader_type canvas_item;
// Subtle zero-copy CRT look: draws faint scanlines and a gentle edge vignette
// via standard alpha blending without hint_screen_texture backbuffer copies
// (prevents white-frame flashes and GPU stalls on Android GL Compatibility).

uniform float virtual_height = 270.0;
uniform float scanline_strength : hint_range(0.0, 0.4) = 0.065;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.18;

void fragment() {
	float scan = 0.5 + 0.5 * cos((UV.y * virtual_height - 0.25) * 6.2831853);
	float px_per_row = (1.0 / SCREEN_PIXEL_SIZE.y) / virtual_height;
	float fade = smoothstep(1.5, 2.0, px_per_row);
	float s_dark = scanline_strength * scan * fade;
	vec2 q = UV * 2.0 - 1.0;
	float v_dark = vignette_strength * smoothstep(0.45, 1.65, dot(q, q));
	float a = clamp(1.0 - (1.0 - s_dark) * (1.0 - v_dark), 0.0, 0.85);
	COLOR = vec4(0.0, 0.0, 0.0, a);
}
