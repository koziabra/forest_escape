shader_type spatial;
render_mode ambient_light_disabled, cull_disabled, diffuse_burley, specular_schlick_ggx;
// Простыни на верёвке: колышутся на ветру
#include "res://shaders/surf_common.gdshaderinc"
global uniform float wind_t;
void vertex() {
	float w = COLOR.a * COLOR.a;
	float g = 0.55 + 0.45 * sin(wind_t * 0.31);
	VERTEX.z += (sin(wind_t * 1.1 + VERTEX.x * 1.7 - VERTEX.y * 1.2) * 0.13 + sin(wind_t * 2.9 + VERTEX.x * 5.0) * 0.03 + 0.10) * w * g;
	NORMAL.x += cos(wind_t * 1.1 + VERTEX.x * 1.7 - VERTEX.y * 1.2) * 0.3 * w;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 a; vec3 n; float r; vec3 e;
	surface(UV, COLOR, FRONT_FACING, VERTEX, mat3(INV_VIEW_MATRIX), TANGENT, BINORMAL, NORMAL, a, n, r, e);
	ALBEDO = a;
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = nstr;
	ROUGHNESS = r;
	SPECULAR = spec;
	EMISSION = e;
}
