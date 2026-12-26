shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;
void fragment() {
	vec2 d = smoothstep(vec2(0.0), vec2(0.22), UV) * smoothstep(vec2(0.0), vec2(0.22), 1.0 - UV);
	ALBEDO = vec3(0.0);
	ALPHA = d.x * d.y * COLOR.a;
}
