shader_type spatial;
render_mode ambient_light_disabled, cull_disabled, diffuse_lambert_wrap, specular_disabled;
global uniform vec3 amb_sky;
global uniform float wind_t;
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float sway = 0.1;
uniform float base_dark = 0.0;   // трава темнее у земли
uniform float bright = 1.0;
uniform float cut = 0.38;
uniform float patchy = 0.0;       // пятна: сухая жёлтая и живая зелёная трава
uniform sampler2D grime_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D gao : filter_linear, repeat_disable, hint_default_white;
uniform vec4 gao_r = vec4(0.0, 0.0, 1.0, 1.0);
varying vec3 tone;
void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float amt = COLOR.a * sway;
	float gust = 0.55 + 0.45 * sin(wind_t * 0.37 + o.x * 0.09 + o.z * 0.05);
	vec3 off = vec3(sin(wind_t * 1.7 + w.x * 0.7 + w.z * 0.4) + 0.4 * sin(wind_t * 4.3 + w.z * 2.0), 0.0, 0.6 * cos(wind_t * 1.3 + w.x * 0.5));
	VERTEX += (inverse(MODEL_MATRIX) * vec4(off * amt * gust, 0.0)).xyz;
	tone = COLOR.rgb * (0.7 + 0.6 * fract(sin(dot(o.xz, vec2(12.98, 78.23))) * 43758.5));
	if (patchy > 0.0) {
		float q = textureLod(grime_tex, o.xz * 0.047, 0.0).r;
		tone *= mix(vec3(0.80, 1.08, 0.74), vec3(1.34, 1.20, 0.90), smoothstep(0.35, 0.65, q));
		tone *= mix(1.0, textureLod(gao, (o.xz - gao_r.xy) / gao_r.zw, 0.0).r, 0.8);
	}
}
void fragment() {
	vec4 t = texture(alb, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	float d = mix(1.0, 1.0 - UV.y * 0.75, base_dark);
	vec3 a = t.rgb * tone * bright * d;
	ALBEDO = a;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	NORMAL = normalize(mix(NORMAL, VIEW, 0.55));   // мягкий свет в глубину листвы
	ROUGHNESS = 0.95;
	EMISSION = a * amb_sky * 0.75;
}
