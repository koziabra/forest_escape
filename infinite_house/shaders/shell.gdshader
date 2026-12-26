shader_type spatial;
// Стены, пол, потолок: текстура в метрах + мягкое затемнение у углов
uniform sampler2D albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float tile = 0.5;
uniform float rough = 0.8;
varying vec4 m;
void vertex() {
	m = CUSTOM0;
	UV = m.xy * tile;
}
void fragment() {
	vec2 d = min(m.xy, m.zw - m.xy);
	vec2 a = mix(vec2(0.42), vec2(1.0), smoothstep(vec2(-0.05), vec2(0.8), d));
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = texture(albedo, UV).rgb * tint * a.x * a.y;
	NORMAL_MAP = texture(nrm, UV).rgb;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
}
