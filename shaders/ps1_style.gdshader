shader_type canvas_item;
render_mode unshaded;

// PS1/low-poly post style, derived from the visualizemy 6-line recipe.
// Steps 3+4: low-res 270x480 render, no smoothing, grid snap, Bayer dither.
// gl_compatibility / mobile safe: no MIPmaps, no derivatives, screen texture only.

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest, repeat_disable;
uniform vec2 u_resolution = vec2(270.0, 480.0);
uniform int u_levels : hint_range(2, 16, 1) = 8;
uniform float u_dither : hint_range(0.0, 1.0, 0.01) = 1.0;

float bayer2(vec2 a) {
	vec2 p = floor(a);
	return fract(p.x / 2.0 + p.y * p.y * 0.75);
}
float bayer4(vec2 a) { return bayer2(a * 0.5) * 0.25 + bayer2(a); }

void fragment() {
	vec2 grid = u_resolution;
	vec2 snapped = floor(SCREEN_UV * grid) / grid;
	vec3 c = texture(screen_texture, snapped).rgb;
	float levels = float(max(u_levels, 2));
	float t = (bayer4(floor(SCREEN_UV * grid)) - 0.5) * u_dither;
	c = floor(c * (levels - 1.0) + t + 0.5) / (levels - 1.0);
	COLOR = vec4(c, 1.0);
}
