shader_type canvas_item;
// виньетка и плёночное зерно (без чтения экрана — дёшево для телефона)
void fragment() {
	vec2 u = UV - 0.5;
	float v = smoothstep(0.35, 0.95, length(u * vec2(1.05, 1.15)) * 1.25) * 0.62;
	vec2 p = floor(FRAGCOORD.xy / 1.5);
	float n = fract(sin(dot(p + fract(TIME) * 91.7, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	float g = abs(n) * 0.075;
	COLOR = vec4(vec3(step(0.0, n) * 0.55), 1.0 - (1.0 - v) * (1.0 - g));
	COLOR.rgb *= g / max(COLOR.a, 0.001);
}
