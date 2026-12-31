shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 col : source_color = vec4(1.0, 0.6, 0.2, 1.0);
varying float life;
void vertex() { life = INSTANCE_CUSTOM.y; }
void fragment() {
	float k = 1.0 - life;
	ALBEDO = mix(vec3(1.0, 0.25, 0.05), col.rgb, k) * 6.0 * k * k;
	ALPHA = smoothstep(0.5, 0.0, abs(UV.x - 0.5)) * smoothstep(0.0, 0.3, UV.y);
}
