shader_type spatial;
render_mode ambient_light_disabled, diffuse_burley, depth_draw_never;
// Отпечаток подошвы: вмятина в сырой земле, грязь или вода на полу (ground_fx.gd)
#include "res://shaders/vol.gdshaderinc"
global uniform vec3 sky_ref;
uniform sampler2D sole : filter_linear_mipmap, repeat_disable;      // RG — рельеф, B — протектор, A — край
uniform sampler2D grime_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D gao : filter_linear, repeat_disable, hint_default_white;
uniform vec4 gao_r = vec4(0.0, 0.0, 1.0, 1.0);
uniform float fx_t = 0.0;
varying vec3 wp;
varying flat vec4 d;      // вид, сила, когда появился, сторона
varying flat vec3 ax;
varying flat vec3 az;
void vertex() {
	d = INSTANCE_CUSTOM;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ax = normalize(MODEL_MATRIX[0].xyz);
	az = normalize(MODEL_MATRIX[2].xyz);
	// чуть ближе к глазу, чтобы земля и коврики не перекрывали
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 1.0 - 0.018 / max(length(v.xyz), 0.2);
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	vec2 uv = vec2(d.w > 0.0 ? UV.x : 1.0 - UV.x, UV.y);
	vec4 s = texture(sole, uv);
	vec2 q = s.rg * 2.0 - 1.0;
	q.x *= d.w;
	vec3 g = texture(grime_tex, wp.xz * 1.7).rgb;
	vec3 up = normalize(cross(az, ax));
	vec3 n = up;
	vec3 a;
	float al;
	float ro;
	float gl = 0.0;
	float sp = 0.5;
	float ao = texture(gao, (wp.xz - gao_r.xy) / gao_r.zw).r;
	if (d.x < 0.5) {           // вмятина
		n = normalize(up + (ax * q.x + az * q.y) * mix(0.5, 1.5, d.y));
		float bed = smoothstep(0.78, 0.99, s.a);      // дно следа; вокруг — выдавленный валик
		vec3 soil = vec3(0.105, 0.074, 0.048) * (0.6 + 0.8 * g.g);
		a = soil * mix(0.42, mix(0.17, 0.045, s.b), bed) * mix(1.0, 0.75, d.y);
		al = smoothstep(0.15, 0.85, s.a) * mix(0.6, 0.96, smoothstep(0.25, 0.8, d.y)) * mix(0.8, 1.0, bed);
		ro = mix(0.9, 0.55, smoothstep(0.35, 0.9, d.y));
		sp = 0.25;
		gl = 0.35 * smoothstep(0.5, 1.0, d.y) * (1.0 - s.b) * bed;      // между зубцами блестит вода
	} else if (d.x < 1.5) {    // грязь на полу
		a = vec3(0.068, 0.049, 0.033) * (0.5 + 1.0 * g.g);
		al = s.a * mix(0.10, 1.0, s.b) * smoothstep(0.75 - 0.75 * d.y, 1.05 - 0.75 * d.y, 0.25 + g.r + 0.3 * d.y) * min(0.25 + d.y, 0.92);
		ro = 0.9;
	} else {                   // вода на полу, сохнет за минуту
		float dry = clamp(1.0 - (fx_t - d.z) / 60.0, 0.0, 1.0);
		a = vec3(0.010, 0.008, 0.007);
		al = s.a * mix(0.45, 1.0, s.b) * 0.55 * d.y * dry * smoothstep(0.1, 0.4, g.g + dry * 0.4);
		ro = 0.16;
		gl = 1.0;
	}
	ALBEDO = a;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = ro;
	SPECULAR = sp;
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float f = 0.03 + 0.97 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 5.0);
	EMISSION = a * baked_light(wp, n) * ao + (d.x < 0.5 ? sky_ref : baked_at(wp, reflect(-v, n), 0.6) * 0.6) * f * gl * ao;
	ALPHA = clamp(al, 0.0, 1.0);
}
