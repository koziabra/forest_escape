shader_type spatial;
// Краска техники: рисунок в координатах машины, грязь снизу, потёртости, мелкий рельеф.
uniform vec4 c1 : source_color;
uniform vec4 c2 : source_color;
uniform int pattern = 1;
uniform float gloss = 0.25;
uniform float metal = 0.15;
uniform float dirt = 0.35;
uniform vec3 cell;
uniform float seam = 0.0;   // 1 — сварные швы, 2 — листы на заклёпках
uniform float burn = 0.0;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D nrm : repeat_enable, filter_linear_mipmap, hint_normal;
varying vec3 p;
varying vec3 n;

void vertex() {
	p = VERTEX + cell;
	n = NORMAL;
}

vec2 plane(vec3 q, vec3 a) {
	return a.y > a.x && a.y > a.z ? q.xz : (a.x > a.z ? q.zy : q.xy);
}

void fragment() {
	vec3 a = abs(n);
	vec2 uv = plane(p, a);
	float big = texture(noise, uv * 0.13 + 0.3).r;
	float fine = texture(noise, uv * 0.9).r;
	vec3 col = c1.rgb;
	if (pattern == 1) {
		col = mix(col, c2.rgb, smoothstep(0.51, 0.53, big + (fine - 0.5) * 0.08));
		col = mix(col, c2.rgb * 0.45, smoothstep(0.60, 0.62, texture(noise, uv * 0.17 + 0.71).r));
	} else if (pattern == 2) {
		col = mix(col, c2.rgb, step(0.5, fract(p.z * 0.5 + p.y * 0.25 + 0.25)));
	} else if (pattern == 3) {
		vec2 g = floor(uv * 8.0) / 8.0;
		float k = textureLod(noise, g * 0.21, 0.0).r;
		col = mix(col, c2.rgb, step(0.52, k));
		col = mix(col, mix(c1.rgb, c2.rgb, 0.5) * 1.25, step(0.62, textureLod(noise, g * 0.27 + 0.4, 0.0).r));
	}
	float groove = 0.0;
	if (seam > 0.5) {
		vec2 e = min(UV, 1.0 - UV);
		float m = min(e.x, e.y);
		groove = smoothstep(0.016, 0.006, m);
		if (seam > 1.5) {
			vec2 q = vec2(fract((e.x < e.y ? UV.y : UV.x) * 14.0) - 0.5, (m - 0.045) * 14.0);
			groove = max(groove, 0.7 * smoothstep(0.22, 0.12, length(q)));
		}
	}
	col *= 1.0 - 0.45 * groove;
	float d = clamp(dirt * (1.3 - p.y * 0.55) * smoothstep(0.25, 0.75, fine * 0.6 + big * 0.5), 0.0, 0.85);
	col = mix(col * (0.86 + 0.28 * fine), vec3(0.17, 0.13, 0.085), d);
	float wear = smoothstep(0.72, 0.8, fine) * dirt;
	ALBEDO = mix(col, vec3(0.35), wear * 0.5);
	METALLIC = mix(metal, 0.8, wear * 0.6) * (1.0 - d);
	ROUGHNESS = clamp(mix(0.85 - gloss * 0.7, 0.95, d) + (fine - 0.5) * 0.15, 0.05, 1.0);
	float so = clamp(burn * (0.75 + fine * 0.6), 0.0, 1.0);
	ALBEDO = mix(ALBEDO, vec3(0.018, 0.016, 0.015), so * 0.93);
	METALLIC *= 1.0 - so;
	ROUGHNESS = mix(ROUGHNESS, 0.95, so);
	vec3 bump = texture(nrm, uv * 0.8).rgb - vec3(0.5, 0.5, 1.0);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump.x, bump.y, bump.x - bump.y, 0.0)).xyz * 0.12);
}
