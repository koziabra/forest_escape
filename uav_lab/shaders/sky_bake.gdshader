shader_type canvas_item;
// Небо рисуется один раз в текстуру (равнопромежуточная проекция), потом почти бесплатно
render_mode unshaded, blend_disabled;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float cover = 0.45;
uniform float night = 0.0;
uniform float haze = 0.15;
uniform vec3 sun_col = vec3(1.0);
float h3(vec3 p) { p = fract(p * vec3(.1031, .1030, .0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float n3(vec3 x) {
	vec3 i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { float a = .5, s = 0.; for (int i = 0; i < 7; i++) { s += a * n3(p); p = p * 2.03 + vec3(17.1, 9.2, 3.7); a *= .5; } return s; }
void fragment() {
	float phi = (UV.x - 0.5) * TAU, th = UV.y * PI;
	vec3 d = vec3(sin(phi) * sin(th), cos(th), -cos(phi) * sin(th));
	float y = max(d.y, 0.0), mu = dot(d, sun_dir), el = sun_dir.y;
	float day = smoothstep(-0.12, 0.25, el);
	// рассеяние Рэлея и Ми, приближённо
	float air = 1.0 / (y + 0.09 + 0.02 * haze), sair = 1.0 / (max(el, 0.0) + 0.07);
	vec3 br = vec3(0.058, 0.135, 0.331);
	vec3 ext = exp(-br * sair * 0.42);
	vec3 ray = (1.0 - exp(-br * air * 0.42)) * (0.75 + 0.4 * mu * mu);
	vec3 col = ray * mix(ext, vec3(1.0), 0.4) * 1.55 * day;
	float g = 0.78; float mie = (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * mu, 1.5);
	col += ext * mie * 0.055 * day * (1.0 - exp(-air * (0.05 + haze * 0.12)));
	vec3 hz = mix(vec3(0.62, 0.68, 0.74), ext * vec3(1.1, 0.95, 0.85), 0.55) * day;
	col = mix(col, hz * 0.85, exp(-y * mix(16.0, 3.0, haze)) * (0.45 + 0.5 * haze));
	// звёзды и луна
	vec3 nc = vec3(0.004, 0.007, 0.016) + vec3(0.012, 0.014, 0.02) * exp(-y * 6.0);
	vec3 sp = d * 420.0; float st = h3(floor(sp)); float sf = 1.0 - length(fract(sp) - 0.5) * 2.0;
	nc += step(0.9975, st) * max(sf, 0.0) * (0.25 + fract(st * 7777.0)) * smoothstep(0.0, 0.2, y);
	float mm = dot(d, normalize(vec3(-sun_dir.x, abs(el) + 0.25, -sun_dir.z)));
	nc += vec3(0.85, 0.9, 1.0) * (smoothstep(0.99975, 0.99985, mm) * (0.6 + 0.4 * fbm(d * 90.0)) + 0.05 * pow(max(mm, 0.0), 400.0));
	col += nc * night;
	float disc = smoothstep(0.99985, 0.99993, mu) * step(0.0, el + 0.05);
	col += sun_col * disc * 14.0;
	if (d.y > 0.0) {
		// кучевые облака с самозатенением
		vec3 p = d / (d.y + 0.12) * 1.5; p.y = 0.0;
		vec3 q = p + 0.35 * vec3(fbm(p * 1.3 + 4.0), 0.0, fbm(p * 1.3 + 11.0));
		float th0 = mix(0.72, 0.34, cover);
		float n = fbm(q * 1.15);
		float c = smoothstep(th0, th0 + 0.2, n);
		vec2 sd = normalize(sun_dir.xz + 0.0001) * mix(0.16, 0.05, max(el, 0.0));
		float sh = fbm((q + vec3(sd.x, 0.0, sd.y)) * 1.15);
		float lit = clamp(0.62 + (n - sh) * 4.2 - (n - th0) * 0.95, 0.0, 1.0);
		vec3 base = mix(vec3(0.33, 0.38, 0.46), ext, 0.12) * (0.12 + 0.88 * day);
		vec3 cc = mix(base * 0.8, ext * 1.25 + 0.05, lit) * day + vec3(0.02, 0.024, 0.035) * night * (0.4 + lit);
		cc += ext * pow(max(mu, 0.0), 24.0) * (1.0 - smoothstep(th0, th0 + 0.26, n)) * 1.6 * day;
		float fade = smoothstep(0.015, 0.16, d.y);
		col = mix(col, cc, c * fade * 0.97);
		// перистые
		float ci = fbm(vec3(p.x * 0.6 + p.z * 0.3, 7.0, p.z * 2.6 - p.x)) ;
		col = mix(col, ext * day * 0.95 + 0.02, smoothstep(0.55, 0.85, ci) * 0.3 * fade * (1.0 - c) * smoothstep(0.0, 0.5, cover));
	} else {
		col = mix(col, vec3(0.16, 0.17, 0.12) * (day * 0.8 + 0.02), smoothstep(0.0, -0.1, d.y));
	}
	COLOR = vec4(max(col, 0.0), 1.0);
}
