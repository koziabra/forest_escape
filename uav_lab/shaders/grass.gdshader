shader_type spatial;
// Пучки травы живут вокруг камеры: вершинный шейдер переносит их по кругу
render_mode cull_disabled, specular_disabled, diffuse_lambert_wrap;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform sampler2D hmap : filter_nearest, repeat_disable;
uniform sampler2D dirt : source_color, filter_linear_mipmap;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform float area = 60.0;
uniform vec3 center;
uniform vec2 pad2;
global uniform vec3 wind_v;
varying float shade;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec2 p = o.xz + area * round((center.xz - o.xz) / area);
	float r = fract(sin(dot(o.xz, vec2(12.98, 78.23))) * 43758.5);
	float m1 = textureLod(dirt, p * 0.0031, 0.0).g, m2 = textureLod(dirt, p * 0.017 + 0.3, 0.0).g;
	float wob = sin(p.y * 0.021) * 5.0 + sin(p.y * 0.057) * 1.6 + 14.0;
	float ok = smoothstep(2.2, 3.2, abs(p.x - wob)) * step(11.2, max(abs(p.x), abs(p.y))) * (1.0 - smoothstep(0.36, 0.52, m2 + m1 * 0.45 - 0.06));
	vec3 mk = textureLod(mask, p / 8200.0 + 0.5, 0.0).rgb;
	float zone = 1.0 - smoothstep(250.0, 420.0, length(p + vec2(0.0, 130.0)));
	ok = mix(1.0, ok, zone) * step(11.2, max(abs(p.x), abs(p.y))) * smoothstep(0.08, 0.13, mk.r);
	vec2 rw = abs(p - vec2(-1900.0, 1100.0)); ok *= step(24.0, rw.x) + step(668.0, rw.y);
	vec2 aw = abs(p - vec2(-1838.0, 1080.0)); ok *= 1.0 - step(aw.x, 42.5) * step(aw.y, 180.5);
	ok *= step(8.2, max(abs(p.x - pad2.x), abs(p.y - pad2.y)));
	float d = distance(p, center.xz);
	float s = ok * (1.0 - smoothstep(area * 0.32, area * 0.5, d)) * mix(0.5, 1.25, r) * (0.5 + 1.2 * m1);
	vec3 v = mat3(MODEL_MATRIX) * VERTEX * s;
	float t = TIME * 1.9 + p.x * 0.22 + p.y * 0.17;
	v.xz += wind_v.xz * v.y * (0.05 + 0.035 * sin(t) + 0.02 * sin(t * 2.7 + r * 6.0));
	// высота с того же треугольника, что и у земли
	vec2 gp = clamp(p / 8.0 + 512.0, vec2(0.0), vec2(1023.0)); ivec2 gi = ivec2(gp); vec2 gf = gp - vec2(gi);
	float ha = texelFetch(hmap, gi + ivec2(1, 0), 0).r, hb = texelFetch(hmap, gi + ivec2(0, 1), 0).r;
	float h = gf.x + gf.y < 1.0 ? texelFetch(hmap, gi, 0).r * (1.0 - gf.x - gf.y) + ha * gf.x + hb * gf.y
		: texelFetch(hmap, gi + ivec2(1, 1), 0).r * (gf.x + gf.y - 1.0) + ha * (1.0 - gf.y) + hb * (1.0 - gf.x);
	h *= 8.0;
	if (h < -3.6) { v *= 0.0; }
	VERTEX = (VIEW_MATRIX * vec4(p.x + v.x, h + v.y - 0.02, p.y + v.z, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	MODELVIEW_MATRIX = mat4(1.0);
	shade = mix(0.45, 1.15, UV.y < 0.5 ? 1.0 : 0.0) * mix(0.7, 1.15, r);
}
void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * vec3(0.62, 0.8, 0.5) * shade * 0.8;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 1.0;
	BACKLIGHT = c.rgb * 0.3;
}
