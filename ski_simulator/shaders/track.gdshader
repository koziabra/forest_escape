shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Колея лыжи: UV.x поперёк (0..1), COLOR.a — глубина.
void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 0.997;
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	float u = abs(UV.x * 2.0 - 1.0);
	float groove = smoothstep(0.75, 0.45, u);
	float rim = smoothstep(0.55, 0.8, u) * smoothstep(1.0, 0.85, u);
	ALBEDO = mix(vec3(0.46, 0.58, 0.75), vec3(0.97), rim);
	ALPHA = clamp(groove * 0.74 + rim * 0.5, 0.0, 1.0) * COLOR.a;
	ROUGHNESS = mix(0.45, 0.9, rim);
}
