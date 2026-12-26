shader_type spatial;
render_mode unshaded;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 c = floor(UV * vec2(90.0, 64.0));
	float t = floor(TIME * 18.0);
	float n = h(c + fract(t * 0.137) * 91.0);
	float roll = smoothstep(0.0, 0.12, abs(fract(UV.y - TIME * 0.23) - 0.5));
	vec2 e = UV * (1.0 - UV) * 4.0;
	ALBEDO = COLOR.rgb * COLOR.rgb * mix(0.35, 1.25, n) * (0.55 + 0.45 * roll) * smoothstep(0.0, 0.35, e.x * e.y);
}
