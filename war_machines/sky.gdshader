shader_type sky;
uniform vec3 top : source_color;
uniform vec3 hor : source_color;
uniform vec3 sun_col : source_color;
uniform float clouds = 0.5;
uniform float stars = 0.0;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;

void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec3 c = mix(hor, top, pow(y, 0.45));
	float s = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	c += sun_col * (pow(s, 1400.0) * 14.0 + pow(s, 60.0) * 0.22 + pow(s, 6.0) * 0.12);
	if (EYEDIR.y > 0.015) {
		vec2 u = EYEDIR.xz / (EYEDIR.y + 0.12);
		float n = textureLod(noise, u * 0.055, 0.0).r * 0.62 + textureLod(noise, u * 0.17 + 0.3, 0.0).r * 0.28 + textureLod(noise, u * 0.6, 0.0).r * 0.12;
		float lit = textureLod(noise, u * 0.055 + LIGHT0_DIRECTION.xz * 0.012, 0.0).r * 0.62 + 0.2;
		float d = smoothstep(0.68 - clouds * 0.36, 0.92 - clouds * 0.36, n);
		vec3 cc = mix(hor * 1.08 + sun_col * 0.18, hor * 0.55, clamp((n + lit) * 1.1 - 0.75, 0.0, 1.0));
		c = mix(c, cc, d * smoothstep(0.015, 0.16, EYEDIR.y) * 0.93);
		vec2 g = floor(EYEDIR.xz / (EYEDIR.y + 1.0) * 220.0);
		c += stars * step(0.9965, fract(sin(dot(g, vec2(12.9, 78.2))) * 43758.5)) * (1.0 - d);
	}
	COLOR = c;
}
