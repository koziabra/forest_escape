shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_opaque;
#include "car_common.gdshaderinc"

void vertex() {
	rp = VERTEX;
	info = vec4(UV, UV2);
	float a, b;
	deform(VERTEX, NORMAL, CUSTOM0.xyz, CUSTOM1.xyz, a, b);
	strain = a;
	dented = b;
}

// Трещины: границы ячеек Вороного вокруг точек удара.
float cracks(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	float a = 8.0, b = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		vec3 h = vec3(i + g, 3.0);
		vec2 o = vec2(hash3(h), hash3(h + 7.0));
		float d = length(g + o - f);
		if (d < a) { b = a; a = d; } else if (d < b) b = d;
	}
	return b - a;
}

void fragment() {
	float edge;
	int id = pane(rp, info, edge);
	if (id < 0 || edge <= 0.0) discard;
	float st = pane_state(id);
	vec2 q = (id < 2) ? vec2(rp.x, rp.z) : vec2(rp.z, rp.y);
	if (st > 1.5) {
		// остались осколки по краям рамки
		if (edge > 0.02 + 0.05 * noise3(vec3(q * 22.0, 1.0))) discard;
	}
	ALBEDO = vec3(0.02, 0.03, 0.035);
	ROUGHNESS = 0.04;
	METALLIC = 0.0;
	SPECULAR = 0.9;
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	ALPHA = 0.42 + 0.4 * fres;
	if (st > 0.5) {
		float c = 1.0 - smoothstep(0.0, 0.09, cracks(q * 11.0));
		c = max(c, 0.8 * (1.0 - smoothstep(0.0, 0.1, cracks(q * 27.0))));
		ALBEDO = mix(ALBEDO, vec3(0.75, 0.82, 0.85), c * 0.8 + 0.10);
		ALPHA = max(ALPHA, c * 0.85);
		ROUGHNESS = 0.4;
	}
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
