// Запечённый рассеянный свет (объём): R — небо и отражённая луна, G — керосиновая лампа,
// B — лампочка на крыльце, A — лампада (дом) или печь (баня).
global uniform vec3 amb_sky;
global uniform vec3 amb_in;       // свет неба внутри дома (отдельно от улицы)
global uniform float in_pow;      // меньше — мягче тени в глубине комнат
global uniform vec3 amb_a;
global uniform vec3 amb_b;
global uniform vec3 amb_c;
uniform sampler3D vol_tex : filter_linear, repeat_disable, hint_default_black;
uniform vec3 vol_min = vec3(0.0);
uniform vec3 vol_size = vec3(1.0);
uniform float vol_on = 0.0;

vec3 baked_light(vec3 wp, vec3 wn) {
	vec3 p = (wp + wn * 0.11 - vol_min) / vol_size;
	vec3 e = min(p, 1.0 - p) * vol_size;
	float k = vol_on * clamp(min(e.x, min(e.y + 0.6, e.z)) / 0.7, 0.0, 1.0);
	float open_sky = 0.62 + 0.38 * wn.y;
	if (k <= 0.0) { return amb_sky * open_sky; }
	vec4 v = textureLod(vol_tex, p, 0.0);
	float r = pow(max(v.r, 0.0), in_pow);
	v *= v;
	float dirk = 0.86 + 0.14 * wn.y;
	vec3 inside = amb_in * r * dirk + (amb_a * v.g + amb_b * v.b + amb_c * v.a) * dirk;
	return mix(amb_sky * open_sky, inside, k);
}
