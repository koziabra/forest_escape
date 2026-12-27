shader_type spatial;
render_mode ambient_light_disabled, diffuse_burley;
// Земля: трава, тропинка, сырость и лужи. Лужи отражают небо и светило.
#include "res://shaders/vol.gdshaderinc"
global uniform vec3 sun_dir;
global uniform vec3 sky_ref;      // цвет неба в отражении
global uniform float wind_t;
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D alb2 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm2 : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grime_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D gao : filter_linear, repeat_disable, hint_default_white;
uniform vec4 gao_r = vec4(0.0, 0.0, 1.0, 1.0);
// круги на воде от шагов: x, z, когда начались, сила (ground_fx.gd)
uniform vec4 rings[12];
uniform float fx_t = 0.0;
uniform float rings_on = 0.0;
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
	float ao = texture(gao, (wp.xz - gao_r.xy) / gao_r.zw).r;
	// лужи и сырая грязь на тропинке
	float low = texture(grime_tex, wp.xz * 0.19 + 0.37).r + (hg - 0.5) * 0.12 - (n.r + n.g - 1.0) * 0.10;
	float wet = smoothstep(0.40, 0.62, low) * smoothstep(0.35, 0.95, COLOR.r) * smoothstep(0.55, 0.9, ao);
	float pud = smoothstep(0.62, 0.70, low) * smoothstep(0.75, 0.98, COLOR.r) * smoothstep(0.7, 0.95, ao);
	vec2 rp = vec2(0.0);
	float crest = 0.0;
	if (rings_on > 0.5 && pud > 0.02) {
		for (int i = 0; i < 12; i++) {
			float age = fx_t - rings[i].z;
			vec2 to = wp.xz - rings[i].xy;
			float d = length(to);
			if (age <= 0.0 || age > 3.0 || d > 1.6) { continue; }
			// пакет волн бежит наружу и затухает
			float w = (d - age * 0.42) / (0.05 + age * 0.09);
			float s = rings[i].w * exp(-w * w) * exp(-age * 1.2) * smoothstep(0.0, 0.05, age);
			float ph = d * 85.0 - age * 46.0;
			rp += to / max(d, 0.01) * cos(ph) * s;
			crest += sin(ph) * s;
		}
		rp *= pud;
		crest *= pud;
	}
	a *= 1.0 - 0.45 * wet;
	a = mix(a, a * vec3(0.42, 0.38, 0.33), pud);
	ALBEDO = a;
	NORMAL_MAP = vec3(mix(n.rg, vec2(0.5) + rp * vec2(0.5, -0.5), pud), 1.0);
	NORMAL_MAP_DEPTH = 1.4;
	ROUGHNESS = mix(mix(n.b, 0.48, wet), 0.07, pud);
	SPECULAR = mix(0.35, 0.5, wet);
	vec3 lit = baked_light(wp, vec3(0.0, 1.0, 0.0)) * ao;
	EMISSION = a * lit;
	if (wet > 0.01) {
		vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
		rp = rp * 0.9 + vec2(sin(wind_t * 1.9 + wp.x * 21.0 + wp.z * 9.0), cos(wind_t * 1.6 + wp.z * 19.0)) * 0.006 * pud;
		vec3 wnr = normalize(vec3((n.r - 0.5) * 0.5 * (1.0 - pud) + rp.x, 1.0, (n.g - 0.5) * 0.5 * (1.0 - pud) + rp.y));
		vec3 r = reflect(-v, wnr);
		float f = 0.03 + 0.97 * pow(1.0 - clamp(dot(wnr, v), 0.0, 1.0), 5.0);
		// тёмная полоса леса у горизонта, рваные верхушки
		float tree = 0.26 + 0.16 * texture(grime_tex, vec2(atan(r.x, r.z) * 0.9, 0.3)).b;
		vec3 s = sky_ref * mix(0.12, 1.0, smoothstep(tree - 0.05, tree + 0.05, r.y));
		s += sky_ref * 3.0 * pow(max(dot(r, sun_dir), 0.0), 60.0);
		f += max(crest, 0.0) * 0.42;
		f *= 1.0 + 0.6 * min(crest, 0.0);
		EMISSION += s * f * mix(0.22 * wet, 1.0, pud) * ao;
	}
}
