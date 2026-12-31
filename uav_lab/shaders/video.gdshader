shader_type canvas_item;
// Изображение с курсовой камеры: дисторсия, шум, помехи, ПНВ
uniform sampler2D scr : hint_screen_texture, filter_linear;
uniform int kind = 0;
uniform float q = 1.0;
float h(vec2 p) { vec3 a = fract(vec3(p.xyx) * .1031); a += dot(a, a.yzx + 33.33); return fract((a.x + a.y) * a.z); }
void fragment() {
	vec2 c = SCREEN_UV - 0.5; float r2 = dot(c, c);
	vec2 uv = 0.5 + c * (0.90 + 0.20 * r2);
	float t = floor(TIME * 30.0);
	float bad = 1.0 - q;
	vec3 col;
	if (kind == 1) {
		float ln = floor(uv.y * 480.0);
		uv.x += (h(vec2(ln, t)) - 0.5) * (0.0015 + 0.05 * bad * bad) + step(0.985 - bad * 0.25, h(vec2(floor(uv.y * 14.0), t))) * 0.05 * bad;
		vec3 a = textureLod(scr, uv + vec2(0.0016, 0.0), 0.0).rgb, b = textureLod(scr, uv - vec2(0.0016, 0.0), 0.0).rgb;
		col = vec3(a.r, (a.g + b.g) * 0.5, b.b);
		col = mix(vec3(dot(col, vec3(.3, .59, .11))), col, 0.72) * (0.94 + 0.06 * sin(uv.y * 480.0 * PI)) ;
		float n = h(floor(uv * vec2(640.0, 480.0)) + t * 7.0);
		col = mix(col, vec3(n), 0.05 + 0.85 * smoothstep(0.25, 0.95, bad));
	} else {
		float px = 0.0;
		if (bad > 0.35) { vec2 g = vec2(64.0, 36.0) / (0.4 + bad); vec2 id = floor(uv * g); if (h(id + t) < (bad - 0.35) * 1.3) { uv = (id + 0.5) / g; px = 0.1; } }
		col = textureLod(scr, uv, 0.0).rgb + px * bad;
	}
	if (kind == 2) {
		float l = dot(col, vec3(.3, .59, .11)); l = 1.0 - exp(-l * 4.5);
		l += (h(floor(uv * vec2(900.0, 500.0)) + t * 3.0) - 0.5) * 0.14;
		col = vec3(0.12, 1.0, 0.32) * l * smoothstep(0.62, 0.45, length(c * vec2(1.1, 0.95)));
	}
	COLOR = vec4(col * (1.0 - r2 * 0.75), 1.0);
}
