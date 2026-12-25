shader_type spatial;
render_mode cull_disabled, skip_vertex_transform;
// Трава вокруг камеры: пучки сами переезжают вслед за ней, процессор не нагружается.
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform sampler2D noise : repeat_enable, filter_linear;
uniform vec3 eye;
uniform float t;
uniform float wind = 1.0;
uniform float area = 90.0;
varying float tip;
varying float tone;

void vertex() {
	vec2 o = MODEL_MATRIX[3].xz;
	vec2 p = o + floor((eye.xz - o) / area + 0.5) * area;
	vec2 uv = p / 4096.0 + 0.5;
	float h = texture(hmap, uv).r;
	float e = 1.0 / 256.0;
	vec2 g = vec2(texture(hmap, uv + vec2(e, 0.0)).r - h, texture(hmap, uv + vec2(0.0, e)).r - h) / 16.0;
	float n = textureLod(noise, p * 0.0021, 0.0).r * 0.55 + textureLod(noise, p * 0.043, 0.0).r * 0.5;
	float s = 1.0 - smoothstep(0.55, 0.66, n);
	s *= step(5.2, h) * step(length(g), 0.45);
	s *= abs(p.x) < 23.0 && abs(p.y) < 482.0 ? 0.0 : 1.0;
	s *= 1.0 - smoothstep(area * 0.33, area * 0.5, distance(p, eye.xz));
	tip = VERTEX.y / 0.55;
	tone = fract(sin(dot(o, vec2(12.9, 78.2))) * 43758.5);
	vec3 v = mat3(MODEL_MATRIX) * VERTEX * s;
	float w = sin(t * 2.2 + p.x * 0.35 + p.y * 0.2) * 0.06 + sin(t * 5.1 + p.x) * 0.02;
	v.xz += vec2(w, w * 0.6) * tip * tip * (0.5 + wind);
	VERTEX = v + vec3(p.x, h - 0.03, p.y);
	NORMAL = vec3(0.0, 1.0, 0.0);
	// вершины уже в мировых координатах
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(VERTEX, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 c = mix(vec3(0.08, 0.12, 0.03), vec3(0.24, 0.27, 0.09), tone * 0.6 + 0.2);
	ALBEDO = c * mix(0.45, 1.35, clamp(tip, 0.0, 1.0));
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
