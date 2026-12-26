shader_type spatial;
// Луч фонаря в тумане: несколько тонких слоёв поперёк луча
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 col = vec3(1.0, 0.86, 0.66);
uniform float power = 0.008;
uniform sampler2D n : filter_linear_mipmap, repeat_enable;
global uniform float wind_t;
varying vec3 wp;
varying float len;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; len = -VERTEX.z; }
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float m = texture(n, wp.xy * 0.16 + vec2(wp.z * 0.13 + wind_t * 0.02, wind_t * 0.004)).r;
	float c = exp(-r * r * 9.0) + 0.22 * smoothstep(1.0, 0.55, r);
	ALBEDO = col * power * c * (0.25 + 1.5 * m) / (1.0 + len * 0.16);
}
