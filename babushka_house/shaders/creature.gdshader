shader_type spatial;
render_mode ambient_light_disabled, diffuse_burley, specular_schlick_ggx;
// Чёрная сухая кожа: бугры и жилы из шума, влажный отблеск. COLOR: r — голова, g — дыхание, b — качание, a — глазницы
#include "res://shaders/vol.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float seen = 1.0;
uniform float breath = 0.0;
varying vec3 lp;
varying vec3 ln;
varying vec4 w;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	lp = CUSTOM0.xyz;       // форма в покое: фактура не ползёт, когда тело движется
	ln = CUSTOM1.xyz;
	w = COLOR;
	VERTEX += NORMAL * COLOR.g * breath * 0.012;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float hgt(vec3 p, vec3 b) {
	vec3 q = p * vec3(3.4, 1.3, 3.4);
	float a = dot(b, vec3(texture(noise_tex, q.zy).r, texture(noise_tex, q.xz).r, texture(noise_tex, q.xy).r));
	// рёбра и позвонки
	float chest = smoothstep(1.50, 1.60, p.y) * smoothstep(2.02, 1.92, p.y) * smoothstep(0.17, 0.12, abs(p.x)) * w.g;
	float rib = pow(0.5 + 0.5 * sin((p.y + abs(p.x) * 0.55) * 128.0), 1.5);
	return a * 0.9 + rib * chest * 0.55;
}
void fragment() {
	vec3 b = pow(abs(normalize(ln)), vec3(4.0)); b /= b.x + b.y + b.z;
	float e = 0.004;
	float h = hgt(lp, b);
	vec3 g = (vec3(hgt(lp + vec3(e, 0.0, 0.0), b), hgt(lp + vec3(0.0, e, 0.0), b), hgt(lp + vec3(0.0, 0.0, e), b)) - h) / e;
	// рельеф из формы покоя — на согнутую поверхность
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL), r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 vg = (dot(g, dFdx(lp)) * r1 + dot(g, dFdy(lp)) * r2) / (abs(det) + 1e-9) * sign(det);
	vg *= min(1.0, 40.0 / (length(vg) + 1e-4));
	NORMAL = normalize(NORMAL - vg * 0.030);
	float pit = smoothstep(0.15, 0.9, w.a);
	vec3 a = mix(vec3(0.010, 0.0095, 0.0095), vec3(0.034, 0.029, 0.026), smoothstep(0.3, 0.9, h)) * (1.0 - 0.9 * pit) * mix(0.10, 1.35, seen);
	ALBEDO = a;
	ROUGHNESS = 0.52 + 0.3 * pit;
	SPECULAR = 0.13 * seen * (1.0 - pit);
	EMISSION = a * baked_light(wp, normalize(wn));
}
