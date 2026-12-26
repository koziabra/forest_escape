shader_type spatial;
render_mode ambient_light_disabled, diffuse_burley;
#include "res://shaders/vol.gdshaderinc"
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alb2 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm2 : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grime_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 g = texture(grime_tex, wp.xz * 0.061).rgb;
	float hg = texture(grime_tex, wp.xz * 0.9).g;
	float k = smoothstep(0.35, 0.65, COLOR.r + (hg - 0.5) * 0.5 + (g.g - 0.5) * 0.3);
	vec2 uv = wp.xz / 1.9;
	vec3 a = mix(texture(alb, uv).rgb, texture(alb2, uv * 0.9).rgb, k);
	vec3 n = mix(texture(nrm, uv).rgb, texture(nrm2, uv * 0.9).rgb, k);
	a *= 0.55 + 0.8 * g.r;
	ALBEDO = a;
	NORMAL_MAP = vec3(n.rg, 1.0);
	NORMAL_MAP_DEPTH = 1.3;
	ROUGHNESS = n.b - 0.25 * k * smoothstep(0.6, 0.3, g.r);
	SPECULAR = 0.35;
	EMISSION = a * baked_light(wp, vec3(0.0, 1.0, 0.0)) * COLOR.g;
}
