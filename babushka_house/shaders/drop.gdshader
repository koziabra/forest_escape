shader_type spatial;
render_mode ambient_light_disabled, cull_disabled, depth_draw_never, shadows_disabled;
// Капли воды и комочки грязи из-под ног: летят по дуге, вытягиваются вдоль полёта
#include "res://shaders/vol.gdshaderinc"
global uniform vec3 sky_ref;
uniform float fx_t = 0.0;
varying flat float water;
varying flat float al;
varying flat vec3 wp;
void vertex() {
	float age = fx_t - INSTANCE_CUSTOM.w;
	vec3 v0 = INSTANCE_CUSTOM.xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 p = MODEL_MATRIX[3].xyz + v0 * age - vec3(0.0, 4.9 * age * age, 0.0);
	float gy = MODEL_MATRIX[3].y - COLOR.b;
	bool gone = age < 0.0 || age > 1.2 || p.y < gy - 0.005;
	vec3 v = v0 - vec3(0.0, 9.8 * age, 0.0);
	water = COLOR.r;
	al = gone ? 0.0 : 1.0;
	wp = p;
	vec3 vp = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	vec2 dir = (VIEW_MATRIX * vec4(v, 0.0)).xy;
	float l = length(dir);
	dir = l > 0.01 ? dir / l : vec2(0.0, 1.0);
	float st = 1.0 + min(l * 0.55, 1.6) * (water > 0.5 ? 1.0 : 0.3);
	size = max(size, 0.0011 * -vp.z);      // вдали не меньше точки
	vp.xy += (dir * VERTEX.y * st + vec2(-dir.y, dir.x) * VERTEX.x) * size * al;
	VERTEX = vp;
	NORMAL = vec3(0.0, 0.0, 1.0);
	MODELVIEW_MATRIX = mat4(1.0);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = dot(q, q);
	if (r > 1.0 || al < 0.5) { discard; }
	vec3 n = vec3(q.x, -q.y, sqrt(1.0 - r));
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	NORMAL = n;
	if (water > 0.5) {
		// вода прозрачная: светлая по краю, блестит
		float rim = 1.0 - n.z;
		ALBEDO = vec3(0.34, 0.36, 0.37);
		ROUGHNESS = 0.12;
		SPECULAR = 0.9;
		EMISSION = (sky_ref * 0.55 + baked_light(wp, wn) * 0.4) * (0.35 + 0.9 * rim);
		ALPHA = 0.35 + 0.5 * rim;
	} else {
		ALBEDO = vec3(0.055, 0.040, 0.027);
		ROUGHNESS = 0.45;
		EMISSION = vec3(0.055, 0.040, 0.027) * baked_light(wp, wn);
		ALPHA = 0.97;
	}
}
