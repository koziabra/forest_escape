shader_type spatial;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap;
uniform sampler2D dirt_n : hint_normal, filter_linear_mipmap;
uniform sampler2D conc : source_color, filter_linear_mipmap_anisotropic;
varying vec3 wp;
varying float slope;
void vertex() { wp = VERTEX; slope = 1.0 - NORMAL.y; TANGENT = vec3(1.0, 0.0, 0.0); BINORMAL = vec3(0.0, 0.0, 1.0); }
float box(vec2 p, vec2 c, vec2 h, float s) { vec2 q = abs(p - c) - h; return 1.0 - smoothstep(-s, s, max(q.x, q.y)); }
void fragment() {
	vec2 p = wp.xz;
	float m1 = texture(dirt, p * 0.0031).g, m2 = texture(dirt, p * 0.017 + 0.3).g, m3 = texture(grass, p * 0.0007).g;
	vec3 g = texture(grass, p * 0.42).rgb;
	vec3 g2 = texture(grass, p.yx * 0.057 + 0.2).rgb;
	float dist = length(CAMERA_POSITION_WORLD - wp);
	g = mix(g, g2, smoothstep(8.0, 60.0, dist) * 0.65) * (0.9 + 2.0 * m1) ;
	g = mix(g, g * vec3(1.45, 1.25, 0.85), smoothstep(0.28, 0.5, m2));
	vec3 d = texture(dirt, p * 0.24).rgb;
	// грунтовые дороги с колеями
	float wob = sin(p.y * 0.021) * 5.0 + sin(p.y * 0.057) * 1.6 + 14.0;
	float rx = abs(p.x - wob); float zone = 1.0 - smoothstep(300.0, 420.0, length(p + vec2(0.0, 130.0)));
	float road = (1.0 - smoothstep(1.6, 2.7, rx + (m2 - 0.35) * 3.0));
	float rut = exp(-pow((rx - 0.95) * 3.2, 2.0));
	road *= mix(0.72, 1.0, rut);
	float bare = smoothstep(0.42, 0.56, m2 + m1 * 0.45 - 0.06) * zone;
	float k = clamp(max(max(road * zone, bare * 0.8), smoothstep(0.10, 0.22, slope)), 0.0, 1.0);
	float hb = texture(grass, p * 0.42).g * 1.5 - 0.3;
	k = smoothstep(0.25, 0.75, k + (0.3 - hb) * 0.5 * k * (1.0 - k) * 4.0);
	vec3 c = mix(g, d * (0.75 + 0.6 * m1) * (1.0 - rut * road * 0.25), k);
	vec3 n = mix(texture(grass_n, p * 0.42).rgb, texture(dirt_n, p * 0.24).rgb, k);
	// бетонная площадка
	float pad = box(p, vec2(0.0), vec2(11.0), 0.03);
	vec2 sl = abs(fract(p / 5.5) - 0.5); float seam = smoothstep(0.488, 0.496, max(sl.x, sl.y));
	vec3 cc = texture(conc, p * 0.18).rgb * (1.0 - seam * 0.6);
	float r = length(p); float paint = (smoothstep(2.9, 2.93, r) - smoothstep(3.15, 3.18, r)) + box(p, vec2(-0.85, 0.0), vec2(0.14, 1.3), 0.01) + box(p, vec2(0.85, 0.0), vec2(0.14, 1.3), 0.01) + box(p, vec2(0.0), vec2(0.75, 0.14), 0.01);
	cc = mix(cc, vec3(0.75, 0.72, 0.62), clamp(paint, 0.0, 1.0) * smoothstep(0.2, 0.5, texture(conc, p * 0.6).g + 0.12));
	ALBEDO = mix(c, cc, pad);
	NORMAL_MAP = mix(n, vec3(0.5, 0.5, 1.0), pad);
	NORMAL_MAP_DEPTH = 1.2 * (1.0 - smoothstep(20.0, 120.0, dist));
	ROUGHNESS = mix(0.95, 0.8, pad);
	SPECULAR = 0.25;
}
