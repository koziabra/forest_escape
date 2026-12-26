shader_type spatial;
// стекло, кружево — полупрозрачное
render_mode ambient_light_disabled, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
#include "res://shaders/vol.gdshaderinc"
global uniform float wind_t;
uniform sampler2D alb : source_color, filter_linear_mipmap, repeat_enable;
uniform float rough = 0.12;
uniform float sway = 0.0;
uniform float mul = 1.0;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += NORMAL * sin(wind_t * 0.9 + wp.x * 3.0 + wp.z * 3.0) * sway * COLOR.a;
}
void fragment() {
	vec4 t = texture(alb, UV);
	ALBEDO = t.rgb * COLOR.rgb * mul;
	ALPHA = t.a;
	ROUGHNESS = rough;
	SPECULAR = rough < 0.5 ? 0.6 : 0.1;
	EMISSION = ALBEDO * baked_light(wp, vec3(0.0));
}
