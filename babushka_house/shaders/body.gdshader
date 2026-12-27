shader_type spatial;
render_mode ambient_light_disabled, diffuse_burley, specular_schlick_ggx, cull_disabled;
// Одежда, обувь и руки героя
#include "res://shaders/vol.gdshaderinc"
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grime_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 tint : source_color = vec3(1.0);
uniform float rough = 0.92;
uniform float spec = 0.25;
uniform float nstr = 1.0;
uniform float skin = 0.0;
uniform vec3 lens = vec3(0.0);      // стекло фонаря: рядом с ним рука чуть подсвечена
uniform float spill = 0.0;
uniform vec4 foot_a = vec4(0.0);    // где стоят ступни и сколько на них грязи; foot_w — сколько воды
uniform vec4 foot_b = vec4(0.0);
uniform vec2 foot_w = vec2(0.0);
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 a = texture(alb, UV).rgb * tint;
	vec3 g = texture(grime_tex, UV * 2.3).rgb;
	a *= 0.80 + 0.40 * g.g;
	a *= 1.0 - 0.35 * smoothstep(0.45, 0.95, g.r) * (1.0 - 0.5 * skin);
	NORMAL_MAP = texture(nrm, UV).rgb;
	NORMAL_MAP_DEPTH = nstr;
	float ro = rough;
	float sc = spec;
	if (skin < 0.5) {      // ботинки и низ штанин мокнут и пачкаются
		vec4 ft = distance(wp, foot_a.xyz) < distance(wp, foot_b.xyz) ? foot_a : foot_b;
		float wt = ft.w == foot_a.w && ft.x == foot_a.x ? foot_w.x : foot_w.y;
		float h = wp.y - ft.y;
		float near = smoothstep(0.42, 0.30, length(wp.xz - ft.xz));
		float ns = texture(grime_tex, UV * 5.1).g - 0.5;
		float w = near * wt * smoothstep(0.34, 0.16, h + ns * 0.22);
		a *= 1.0 - 0.45 * w;
		ro = mix(ro, 0.30, w * 0.8);
		sc = mix(sc, 0.5, w);
		float md = near * smoothstep(0.0, 0.10, ft.w * 0.27 - h + ns * 0.26) * min(ft.w * 1.6, 1.0);
		a = mix(a, vec3(0.070, 0.050, 0.033) * (0.7 + 0.9 * g.g) * (1.0 - 0.35 * wt), md * 0.92);
		ro = mix(ro, 0.45, md);
	}
	ALBEDO = a;
	ROUGHNESS = ro;
	SPECULAR = sc;
	vec3 n = normalize(wn) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 l = lens - wp;
	float d2 = dot(l, l);
	float sp = spill * 0.016 / (d2 + 0.012) * (0.35 + 0.65 * max(dot(n, normalize(l)), 0.0));
	EMISSION = a * (baked_light(wp, n) + vec3(1.0, 0.80, 0.58) * sp);
}
