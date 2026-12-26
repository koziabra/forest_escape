shader_type spatial;
// пылинки вокруг камеры: видны только в луче света
render_mode ambient_light_disabled, cull_disabled, depth_draw_never, shadows_disabled, specular_disabled, blend_add;
global uniform float wind_t;
uniform float drift = 0.05;
void vertex() {
	vec3 s = MODEL_MATRIX[3].xyz;
	vec3 box = vec3(7.0, 4.0, 7.0);
	vec3 p = s + vec3(sin(wind_t * 0.23 + s.y * 9.0), sin(wind_t * 0.17 + s.x * 7.0) * 0.6, cos(wind_t * 0.19 + s.z * 8.0)) * 0.35;
	p.x += wind_t * drift;
	p = mod(p - CAMERA_POSITION_WORLD, box) - box * 0.5;
	vec3 vp = (VIEW_MATRIX * vec4(p + CAMERA_POSITION_WORLD, 1.0)).xyz;
	float sz = 0.0022 + 0.003 * fract(s.x * 13.7);
	vp.xy += VERTEX.xy * sz;
	VERTEX = vp;
	NORMAL = vec3(0.0, 0.0, 1.0);
	MODELVIEW_MATRIX = mat4(1.0);
	COLOR.a = smoothstep(0.35, 0.9, -vp.z) * smoothstep(3.5, 2.0, -vp.z);
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.5, 0.47, 0.42);
	ALPHA = smoothstep(1.0, 0.0, r) * COLOR.a * 0.55;
}
