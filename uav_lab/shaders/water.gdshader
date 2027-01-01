shader_type spatial;
render_mode cull_back, shadows_disabled;
uniform sampler2D hmap : filter_nearest, repeat_disable;
uniform sampler2D rip : hint_normal, filter_linear_mipmap;
global uniform vec3 wind_v;
varying vec3 wp;
float hh(vec2 p) {
	vec2 g = clamp(p / 8.0 + 512.0, vec2(0.0), vec2(1023.0)); ivec2 i = ivec2(g); vec2 f = g - vec2(i);
	return mix(mix(texelFetch(hmap, i, 0).r, texelFetch(hmap, i + ivec2(1, 0), 0).r, f.x), mix(texelFetch(hmap, i + ivec2(0, 1), 0).r, texelFetch(hmap, i + ivec2(1, 1), 0).r, f.x), f.y) * 8.0;
}
void vertex() { wp = VERTEX; TANGENT = vec3(1.0, 0.0, 0.0); BINORMAL = vec3(0.0, 0.0, 1.0); }
void fragment() {
	float deep = -4.0 - hh(wp.xz);
	vec2 w = (wind_v.xz * 0.12 + 0.25) * TIME;
	vec3 n = texture(rip, (wp.xz - w) * 0.05).rgb * 0.5 + texture(rip, (wp.zx + w * 0.7) * 0.013).rgb * 0.5;
	float dist = length(CAMERA_POSITION_WORLD - wp);
	ALBEDO = mix(vec3(0.10, 0.13, 0.08), vec3(0.012, 0.045, 0.055), smoothstep(0.0, 4.0, deep));
	ALBEDO = mix(ALBEDO, vec3(0.45), (1.0 - smoothstep(0.05, 0.35, deep + n.x * 0.3 - 0.1)) * 0.4);
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = clamp(0.15 + length(wind_v) * 0.05, 0.15, 0.8) * (1.0 - smoothstep(200.0, 1500.0, dist) * 0.7);
	ROUGHNESS = 0.06 + 0.16 * smoothstep(50.0, 1500.0, dist);
	SPECULAR = 0.6;
}
