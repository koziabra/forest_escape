shader_type spatial;
// Снег склона. COLOR: r — укатанность (ратрак), g — лёд, b — густота леса.
// UV: x — расстояние от оси трассы (м), y — путь вниз по склону (м).
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_noise : filter_linear_mipmap, repeat_enable;
uniform float sparkle_strength = 1.0;
uniform vec3 sun_dir = vec3(0.4, 0.5, 0.3);
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
}

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	float groom = COLOR.r;
	float ice = COLOR.g;
	float dist = length(VERTEX);
	vec3 n = normalize(wnrm);

	// Мелкий рельеф: наст, заструги, комки
	vec2 a = texture(detail_normal, wpos.xz * 0.045).xy * 2.0 - 1.0;
	vec2 b = texture(detail_normal, wpos.xz * 0.31 + 0.37).xy * 2.0 - 1.0;
	vec2 c = texture(detail_normal, wpos.xz * 1.7).xy * 2.0 - 1.0;
	float powder = 1.0 - groom;
	vec2 bump = a * mix(0.10, 0.42, powder) + b * mix(0.07, 0.26, powder) + c * mix(0.10, 0.16, powder) * (1.0 - smoothstep(12.0, 45.0, dist));

	// «Вельвет» — рубчик от ратрака вдоль склона, плюс швы между проходами машины
	float px = max(fwidth(UV.x), 1e-5);
	float worn = texture(detail_noise, wpos.xz * 0.02).r;
	float cord_vis = groom * (1.0 - ice) * (1.0 - smoothstep(0.012, 0.045, px)) * smoothstep(0.25, 0.6, worn);
	bump.x += cos(UV.x * 6.28318 / 0.10) * 0.38 * cord_vis;
	float lane = fract(UV.x / 5.2);
	float seam = smoothstep(0.03, 0.0, abs(lane - 0.5)) * groom * (1.0 - smoothstep(0.05, 0.25, px));
	bump.x += sign(lane - 0.5) * seam * 0.4;

	bump *= 1.0 - 0.8 * ice;
	n = normalize(n + vec3(bump.x, 0.0, bump.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float large = texture(detail_noise, wpos.xz * 0.004).r;
	float fine = texture(detail_noise, wpos.xz * 0.11).r;
	vec3 col = mix(vec3(0.80, 0.85, 0.92), vec3(0.90, 0.92, 0.95), large * 0.6 + fine * 0.4);
	col = mix(col, vec3(0.86, 0.89, 0.93), groom * 0.5);
	col = mix(col, vec3(0.52, 0.67, 0.79), ice * 0.75);
	// Хвоя и тень под лесом (дальше границы теней)
	col *= 1.0 - COLOR.b * 0.34 * smoothstep(120.0, 330.0, dist);

	// Скалы на крутых местах
	float steep = 1.0 - normalize(wnrm).y;
	float rock = smoothstep(0.30, 0.38, steep + (fine - 0.5) * 0.22) * powder;
	col = mix(col, vec3(0.20, 0.19, 0.18) * (0.6 + fine), rock);

	ALBEDO = col;
	ROUGHNESS = mix(mix(0.82, 0.16, ice), 0.9, rock);
	SPECULAR = mix(0.35, 0.6, ice);

	// Искры кристаллов: видны под определённым углом
	if (dist < 28.0) {
		vec3 cell = floor(wpos * 55.0);
		float h = hash(cell);
		float h2 = hash(cell.zxy + 17.0);
		float h3 = hash(cell.yzx + 91.0);
		vec3 facet = normalize(vec3(h - 0.5, 0.35 + h3 * 0.5, h2 - 0.5));
		vec3 v = normalize((INV_VIEW_MATRIX * vec4(normalize(VIEW), 0.0)).xyz);
		vec3 hv = normalize(v + sun_dir);
		float s = pow(max(dot(facet, hv), 0.0), 220.0) * step(0.80, h2);
		EMISSION = vec3(1.0, 0.97, 0.9) * s * 2.2 * sparkle_strength * (1.0 - rock) * (1.0 - smoothstep(8.0, 28.0, dist));
	}
}

void light() {
	// Мягкое рассеяние света в толще снега
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.22) / 1.22, 0.0, 1.0);
	vec3 scatter = mix(vec3(0.72, 0.86, 1.0), vec3(1.0), smoothstep(-0.05, 0.45, nl));
	DIFFUSE_LIGHT += wrap * scatter * ATTENUATION * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float r = ROUGHNESS * ROUGHNESS;
	float r2 = r * r;
	float nh = max(dot(NORMAL, h), 0.0);
	float dd = nh * nh * (r2 - 1.0) + 1.0;
	SPECULAR_LIGHT += min(r2 / (PI * dd * dd) * 0.045, 3.0) * max(nl, 0.0) * ATTENUATION * LIGHT_COLOR;
}
