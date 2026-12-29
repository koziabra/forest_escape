shader_type spatial;
// kind: 0 трава, 1 асфальт, 2 бетон, 3 грунт, 4 лёд, 5 металл/краска
uniform int kind = 0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float stripes = 0.0;
varying vec3 wp;
varying vec3 wn;

float h2(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float n2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 an = abs(wn);
	vec2 p = an.y > 0.6 ? wp.xz : (an.x > an.z ? wp.zy : wp.xy);
	float dist = length(VERTEX);
	float fine = mix(n2(p * 28.0), 0.5, smoothstep(12.0, 45.0, dist));
	float mid = n2(p * 2.3);
	float big = n2(p * 0.13);
	vec3 c;
	float r = 0.9;
	if (kind == 0) c = mix(vec3(0.10, 0.17, 0.05), vec3(0.22, 0.25, 0.09), big * 0.7 + mid * 0.3) * (0.65 + 0.6 * fine);
	else if (kind == 1) { c = vec3(0.085) * (0.75 + 0.35 * fine + 0.35 * big); r = 0.85; }
	else if (kind == 2) {
		c = vec3(0.42, 0.41, 0.39) * (0.72 + 0.2 * fine + 0.3 * big);
		vec2 g = abs(fract(p / 3.0) - 0.5);
		c *= 1.0 - 0.35 * smoothstep(0.494, 0.498, max(g.x, g.y));
	}
	else if (kind == 3) c = mix(vec3(0.20, 0.13, 0.075), vec3(0.32, 0.23, 0.14), mid) * (0.7 + 0.5 * fine);
	else if (kind == 4) { c = mix(vec3(0.62, 0.76, 0.84), vec3(0.85, 0.92, 0.95), mid); r = 0.12; }
	else { c = vec3(0.55) * (0.85 + 0.2 * fine); r = 0.5; }
	c *= tint;
	if (stripes > 0.0) c = mix(c, vec3(0.04), step(0.5, fract((p.x + p.y) / stripes)));
	ALBEDO = c;
	ROUGHNESS = r;
	SPECULAR = 0.3;
}
