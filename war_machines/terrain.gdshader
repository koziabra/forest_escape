shader_type spatial;
// Рельеф: трава, земля, скалы и песок смешиваются по высоте и уклону.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
}

void fragment() {
	vec2 u = wp.xz;
	float d1 = texture(noise, u * 0.31).r;
	float d2 = texture(noise, u * 0.043).r;
	float mac = texture(noise, u * 0.0021).r;
	float dist = length(VERTEX);
	float near = clamp(1.0 - dist / 160.0, 0.0, 1.0);
	float k = mix(d2, d1, 0.35 + 0.35 * near);
	vec3 grass = mix(vec3(0.075, 0.115, 0.03), vec3(0.19, 0.2, 0.07), smoothstep(0.3, 0.7, k * 0.6 + mac * 0.4));
	vec3 soil = mix(vec3(0.13, 0.095, 0.06), vec3(0.25, 0.19, 0.12), k);
	vec3 col = mix(grass, soil, smoothstep(0.56, 0.7, mac * 0.55 + d2 * 0.5));
	float rough = 0.95;
	// скалы — проекция сбоку, чтобы не тянулись
	vec2 ru = abs(wn.x) > abs(wn.z) ? wp.zy : wp.xy;
	float r1 = texture(noise, ru * vec2(0.05, 0.12)).r;
	vec3 rock = mix(vec3(0.13, 0.125, 0.115), vec3(0.36, 0.34, 0.31), r1 * 0.7 + d1 * 0.3);
	float steep = smoothstep(0.9, 0.8, wn.y + (k - 0.5) * 0.12);
	col = mix(col, rock, steep);
	float sand = smoothstep(5.2, 3.6, wp.y + (k - 0.5) * 2.5);
	col = mix(col, mix(vec3(0.42, 0.35, 0.22), vec3(0.55, 0.47, 0.31), d1), sand);
	float wet = smoothstep(1.3, 0.3, wp.y);
	col *= mix(1.0, 0.45, wet);
	rough = mix(rough, 0.35, wet);
	col = mix(col, vec3(0.012, 0.05, 0.07), smoothstep(-1.0, -9.0, wp.y));
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	vec3 b = texture(nrm, u * 0.31).rgb * near + texture(nrm, u * 0.06).rgb - vec3(0.5) * (1.0 + near);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(b.x, 0.0, -b.y, 0.0)).xyz * (0.8 + steep));
}
