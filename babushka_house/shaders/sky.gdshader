shader_type sky;
uniform vec3 moon_dir = vec3(0.0, 0.5, -1.0);
uniform float day = 0.0;
uniform float gain = 1.0;
global uniform float wind_t;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
float cloud(vec3 d, float t) {
	vec2 u = d.xz / (d.y + 0.22) * 0.16;
	float a = texture(noise_tex, u + vec2(t * 0.0016, t * 0.0004)).r;
	float b = texture(noise_tex, u * 2.7 + vec2(t * 0.003, 0.0)).g;
	return smoothstep(0.30, 0.95, a * 0.68 + b * 0.32);
}
void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 c = mix(vec3(0.020, 0.027, 0.038), vec3(0.0035, 0.0055, 0.011), smoothstep(0.0, 0.5, h));
	vec3 md = normalize(moon_dir);
	float m = max(dot(d, md), 0.0);
	float cl = d.y > -0.05 ? cloud(d, wind_t) : 0.5;
	float ang = acos(min(m, 1.0));
	float disc = smoothstep(0.0215, 0.0195, ang);
	vec3 rgt = normalize(cross(md, vec3(0.0, 1.0, 0.0)));
	vec2 q = vec2(dot(d, rgt), dot(d, cross(rgt, md))) * 9.0;
	float crat = 0.55 + 0.6 * texture(noise_tex, q + 0.31).r;
	// звёзды
	vec3 sp = floor(d * 190.0);
	float s = fract(sin(dot(sp, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float star = step(0.9982, s) * smoothstep(0.05, 0.4, h) * fract(s * 7919.0);
	c += star * vec3(0.20, 0.23, 0.28) * (1.0 - cl);
	c += disc * crat * vec3(1.5, 1.45, 1.28) * (1.0 - cl * 0.80);
	float halo = pow(m, 220.0) * 0.17 + pow(m, 24.0) * 0.045 + pow(m, 5.0) * 0.010;
	vec3 cc = vec3(0.012, 0.015, 0.021) + vec3(0.75, 0.80, 0.88) * halo;
	c = mix(c + halo * vec3(0.35, 0.40, 0.50), cc * (0.35 + 0.95 * cl), cl * 0.85);
	c = mix(c, vec3(0.0145, 0.0170, 0.0205), smoothstep(0.22, 0.02, d.y));
	if (day > 0.0) {
		// бледное туманное утро
		float o = d.y > -0.05 ? texture(noise_tex, d.xz / (d.y + 0.30) * 0.10 + 0.2).r * 0.65 + texture(noise_tex, d.xz / (d.y + 0.30) * 0.31).g * 0.35 : 0.5;
		vec3 b = mix(vec3(0.60, 0.61, 0.60), vec3(0.24, 0.31, 0.40), smoothstep(0.0, 0.8, h));
		b = mix(b, mix(vec3(0.38, 0.40, 0.43), vec3(0.74, 0.73, 0.70), smoothstep(0.35, 0.75, o)), smoothstep(0.02, 0.25, h) * 0.75);
		b += vec3(1.0, 0.78, 0.50) * (pow(m, 6.0) * 0.16 + pow(m, 60.0) * 0.5);
		b = mix(b, vec3(0.55, 0.56, 0.55), smoothstep(0.16, 0.0, d.y));
		c = mix(c, b, day);
	}
	COLOR = c * gain;
}
