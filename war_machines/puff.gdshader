shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Дым, пыль, огонь и брызги: мягкие клубы, повёрнутые к камере.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float light = 1.0;
varying vec4 col;
varying float seed;
void vertex() {
	col = COLOR;
	seed = INSTANCE_CUSTOM.x;
	float s = INSTANCE_CUSTOM.y;
	float a = seed * 6.28;
	vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * s;
	vec3 c = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = c + vec3(q, 0.0);
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float n = texture(noise, UV * 0.35 + seed * 7.0).r;
	float a = smoothstep(1.0, 0.15, r + (n - 0.5) * 0.9);
	ALBEDO = col.rgb * (0.75 + 0.5 * n) * (max(col.r, max(col.g, col.b)) > 1.2 ? 1.0 : light);
	ALPHA = a * col.a;
}
