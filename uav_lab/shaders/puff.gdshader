shader_type spatial;
// Клуб дыма или огня: форма из атласа, цвет огня по температуре (чёрное тело), дым освещён сверху
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D atlas : filter_linear_mipmap;
uniform vec4 smoke : source_color = vec4(0.16, 0.14, 0.13, 1.0);
uniform vec3 sun = vec3(1.0);
uniform vec3 amb = vec3(0.4);
uniform float heat = 1.0;
uniform float cool = 2.2;
uniform float dens = 1.0;
uniform float fade_in = 0.05;
varying float life;
varying float rnd;
varying flat vec2 cell;
varying float rot;
void vertex() {
	life = INSTANCE_CUSTOM.y;
	rnd = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	float id = floor(rnd * 16.0);
	cell = vec2(mod(id, 4.0), floor(id / 4.0));
	rot = INSTANCE_CUSTOM.x;
	float sc = length(MODEL_MATRIX[0].xyz);
	float c = cos(rot), s = sin(rot);
	VERTEX.xy = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy * sc;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
vec3 fire(float t) { // t 0..1 -> 900..3000 К
	return vec3(smoothstep(0.05, 0.42, t), (0.22 * smoothstep(0.05, 0.4, t) + 0.68 * smoothstep(0.3, 1.0, t)), pow(smoothstep(0.5, 1.15, t), 2.2) * 0.7) * (0.12 + 6.5 * t * t);
}
void fragment() {
	vec3 a = texture(atlas, (cell + clamp(UV, 0.01, 0.99)) * 0.25).rgb;
	float er = life * 0.42;
	float al = smoothstep(er, er + 0.62, a.r) * mix(1.0, 0.6, life) * dens * smoothstep(0.0, fade_in, life) * (1.0 - smoothstep(0.65, 1.0, life));
	float h = heat * (a.b * 1.25 + 0.35) * exp(-life * cool * 2.4) * COLOR.r;
	vec3 lit = smoke.rgb * (amb + sun * a.g * a.g * 1.35) * mix(0.75, 1.25, rnd);
	ALBEDO = lit + fire(clamp(h, 0.0, 1.3));
	ALPHA = clamp(al * COLOR.a, 0.0, 1.0);
}
