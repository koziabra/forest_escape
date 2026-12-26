// Запечённый рассеянный свет (объём): R — небо и отражённая луна, G — керосиновая лампа,
// B — лампочка на крыльце, A — лампада (дом) или печь (баня).
global uniform vec3 amb_sky;
global uniform vec3 amb_in;       // свет неба внутри дома (отдельно от улицы)
global uniform float in_pow;      // меньше — мягче тени в глубине комнат
global uniform vec3 amb_a;
global uniform vec3 amb_b;
global uniform vec3 amb_c;
global uniform vec3 amb_d;       // лампа в соседском доме
global uniform vec3 amb_e;       // свеча в доме со ставнями
uniform float vol_d = 0.0;       // чья лампа: 0 — бабушкина, 1 — тёти Нюры, 2 — свеча
global uniform float hq;          // 1 — красивые отражения, 0 — слабый телефон
uniform sampler3D vol_tex : filter_linear, repeat_disable, hint_default_black;
uniform vec3 vol_min = vec3(0.0);
uniform vec3 vol_size = vec3(1.0);
uniform float vol_on = 0.0;
// мелкие тени в углах, под мебелью, за посудой (сетка 6 см)
uniform sampler3D ao_tex : filter_linear, repeat_disable, hint_default_white;
uniform vec3 ao_min = vec3(0.0);
uniform vec3 ao_size = vec3(1.0);
uniform float ao_on = 0.0;

// p — точка, n — куда смотрит поверхность, push — насколько далеко «смотрим» за светом
vec3 baked_at(vec3 wp, vec3 n, float push) {
	vec3 p = (wp + n * push - vol_min) / vol_size;
	vec3 e = min(p, 1.0 - p) * vol_size;
	float k = vol_on * clamp(min(e.x, min(e.y + 0.6, e.z)) / 0.7, 0.0, 1.0);
	float open_sky = 0.60 + 0.40 * n.y;
	if (k <= 0.0) { return amb_sky * open_sky; }
	vec4 v = textureLod(vol_tex, p, 0.0);
	float r = pow(max(v.r, 0.0), in_pow);
	v *= v;
	float dirk = 0.86 + 0.14 * n.y;
	vec3 inside = amb_in * r * dirk + ((vol_d > 1.5 ? amb_e : mix(amb_a, amb_d, vol_d)) * v.g + amb_b * v.b + amb_c * v.a) * dirk;
	return mix(amb_sky * open_sky, inside, k);
}
vec3 baked_light(vec3 wp, vec3 wn) { return baked_at(wp, wn, 0.11); }

float contact(vec3 wp, vec3 wn) {
	vec3 p = (wp + wn * 0.075 - ao_min) / ao_size;
	vec3 e = min(p, 1.0 - p);
	if (ao_on < 0.5 || min(e.x, min(e.y, e.z)) <= 0.0) { return 1.0; }
	float a = textureLod(ao_tex, p, 0.0).r;
	return mix(1.0, a, smoothstep(0.0, 0.03, min(e.x, min(e.y, e.z))));
}
