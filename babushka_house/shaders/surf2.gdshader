shader_type spatial;
render_mode ambient_light_disabled, cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/surf_common.gdshaderinc"
void vertex() {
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
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = e;
}
