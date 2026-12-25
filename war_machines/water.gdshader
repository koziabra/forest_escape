shader_type spatial;
render_mode cull_disabled;
// Море: те же волны, что и в физике (world.gd wave), рябь, пена и прибой.
uniform float t;
uniform float amp = 1.0;
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform sampler2D nrm : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 shallow : source_color = vec3(0.1, 0.42, 0.42);
uniform vec3 deep : source_color = vec3(0.015, 0.085, 0.14);
varying vec3 wp;
varying float crest;

vec3 wave(vec2 p, vec2 k, float w, float a) {
	float f = dot(k, p) + w * t;
	return vec3(k * a * cos(f), a * sin(f));
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float fade = amp * (1.0 - smoothstep(500.0, 1500.0, length(VERTEX.xz)));
	vec3 s = wave(wp.xz, vec2(0.11, 0.05), 1.09, 0.28) + wave(wp.xz, vec2(-0.06, 0.17), 1.33, 0.18)
		+ wave(wp.xz, vec2(0.27, -0.14), 1.73, 0.08) + wave(wp.xz, vec2(0.02, 0.046), 0.7, 0.3);
	VERTEX.y += s.z * fade;
	crest = s.z * fade;
	NORMAL = normalize(vec3(-s.x * fade, 1.0, -s.y * fade));
}

void fragment() {
	float depth = -texture(hmap, wp.xz / 4096.0 + 0.5).r;
	depth = abs(wp.x) > 2040.0 || abs(wp.z) > 2040.0 ? 28.0 : depth;
	float dist = length(VERTEX);
	float nk = 1.0 / (1.0 + dist * 0.004);
	vec2 a = texture(nrm, wp.xz * 0.07 + t * vec2(0.012, 0.02)).rg + texture(nrm, wp.xz * 0.19 - t * vec2(0.03, 0.017)).rg - 1.0;
	vec2 c = texture(nrm, wp.xz * 0.011 + t * 0.003).rg - 0.5;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(a.x * 0.35 * nk + c.x * 0.25, 0.0, a.y * 0.35 * nk + c.y * 0.25, 0.0)).xyz);
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 col = mix(shallow, deep, smoothstep(0.0, 9.0, depth + crest));
	float n = texture(noise, wp.xz * 0.12 + t * 0.02).r;
	float surf = smoothstep(1.6, 0.0, depth + sin(t * 0.8 + n * 6.0) * 0.5) * smoothstep(0.42, 0.6, n);
	float cap = smoothstep(0.42, 0.7, crest) * smoothstep(0.52, 0.66, texture(noise, wp.xz * 0.3 - t * 0.03).r) * nk;
	float foam = clamp(surf + cap, 0.0, 1.0);
	ALBEDO = mix(col, vec3(0.85), foam);
	ROUGHNESS = mix(0.06 + 0.12 * (1.0 - nk), 0.8, foam);
	SPECULAR = 0.6;
	METALLIC = 0.0;
	ALPHA = clamp(mix(0.45, 0.97, smoothstep(0.0, 5.0, depth)) + fr + foam, 0.0, 1.0);
}
