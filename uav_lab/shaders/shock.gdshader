shader_type spatial;
// Ударная волна: тонкая сфера, преломляет воздух по краю
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D scr : hint_screen_texture, filter_linear;
uniform float k = 1.0;
void fragment() {
	float f = 1.0 - abs(dot(NORMAL, VIEW));
	float r = pow(f, 7.0) * k;
	vec2 o = NORMAL.xy * r * 0.055;
	ALBEDO = textureLod(scr, SCREEN_UV - o, 0.0).rgb * (1.0 + r * 0.45);
	ALPHA = clamp(r * 3.0, 0.0, 1.0);
}
