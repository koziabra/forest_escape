shader_type spatial;
// Лучи света из окон: пыльный воздух. COLOR: r — вдоль луча, g — поперёк
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 col = vec3(1.0);
uniform sampler2D n : filter_linear_mipmap, repeat_enable;
global uniform float wind_t;
varying vec3 wp;
varying vec3 nn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; nn = NORMAL; }
void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float face = smoothstep(0.04, 0.55, abs(dot(v, normalize(nn))));
	float d = texture(n, wp.xy * 0.33 + wp.z * 0.21 + vec2(wind_t * 0.012, wind_t * 0.005)).g;
	float e = smoothstep(0.0, 0.16, COLOR.g) * smoothstep(1.0, 0.84, COLOR.g) * smoothstep(0.0, 0.05, COLOR.r) * pow(1.0 - COLOR.r, 1.3);
	float bar = mix(1.0, smoothstep(0.0, 0.07, abs(COLOR.g - 0.55)), smoothstep(0.9, 0.0, COLOR.r) * 0.7);
	ALBEDO = col * e * bar * face * (0.45 + 1.1 * d) * smoothstep(0.15, 1.0, distance(CAMERA_POSITION_WORLD, wp));
}
