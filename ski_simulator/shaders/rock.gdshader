shader_type spatial;
uniform sampler2D detail_noise : filter_linear_mipmap, repeat_enable;
varying vec3 wn;
varying vec3 wp;
void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float a = texture(detail_noise, (wp.xz + wp.y * 0.7) * 0.35).r;
	float b = texture(detail_noise, (wp.zx - wp.y) * 0.06).r;
	vec3 rock = mix(vec3(0.10, 0.10, 0.105), vec3(0.33, 0.31, 0.29), a * 0.7 + b * 0.3);
	float s = smoothstep(0.45, 0.62, wn.y + (a - 0.5) * 0.5);
	ALBEDO = mix(rock, vec3(0.88, 0.91, 0.95), s);
	ROUGHNESS = 0.88;
}
