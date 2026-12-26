shader_type spatial;
render_mode unshaded;
// Туман за окном
void fragment() {
	float f = sin(UV.x * 5.0 + TIME * 0.11) * sin(UV.x * 2.3 - TIME * 0.07 + UV.y * 3.0) * 0.5 + 0.5;
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * mix(1.6, 6.5, UV.y * UV.y * 0.7 + f * 0.3);
}
