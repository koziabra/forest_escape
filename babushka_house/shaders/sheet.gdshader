shader_type spatial;
render_mode ambient_light_disabled, cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/vol.gdshaderinc"
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D nrm : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;
uniform sampler2D grime_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 tint : source_color = vec3(1.0);
uniform float nstr = 1.0;
uniform float rough_mul = 1.0;
uniform float metal = 0.0;
uniform float grime = 0.5;
uniform float spec = 0.4;
uniform float cg = 1.0;
uniform vec3 glow_col = vec3(0.0);
global uniform float wind_t;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	float w = COLOR.a * COLOR.a;
	float g = 0.55 + 0.45 * sin(wind_t * 0.31);
	VERTEX.z += (sin(wind_t * 1.1 + VERTEX.x * 1.7 - VERTEX.y * 1.2) * 0.13 + sin(wind_t * 2.9 + VERTEX.x * 5.0) * 0.03 + 0.10) * w * g;
	NORMAL.x += cos(wind_t * 1.1 + VERTEX.x * 1.7 - VERTEX.y * 1.2) * 0.3 * w;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 a = texture(alb, UV).rgb * tint * pow(COLOR.rgb, vec3(cg));
	vec3 n = texture(nrm, UV).rgb;
	// крупные пятна грязи в мировых координатах убирают повторяемость фактур
	vec2 gp = abs(wn.y) > 0.6 ? wp.xz : vec2(wp.x + wp.z, wp.y);
	vec3 g = texture(grime_tex, gp * 0.23).rgb;
	float dirt = smoothstep(0.42, 0.95, g.r) * grime;
	a *= 1.0 - 0.62 * dirt;
	a *= 0.86 + 0.28 * g.g;
	ALBEDO = a;
	NORMAL_MAP = vec3(n.rg, 1.0);
	NORMAL_MAP_DEPTH = nstr;
	ROUGHNESS = clamp(n.b * rough_mul + dirt * 0.25, 0.12, 1.0);
	METALLIC = metal;
	SPECULAR = spec;
	vec3 wnn = normalize(wn);
	float relief = 1.0 - 0.35 * length(n.rg - 0.5);
	EMISSION = a * baked_light(wp, FRONT_FACING ? wnn : -wnn) * relief + glow_col;
}
