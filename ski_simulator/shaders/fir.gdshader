shader_type spatial;
render_mode cull_disabled;
// Лапы ели с навалившим снегом. COLOR.r — близость к стволу (затенение), COLOR.g — раскачка.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float snow_amount = 0.75;
uniform float wind = 1.0;
varying float rnd;

void vertex() {
	rnd = fract(MODEL_MATRIX[3].x * 0.731 + MODEL_MATRIX[3].z * 0.417);
	float t = TIME * 1.3 + rnd * 40.0;
	VERTEX.xz += vec2(sin(t), cos(t * 0.8)) * 0.006 * COLOR.g * wind;
	VERTEX.y += sin(t * 1.9 + UV.x * 3.0) * 0.004 * COLOR.g * wind;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	vec2 dx = dFdx(UV * 256.0);
	vec2 dy = dFdy(UV * 256.0);
	float lod = 0.5 * log2(max(max(dot(dx, dx), dot(dy, dy)), 1e-6));
	ALPHA = clamp(t.a * (1.0 + max(lod, 0.0) * 0.38), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	float snow_tex = smoothstep(0.45, 0.65, t.b);
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec3 nn = normalize(NORMAL);
	float s = snow_tex * smoothstep(-0.3, 0.5, dot(nn, up)) * snow_amount;
	if (!FRONT_FACING) { s *= 0.35; }
	vec3 green = mix(vec3(0.030, 0.062, 0.040), vec3(0.060, 0.105, 0.055), t.g * 1.4) * (0.75 + rnd * 0.5);
	vec3 col = mix(green, vec3(0.86, 0.90, 0.95), s);
	float occl = mix(1.0, 0.45, COLOR.r);
	ALBEDO = col * occl;
	NORMAL = nn;
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	BACKLIGHT = green * 0.5;
}
