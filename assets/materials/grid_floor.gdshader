shader_type spatial;
// ATLAS AR practice range floor: dark surface with thin glowing grid lines.
render_mode unshaded, cull_disabled;

uniform vec4 base_color : source_color = vec4(0.02, 0.022, 0.03, 1.0);
uniform vec4 line_color : source_color = vec4(0.55, 0.6, 0.75, 1.0);
uniform float cell_size = 2.0;
uniform float line_width = 0.03;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid_line(vec2 coord, float width) {
	vec2 grid = abs(fract(coord - 0.5) - 0.5) / fwidth(coord);
	float line = min(grid.x, grid.y);
	return 1.0 - min(line / width, 1.0);
}

void fragment() {
	vec2 coord = world_pos.xz / cell_size;
	float line = grid_line(coord, line_width * 30.0);
	float dist = length(world_pos.xz);
	float fade = clamp(1.0 - dist / 45.0, 0.0, 1.0);
	vec3 col = mix(base_color.rgb, line_color.rgb, line * fade * 0.65);
	ALBEDO = col;
	EMISSION = line_color.rgb * line * fade * 0.25;
}
