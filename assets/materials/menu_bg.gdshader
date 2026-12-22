shader_type canvas_item;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec3 c = mix(vec3(0.075, 0.068, 0.062), vec3(0.022, 0.022, 0.025), smoothstep(0.0, 1.0, UV.y));
	float d = distance(UV * vec2(1.6, 1.0), vec2(1.12, 0.48));
	c += vec3(0.30, 0.15, 0.06) * smoothstep(0.85, 0.0, d);
	c *= 1.0 - 0.35 * smoothstep(0.35, 0.85, distance(UV, vec2(0.5)));
	c += (h(FRAGCOORD.xy + fract(TIME)) - 0.5) * 0.025;
	COLOR = vec4(c, 1.0);
}
