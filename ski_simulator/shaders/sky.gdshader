shader_type sky;
uniform vec3 zenith : source_color = vec3(0.10, 0.26, 0.58);
uniform vec3 horizon : source_color = vec3(0.62, 0.76, 0.90);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.93, 0.82);
uniform float cloud_cover = 0.45;
uniform float energy = 1.0;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

float dens(vec2 p) {
	float n = texture(noise, p * 0.11 + TIME * 0.0004).r * 0.60 + texture(noise, p * 0.37).r * 0.28 + texture(noise, p * 1.3).r * 0.12;
	return smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.30, n);
}

void sky() {
	vec3 d = EYEDIR;
	float y = max(d.y, 0.0);
	vec3 col = mix(horizon, zenith, pow(1.0 - exp(-y * 3.2), 1.15));
	float mu = max(dot(d, LIGHT0_DIRECTION), 0.0);
	col += sun_tint * (pow(mu, 7.0) * 0.13 + pow(mu, 90.0) * 0.35) * LIGHT0_ENERGY * 0.6;
	if (d.y > 0.015) {
		vec2 p = d.xz / (d.y + 0.12);
		float c = dens(p);
		vec2 to_sun = LIGHT0_DIRECTION.xz * 0.10;
		float shade = clamp(1.0 - dens(p + to_sun) * 0.5, 0.0, 1.0);
		vec3 cc = mix(horizon * 0.80, vec3(1.0) * mix(sun_tint, vec3(1.0), 0.4), shade);
		cc += sun_tint * pow(mu, 12.0) * 0.5;
		col = mix(col, cc, c * smoothstep(0.015, 0.16, d.y) * 0.88);
		col += sun_tint * smoothstep(0.99985, 0.99995, dot(d, LIGHT0_DIRECTION)) * 12.0 * (1.0 - c) * LIGHT0_ENERGY;
	}
	COLOR = col * energy;
}
