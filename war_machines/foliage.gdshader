shader_type spatial;
render_mode cull_disabled;
uniform float t;
uniform float wind = 1.0;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
varying vec3 p;
varying float tone;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	tone = fract(sin(dot(o.xz, vec2(12.9, 78.2))) * 43758.5);
	float k = max(VERTEX.y - 1.0, 0.0) * 0.012 * (0.4 + wind);
	VERTEX.x += sin(t * 1.4 + o.x * 0.1 + VERTEX.y * 0.4) * k;
	VERTEX.z += sin(t * 1.1 + o.z * 0.1) * k * 0.7;
	p = VERTEX;
}
void fragment() {
	float n = texture(noise, vec2(atan(p.x, p.z) * 0.8, p.y * 0.5)).r;
	ALBEDO = COLOR.rgb * (0.55 + 0.9 * n) * mix(0.75, 1.25, tone);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
