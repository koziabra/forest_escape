// Общая поверхность: дерево, обои, посуда, ткань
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
uniform float gloss = 0.0;        // отражение комнаты: полированное дерево, эмаль
uniform vec3 glow_col = vec3(0.0);
varying vec3 wp;
varying vec3 wn;

void surface(vec2 uv, vec4 vc, bool front, vec3 view, mat3 inv_view, vec3 tg, vec3 bt, vec3 nv,
		out vec3 o_alb, out vec3 o_nrm, out float o_rough, out vec3 o_em) {
	vec3 a = texture(alb, uv).rgb * tint * pow(vc.rgb, vec3(cg));
	vec3 n = texture(nrm, uv).rgb;
	vec3 wnn = normalize(wn) * (front ? 1.0 : -1.0);
	// крупные пятна грязи в мировых координатах убирают повторяемость фактур
	vec2 gp = abs(wn.y) > 0.6 ? wp.xz : vec2(wp.x + wp.z, wp.y);
	vec3 g = texture(grime_tex, gp * 0.23).rgb;
	float dirt = smoothstep(0.42, 0.95, g.r) * grime;
	a *= 1.0 - 0.62 * dirt;
	a *= 0.86 + 0.28 * g.g;
	// мелкое зерно вблизи: фактура не расплывается, когда подходишь вплотную
	float near = smoothstep(2.6, 0.5, -view.z);
	if (near > 0.01) { a *= 1.0 + (texture(grime_tex, gp * 5.3).g - 0.5) * 0.55 * near; }
	float ao = contact(wp, wnn);
	// грязь копится в углах
	a *= mix(vec3(0.74, 0.70, 0.66), vec3(1.0), smoothstep(0.15, 0.85, ao + (g.g - 0.5) * 0.35));
	o_alb = a;
	o_nrm = vec3(n.rg, 1.0);
	float ro = clamp(n.b * rough_mul + dirt * 0.25, 0.12, 1.0);
	o_rough = ro;
	// нормаль с рельефом: рассеянный свет тоже ложится по бугоркам
	vec2 q = (n.rg * 2.0 - 1.0) * nstr;
	vec3 vn = normalize(nv + tg * q.x + bt * q.y);
	vec3 pn = normalize(inv_view * vn);
	vec3 lit = baked_at(wp, pn, 0.19);
	float cav = ao * (1.0 - 0.45 * clamp(length(q) * 0.7, 0.0, 1.0));
	o_em = a * lit * cav + glow_col;
	if (gloss > 0.0 && hq > 0.5) {
		vec3 v = inv_view * normalize(-view);
		vec3 r = reflect(-v, normalize(mix(wnn, pn, 0.55)));
		float f = 0.04 + 0.30 * pow(1.0 - clamp(dot(wnn, v), 0.12, 1.0), 4.0);
		float s = 1.0 - ro; s *= s;
		o_em += min(baked_at(wp, r, 0.95) * f * s * gloss * ao, vec3(0.5))
			* max(smoothstep(0.95, 0.99, abs(wnn.y)), smoothstep(4.5, 1.8, -view.z));      // вдали кромки не рябят
	}
}
