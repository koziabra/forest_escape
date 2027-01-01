shader_type spatial;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap;
uniform sampler2D dirt_n : hint_normal, filter_linear_mipmap;
uniform sampler2D conc : source_color, filter_linear_mipmap_anisotropic;
varying vec3 wp;
uniform sampler2D hmap : filter_nearest, repeat_disable;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec2 pad2;
varying float slope;
float hh(ivec2 i) { return texelFetch(hmap, clamp(i, ivec2(0), ivec2(1024)), 0).r; }
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz + VERTEX;
	ivec2 i = ivec2(round(o.xz / 8.0 + 512.0));
	VERTEX.y += hh(i) * 8.0;
	NORMAL = normalize(vec3(hh(i - ivec2(1, 0)) - hh(i + ivec2(1, 0)), 2.0, hh(i - ivec2(0, 1)) - hh(i + ivec2(0, 1))));
	wp = vec3(o.x, VERTEX.y, o.z); slope = 1.0 - NORMAL.y; TANGENT = vec3(1.0, 0.0, 0.0); BINORMAL = vec3(0.0, 0.0, 1.0); }
float box(vec2 p, vec2 c, vec2 h, float s) { vec2 q = abs(p - c) - h; return 1.0 - smoothstep(-s, s, max(q.x, q.y)); }
void fragment() {
	vec2 p = wp.xz;
	vec3 mk = texture(mask, p / 8200.0 + 0.5).rgb;
	float m1 = texture(dirt, p * 0.0031).g, m2 = texture(dirt, p * 0.017 + 0.3).g, m3 = texture(grass, p * 0.0007).g;
	vec3 g = texture(grass, p * 0.42).rgb;
	vec3 g2 = texture(grass, p.yx * 0.057 + 0.2).rgb;
	float dist = length(CAMERA_POSITION_WORLD - wp);
	g = mix(g, g2, smoothstep(8.0, 60.0, dist) * 0.65) * (0.9 + 2.0 * m1) ;
	g = mix(g, g * vec3(1.45, 1.25, 0.85), smoothstep(0.28, 0.5, m2));
	vec3 d = texture(dirt, p * 0.24).rgb;
	vec3 dw = textureLod(dirt, vec2(0.5), 12.0).rgb * (0.72 + 1.1 * m2);      // издалека плитка сливается в ровный цвет
	d = mix(d, mix(dw, vec3(dot(dw, vec3(0.33))) * vec3(1.15, 1.0, 0.8), 0.35), smoothstep(15.0, 110.0, dist));
	// поля: лоскуты разных посевов с рядами
	vec2 fp = mat2(vec2(0.92, 0.39), vec2(-0.39, 0.92)) * p / vec2(210.0, 150.0);
	vec2 fi = floor(fp); float fh = fract(sin(dot(fi, vec2(12.9, 78.2))) * 43758.5);
	vec2 fe = abs(fract(fp) - 0.5); float fld = mk.g * (1.0 - smoothstep(0.475, 0.49, max(fe.x, fe.y)));
	vec3 crop = fh < 0.33 ? g * vec3(2.6, 2.1, 1.0) : (fh < 0.66 ? g * vec3(0.95, 1.35, 0.7) : mix(d, g, 0.25) * 0.85);
	float rows = sin((fh < 0.5 ? fp.x * 210.0 : fp.y * 150.0) * 2.4);
	g = mix(g, crop * (1.0 + 0.16 * rows * (1.0 - smoothstep(40.0, 160.0, dist))), smoothstep(0.35, 0.6, fld));
	// под деревьями темнее, вдали сливается с кронами
	g = mix(g, g * vec3(0.42, 0.55, 0.42), smoothstep(0.1, 0.7, mk.b) * smoothstep(20.0, 500.0, dist) * 0.9);
	// грунтовые дороги с колеями
	float wob = sin(p.y * 0.021) * 5.0 + sin(p.y * 0.057) * 1.6 + 14.0;
	float rx = abs(p.x - wob); float zone = 1.0 - smoothstep(300.0, 420.0, length(p + vec2(0.0, 130.0)));
	float road = (1.0 - smoothstep(1.6, 2.7, rx + (m2 - 0.35) * 3.0));
	float rut = exp(-pow((rx - 0.95) * 3.2, 2.0));
	road *= mix(0.72, 1.0, rut) * (1.0 - smoothstep(250.0, 330.0, length(p + vec2(0.0, 130.0))));
	float rd = mk.r * 32.0;      // дальние дороги из карты
	float road2 = (1.0 - smoothstep(2.6, 4.2, rd + (m2 - 0.35) * 3.0)) * mix(0.78, 1.0, exp(-pow((rd - 1.3) * 1.8, 2.0)));
	road = max(road * zone, road2);
	float bare = smoothstep(0.42, 0.56, m2 + m1 * 0.45 - 0.06) * zone;
	float k = clamp(max(max(road, bare * 0.8), smoothstep(0.10, 0.22, slope)), 0.0, 1.0);
	float hb = texture(grass, p * 0.42).g * 1.5 - 0.3;
	k = smoothstep(0.25, 0.75, k + (0.3 - hb) * 0.5 * k * (1.0 - k) * 4.0);
	vec3 c = mix(g, d * (0.75 + 0.6 * m1) * (1.0 - rut * road * 0.25), k);
	// камни и снег на горах, песок у воды
	float rock = smoothstep(0.13, 0.27, slope + (m2 - 0.3) * 0.12) * smoothstep(20.0, 90.0, wp.y);
	rock = max(rock, smoothstep(190.0, 330.0, wp.y + m2 * 90.0) * 0.8);
	c = mix(c, texture(conc, p * 0.06).rgb * mix(vec3(0.5, 0.47, 0.42), vec3(0.75, 0.72, 0.68), m1), rock);
	c = mix(c, vec3(0.82, 0.85, 0.9), smoothstep(330.0, 390.0, wp.y + m2 * 110.0 - slope * 260.0));
	c = mix(c, vec3(dot(d, vec3(0.4))) * vec3(1.5, 1.3, 1.0), 1.0 - smoothstep(-3.4, -1.6, wp.y + m2));
	vec3 n = mix(texture(grass_n, p * 0.42).rgb, texture(dirt_n, p * 0.24).rgb, k);
	// бетонная площадка
	float pad = box(p, vec2(0.0), vec2(11.0), 0.03);
	vec2 sl = abs(fract(p / 5.5) - 0.5); float seam = smoothstep(0.488, 0.496, max(sl.x, sl.y));
	vec3 cc = texture(conc, p * 0.18).rgb * (1.0 - seam * 0.6);
	float r = length(p); float paint = (smoothstep(2.9, 2.93, r) - smoothstep(3.15, 3.18, r)) + box(p, vec2(-0.85, 0.0), vec2(0.14, 1.3), 0.01) + box(p, vec2(0.85, 0.0), vec2(0.14, 1.3), 0.01) + box(p, vec2(0.0), vec2(0.75, 0.14), 0.01);
	cc = mix(cc, vec3(0.75, 0.72, 0.62), clamp(paint, 0.0, 1.0) * smoothstep(0.2, 0.5, texture(conc, p * 0.6).g + 0.12));
	// площадка у выбранного места старта и взлётная полоса
	float pb = box(p, pad2, vec2(8.0), 0.03);
	vec3 rc = texture(conc, p * 0.09).rgb;
	vec2 rp = p - vec2(-1900.0, 1100.0);
	float run = box(rp, vec2(0.0), vec2(20.0, 660.0), 0.05);
	float aw = box(rp, vec2(62.0, -20.0), vec2(42.0, 180.0), 0.05);
	float fd = fract(rp.y / 40.0);
	float mark = box(vec2(rp.x, fd), vec2(0.0, 0.3), vec2(0.35, 0.3), 0.01) + box(vec2(abs(rp.x), rp.y), vec2(18.6, 0.0), vec2(0.35, 655.0), 0.05)
		+ step(620.0, abs(rp.y)) * step(abs(rp.y), 648.0) * step(0.5, fract(rp.x / 3.4)) * step(abs(rp.x), 16.0);
	vec3 asph = mix(rc * vec3(0.42, 0.43, 0.45), vec3(0.72), clamp(mark, 0.0, 1.0) * 0.85);
	c = mix(c, asph, max(run, 0.0)); c = mix(c, rc * 0.8, aw * (1.0 - run)); c = mix(c, rc, pb * (1.0 - pad) * (1.0 - run));
	n = mix(n, vec3(0.5, 0.5, 1.0), max(max(run, aw), pb));
	ALBEDO = mix(c, cc, pad);
	NORMAL_MAP = mix(n, vec3(0.5, 0.5, 1.0), pad);
	NORMAL_MAP_DEPTH = 1.2 * (1.0 - smoothstep(20.0, 120.0, dist));
	ROUGHNESS = mix(0.95, 0.8, pad);
	SPECULAR = 0.25;
}
