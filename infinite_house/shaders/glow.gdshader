shader_type spatial;
render_mode unshaded, cull_disabled;
instance uniform float k = 1.0;
void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * (0.12 + 1.5 * k);
}
