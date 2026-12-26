shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// Светящийся глаз: яркая точка и мягкий ореол, всегда лицом к игроку
uniform float power = 1.0;
void vertex() {
	vec3 o = MODELVIEW_MATRIX[3].xyz;
	float k = 1.0 + 0.17 * max(length(o) - 5.0, 0.0);      // вдали не теряется
	POSITION = PROJECTION_MATRIX * vec4(o + vec3(VERTEX.xy * k, 0.03), 1.0);
}
void fragment() {
	vec2 u = (UV - 0.5) * 2.0;
	float r = length(u * vec2(1.0, 1.12));
	float core = smoothstep(0.17, 0.09, r);
	float halo = pow(max(1.0 - r, 0.0), 3.0) * 0.16;
	ALBEDO = (vec3(1.0, 0.86, 0.52) * core * 3.2 + vec3(1.0, 0.62, 0.22) * halo) * power;
}
