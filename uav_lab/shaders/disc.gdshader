shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 col : source_color = vec4(1.0);
uniform float blades = 3.0;
uniform float dir = 1.0;
uniform float k = 1.0;
uniform float ph = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + ph * dir;
	float s = pow(0.5 + 0.5 * cos(a * blades), mix(8.0, 1.2, k));
	float prof = smoothstep(0.05, 0.3, r) * (1.0 - smoothstep(0.965, 1.0, r)) * (0.55 + 0.45 * smoothstep(0.8, 0.95, r));
	ALBEDO = col.rgb;
	ROUGHNESS = 0.3;
	ALPHA = prof * mix(0.55 * s, 0.13 + 0.17 * s, k);
}
