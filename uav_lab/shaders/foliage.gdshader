shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform float sway = 0.03;
global uniform vec3 wind_v;
varying float r;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	r = fract(sin(dot(o.xz, vec2(12.98, 78.23))) * 43758.5);
	float t = TIME * (1.1 + r * 0.5) + o.x * 0.05;
	float h = VERTEX.y;
	vec2 w = wind_v.xz * (0.6 + 0.4 * sin(t * 1.7) + 0.25 * sin(t * 4.3 + h));
	vec3 lw = (inverse(MODEL_MATRIX) * vec4(w.x, 0.0, w.y, 0.0)).xyz;
	VERTEX.xz += lw.xz * sway * h * 0.09 * COLOR.r;
	VERTEX.y += sin(t * 5.0 + VERTEX.x * 3.0) * 0.012 * length(wind_v) * COLOR.g * 0.4;
}
void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * tint * mix(0.75, 1.3, r) * COLOR.b;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.9;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.25));
	BACKLIGHT = c.rgb * 0.35;
}
