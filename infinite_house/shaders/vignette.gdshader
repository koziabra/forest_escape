shader_type canvas_item;
uniform float danger = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 p = UV - 0.5;
	float v = smoothstep(0.32, 0.85, length(p * vec2(1.15, 1.0)));
	float n = h(floor(FRAGCOORD.xy / 2.0) + fract(TIME) * 37.0);
	COLOR = vec4(vec3(0.25 * danger, 0.0, 0.0) + n * 0.05, clamp(v * (0.75 + danger * 0.6) + 0.035, 0.0, 1.0));
}
