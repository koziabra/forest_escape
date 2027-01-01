shader_type spatial;
// Дальний лес: простые формы, вблизи прячутся, там их сменяют подробные деревья
render_mode specular_disabled, cull_disabled;
uniform float from = 380.0;
varying vec3 col;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float r = fract(sin(dot(o.xz, vec2(12.98, 78.23))) * 43758.5);
	float k = step(from, distance(o.xz, CAMERA_POSITION_WORLD.xz) + r * 30.0);
	VERTEX *= k;
	col = mix(vec3(0.030, 0.058, 0.024), vec3(0.075, 0.105, 0.030), COLOR.a) * mix(0.75, 1.3, r) * COLOR.b * 1.25;
}
void fragment() {
	ALBEDO = col;
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
