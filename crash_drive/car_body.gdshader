shader_type spatial;
render_mode cull_disabled;
#include "car_common.gdshaderinc"

uniform vec3 paint : source_color = vec3(0.8, 0.1, 0.1);
uniform vec4 axle;        // передняя, задняя ось (t), радиус колеса, накладки арок
uniform vec4 belt_y;      // высота капота спереди, багажника сзади, лючок капота до, кузов пикапа
uniform float brake_on = 0.0;
uniform float reverse_on = 0.0;
uniform vec2 lamps_ok = vec2(1.0);

void vertex() {
	rp = VERTEX;
	info = vec4(UV, UV2);
	float a, b;
	deform(VERTEX, NORMAL, CUSTOM0.xyz, CUSTOM1.xyz, a, b);
	strain = a;
	dented = b;
}

float box2(vec2 p, vec2 c, vec2 h, float r) {
	vec2 q = abs(p - c) - h + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
float line(float d, float w) {
	float a = fwidth(d) + 0.0005;
	return 1.0 - smoothstep(w, w + a, abs(d));
}

void fragment() {
	float L = car_dim.x;
	float hw = car_dim.y * 0.5;
	float t = rp.z + L * 0.5;
	float tr = L - t;
	float k = info.x;
	vec3 col = paint;
	float metal = 0.35, rough = 0.22;
	vec3 emi = vec3(0.0);
	bool plastic = false;
	float gap = 0.0;
	float ax = abs(rp.x);

	if (k > 5.5) {                       // салон, мотор, зеркала
		col = COLOR.rgb;
		metal = 0.0;
		rough = 0.75;
	} else {
		float edge;
		int id = pane(rp, info, edge);
		if (id >= 0 && edge > 0.0) discard;
		if (id >= 0 && edge > -0.018) { col = vec3(0.015); plastic = true; }

		bool side = k < 0.5;
		bool front = k > 2.5 && k < 3.5;
		bool rear = k > 3.5 && k < 4.5;
		// колёсные арки
		if (side) {
			float ra = axle.z * 1.17;
			float d1 = length(vec2(t - axle.x, rp.y - axle.z));
			float d2 = length(vec2(t - axle.y, rp.y - axle.z));
			float d = min(d1, d2) - ra;
			if (d < 0.0) discard;
			if (d < axle.w) { col = vec3(0.03); plastic = true; }
			// порог
			if (rp.y < car_dim.w + 0.10 + axle.w * 0.8) { col = vec3(0.03); plastic = true; }
			// подштамповка
			gap = max(gap, 0.35 * line(rp.y - mix(belt_y.x, belt_y.y, t / L) * 0.80, 0.004));
		}
		// двери
		if (side || (k > 0.5 && k < 1.5)) {
			float y0 = car_dim.w + 0.14;
			float s = side ? line(rp.y - y0, 0.004) * step(doors_t.x, t) * step(t, doors_t.z) : 0.0;
			float vis = side ? step(y0, rp.y) : 1.0;
			s = max(s, vis * line(t - doors_t.x, 0.004));
			s = max(s, vis * line(t - doors_t.y, 0.004));
			s = max(s, vis * line(t - doors_t.z, 0.004));
			gap = max(gap, s);
			if (side) {
				float hy = rp.y - (mix(belt_y.x, belt_y.y, 0.55) + 0.02) * 0.93;
				float h = min(box2(vec2(t, hy), vec2(doors_t.y - 0.16, 0.0), vec2(0.085, 0.014), 0.012),
					doors_t.w > 0.5 || doors_t.z - doors_t.y < 0.2 ? 1.0 : box2(vec2(t, hy), vec2(doors_t.z - 0.16, 0.0), vec2(0.085, 0.014), 0.012));
				if (h < 0.0) { col = vec3(0.5); metal = 0.9; rough = 0.25; }
				else if (h < 0.012) col *= 0.35;
			}
		}
		if (k > 1.5 && k < 2.5) {
			if (t < glass_t.x) {         // капот
				gap = max(gap, line(ax - hw * 0.80, 0.004) * step(0.14, t));
				gap = max(gap, line(t - 0.14, 0.004) * step(ax, hw * 0.80));
				gap = max(gap, 0.25 * line(ax - hw * (0.42 + 0.12 * t), 0.006));
				if (t > glass_t.x - 0.10 + 0.05 * ax) { col = vec3(0.02); plastic = true; }
			} else if (t > glass_t.w && belt_y.w < 0.5) {
				gap = max(gap, line(ax - hw * 0.80, 0.004));
			} else if (belt_y.w > 0.5 && t > glass_t.w && ax < hw * 0.86) {
				col = vec3(0.045); plastic = true;
				gap = max(gap, 0.5 * line(mod(ax, 0.16) - 0.08, 0.01));
			}
		}
		// фары, решётка, номера
		float bf = belt_y.x;
		float br = belt_y.y;
		float hl = 1.0;
		if (front || (side && t < 0.6)) {
			float u = front ? ax : hw * 0.88 + t * 0.9;
			float yy = rp.y - (u - hw) * 0.10;
			hl = box2(vec2(u, yy), vec2(hw * 0.90, bf * 0.83), vec2(hw * 0.31, bf * 0.088), 0.03);
			if (hl < 0.0) {
				float bulb = min(length(vec2(u - hw * 0.72, yy - bf * 0.83)), length(vec2(u - hw * 0.92, yy - bf * 0.83)));
				col = mix(vec3(0.75, 0.78, 0.8), vec3(0.10), smoothstep(0.045, 0.06, bulb) * 0.8);
				metal = 0.6; rough = 0.08;
				emi = vec3(1.0, 0.96, 0.85) * (1.0 - smoothstep(0.03, 0.055, bulb)) * 2.2 * lamps_ok.x;
				emi += vec3(0.9, 0.95, 1.0) * line(hl + 0.012, 0.005) * lamps_ok.x;
			} else if (hl < 0.010) { col = vec3(0.01); plastic = true; }
		}
		if (front) {
			float g = box2(vec2(ax, rp.y), vec2(0.0, bf * 0.80), vec2(hw * 0.50, bf * 0.10), 0.03);
			float g2 = box2(vec2(ax, rp.y), vec2(0.0, bf * 0.47), vec2(hw * 0.66, bf * 0.105), 0.04);
			if (min(g, g2) < 0.0) {
				float bars = step(0.35, fract(rp.y * 34.0));
				col = vec3(0.012) + bars * 0.03;
				plastic = true;
				if (g < 0.0 && g > -0.010) { col = vec3(0.7); metal = 1.0; plastic = false; }
			}
			float pl = box2(vec2(rp.x, rp.y), vec2(0.0, bf * 0.63), vec2(0.26, 0.055), 0.01);
			if (pl < 0.0) { col = pl > -0.006 ? vec3(0.02) : vec3(0.85); plastic = true; if (pl < -0.02 && box2(vec2(mod(rp.x + 0.2, 0.066) - 0.033, rp.y - bf * 0.63), vec2(0.0), vec2(0.019, 0.026), 0.005) < 0.0) col = vec3(0.03); }
			gap = max(gap, line(rp.y - bf * 0.70, 0.004) * step(0.27, ax));
		}
		if (rear || (side && tr < 0.5)) {
			float u = rear ? ax : hw * 0.90 + tr * 0.9;
			float tl = box2(vec2(u, rp.y), vec2(hw * 0.90, br * 0.80), vec2(hw * 0.27, br * 0.085), 0.025);
			if (tl < 0.0) {
				float stripe = 0.6 + 0.4 * step(0.4, fract(rp.y * 30.0));
				col = vec3(0.32, 0.004, 0.006) * stripe;
				rough = 0.1;
				emi = vec3(1.0, 0.03, 0.02) * (0.12 + 2.2 * brake_on) * stripe * lamps_ok.y;
				if (u < hw * 0.74) { col = vec3(0.6); emi = vec3(1.0) * reverse_on * 1.5 * lamps_ok.y; }
			} else if (tl < 0.008) { col = vec3(0.01); plastic = true; }
		}
		if (rear) {
			float pl = box2(vec2(rp.x, rp.y), vec2(0.0, br * 0.66), vec2(0.26, 0.055), 0.01);
			if (pl < 0.0) { col = pl > -0.006 ? vec3(0.02) : vec3(0.85); plastic = true; }
			gap = max(gap, line(rp.y - br * 0.56, 0.004));
			gap = max(gap, line(ax - hw * 0.60, 0.004) * step(br * 0.56, rp.y));
			if (rp.y < car_dim.w + 0.16) { col = vec3(0.025); plastic = true; }
			if (length(vec2(ax - hw * 0.6, rp.y - car_dim.w - 0.09)) < 0.04) { col = vec3(0.4); metal = 1.0; plastic = false; }
		}
		if (k > 4.5) { col = vec3(0.03); plastic = true; }
	}
	if (plastic) { metal = 0.0; rough = 0.7; }
	col *= 1.0 - gap * 0.85;

	// повреждения краски: царапины до металла в местах ударов и на складках
	float dmg = clamp(dented * 0.8 + strain * 1.1, 0.0, 1.6);
	float sc = noise3(rp * vec3(30.0, 60.0, 16.0)) * 0.6 + noise3(rp * 90.0) * 0.4;
	float bare = smoothstep(0.0, 0.10, dmg * 0.62 - sc);
	if (k < 5.5 && !plastic) {
		col = mix(col, vec3(0.33, 0.32, 0.31) * (0.5 + 0.7 * sc), bare);
		rough = mix(rough + dmg * 0.18, 0.55, bare);
		metal = mix(metal, 0.7, bare);
	}
	if (length(emi) > 0.0) emi *= 1.0 - smoothstep(0.3, 0.6, dmg);
	// разрывы сильно растянутого металла
	if (strain > 1.25 && noise3(rp * 11.0) < (strain - 1.25) * 0.5) discard;
	// грани складок
	if (dmg > 0.02) {
		vec3 fnm = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
		if (dot(fnm, NORMAL) < 0.0) fnm = -fnm;
		NORMAL = normalize(mix(NORMAL, fnm, clamp(dmg * 1.1, 0.0, 0.8)));
	}
	if (!FRONT_FACING && k < 5.5) { col = vec3(0.025); metal = 0.0; rough = 0.95; emi = vec3(0.0); }
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = 0.55;
	EMISSION = emi;
	AO = clamp(0.35 + rp.y * 0.9, 0.0, 1.0);
}
