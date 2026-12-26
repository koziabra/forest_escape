shader_type spatial;
render_mode ambient_light_disabled, cull_disabled, diffuse_lambert_wrap;
// Опавшие листья: бурые, рыжие, жёлтые, мокрые
global uniform vec3 amb_sky;
uniform sampler2D grime_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D gao : filter_linear, repeat_disable, hint_default_white;
uniform vec4 gao_r = vec4(0.0, 0.0, 1.0, 1.0);
varying vec3 tone;
void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = fract(sin(dot(o.xz, vec2(12.98, 78.23))) * 43758.5);
	float q = fract(h * 57.3);
	tone = mix(mix(vec3(0.070, 0.036, 0.016), vec3(0.155, 0.070, 0.018), smoothstep(0.2, 0.6, h)), vec3(0.22, 0.145, 0.035), step(0.82, h)) * (0.6 + 0.7 * q) * COLOR.r;
	tone *= textureLod(gao, (o.xz - gao_r.xy) / gao_r.zw, 0.0).r;
}
void fragment() {
	vec3 a = tone * (0.6 + 0.8 * texture(grime_tex, UV * 3.0).g);
	ALBEDO = a;
	ROUGHNESS = 0.55;
	SPECULAR = 0.4;
	EMISSION = a * amb_sky * 0.8;
}
