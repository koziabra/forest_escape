shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix, fog_disabled;
global uniform vec3 amb_sky;
global uniform float wind_t;
uniform sampler2D n : filter_linear, repeat_enable;
varying float fade;
varying vec2 so;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	so = o.xz * 0.13;
	vec3 to = CAMERA_POSITION_WORLD - o; to.y = 0.0;
	float dist = length(to);
	vec3 f = to / max(dist, 0.01);
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f));
	vec3 w = o + r * VERTEX.x * 9.0 + vec3(0.0, VERTEX.y * 1.7 + 0.5, 0.0);
	w.x += sin(wind_t * 0.05 + o.z) * 2.0;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	fade = smoothstep(4.5, 11.0, dist) * smoothstep(48.0, 25.0, dist);
}
void fragment() {
	vec2 c = (UV - 0.5) * 2.0;
	float e = smoothstep(1.0, 0.1, length(c));
	float v = texture(n, UV * vec2(0.8, 0.22) + so + vec2(wind_t * 0.008, 0.0)).r;
	ALBEDO = amb_sky * vec3(0.95, 1.0, 1.05);
	ALPHA = e * smoothstep(0.25, 1.0, v) * 0.30 * fade;
}
