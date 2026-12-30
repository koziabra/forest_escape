shader_type spatial;
// Дальние хребты: снег, скалы на крутизне, лес в долине.
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float valley_y = -700.0;
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
}

void fragment() {
	vec2 a = texture(detail_normal, wpos.xz * 0.0011).xy * 2.0 - 1.0;
	vec2 b = texture(detail_normal, wpos.xz * 0.0052).xy * 2.0 - 1.0;
	vec3 base = normalize(wnrm);
	vec3 n = normalize(base + vec3(a.x + b.x * 0.6, 0.0, a.y + b.y * 0.6) * 0.75);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float n1 = texture(detail_noise, wpos.xz * 0.003).r;
	float n2 = texture(detail_noise, wpos.xz * 0.017 + wpos.y * 0.004).r;
	float h = wpos.y - valley_y;
	vec3 snow = vec3(0.88, 0.91, 0.95);
	vec3 rock = mix(vec3(0.13, 0.13, 0.14), vec3(0.30, 0.28, 0.27), n2);
	float r = smoothstep(0.22, 0.36, 1.0 - n.y + (n2 - 0.5) * 0.25);
	vec3 col = mix(snow, rock, r);
	float forest = smoothstep(780.0, 380.0, h + (n1 - 0.5) * 420.0) * smoothstep(0.28, 0.62, n1 * 0.55 + n2 * 0.5 + 0.02);
	forest *= smoothstep(0.5, 0.35, 1.0 - base.y);
	col = mix(col, mix(vec3(0.045, 0.075, 0.065), vec3(0.20, 0.25, 0.26), n2 * 0.7), forest * 0.9);
	ALBEDO = col;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}
