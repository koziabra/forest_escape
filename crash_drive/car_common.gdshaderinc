// Общая часть шейдеров кузова: деформация по решётке узлов + вмятины.
uniform vec3 disp[108];
uniform vec4 dents[32];
uniform vec3 dent_dir[32];
uniform int dent_count = 0;
uniform vec4 car_dim;     // длина, ширина, высота, просвет
uniform vec4 glass_t;
uniform vec4 doors_t;     // x,y,z — стойки, w — 1 если глухой фургон
uniform vec4 glass_ok_a = vec4(0.0); // лобовое, заднее, левые
uniform vec4 glass_ok_b = vec4(0.0); // правые

varying vec3 rp;          // точка в целой машине
varying float strain;
varying float dented;
varying vec4 info;        // вид поверхности, s, края стекла

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void deform(inout vec3 v, inout vec3 n, vec3 q, vec3 inv_cell, out float strain_o, out float dent_o) {
	ivec3 b = ivec3(clamp(floor(q), vec3(0.0), vec3(2.0, 1.0, 7.0)));
	vec3 f = clamp(q - vec3(b), 0.0, 1.0);
	int o = (b.z * 3 + b.y) * 4 + b.x;
	vec3 a0 = mix(disp[o], disp[o + 1], f.x);
	vec3 a1 = mix(disp[o + 4], disp[o + 5], f.x);
	vec3 a2 = mix(disp[o + 12], disp[o + 13], f.x);
	vec3 a3 = mix(disp[o + 16], disp[o + 17], f.x);
	vec3 y0 = mix(a0, a1, f.y);
	vec3 y1 = mix(a2, a3, f.y);
	vec3 d = mix(y0, y1, f.z);
	// градиент деформации -> поворот нормали и величина смятия
	vec3 dx = mix(mix(disp[o + 1] - disp[o], disp[o + 5] - disp[o + 4], f.y), mix(disp[o + 13] - disp[o + 12], disp[o + 17] - disp[o + 16], f.y), f.z) * inv_cell.x;
	vec3 dy = mix(a1 - a0, a3 - a2, f.z) * inv_cell.y;
	vec3 dz = (y1 - y0) * inv_cell.z;
	mat3 F = mat3(vec3(1, 0, 0) + dx, vec3(0, 1, 0) + dy, vec3(0, 0, 1) + dz);
	n = normalize(mat3(cross(F[1], F[2]), cross(F[2], F[0]), cross(F[0], F[1])) * n + n * 0.001);
	strain_o = max(0.0, length(dx) + length(dy) + length(dz) - 0.03);
	vec3 r0 = v;
	v += d;
	// мятый металл идёт складками
	float fold = noise3(r0 * vec3(7.0, 9.0, 11.0)) - 0.5 + 0.5 * (noise3(r0 * 23.0) - 0.5);
	v += n * fold * min(strain_o, 1.0) * 0.11;
	dent_o = 0.0;
	for (int i = 0; i < dent_count; i++) {
		vec3 e = r0 - dents[i].xyz;
		float g = exp(-dot(e, e) / (dents[i].w * dents[i].w * 0.5));
		float rag = 0.65 + 0.7 * noise3(r0 * 14.0 + float(i));
		v += dent_dir[i] * g * rag;
		dent_o += g * length(dent_dir[i]) * 14.0;
	}
}

// Номер стекла: -1 нет, 0 лобовое, 1 заднее, 2/3 левые, 4/5 правые. edge — расстояние до края.
int pane(vec3 p, vec4 inf, out float edge) {
	float t = p.z + car_dim.x * 0.5;
	edge = -1.0;
	if (inf.x > 0.5 && inf.x < 1.5) {
		float v = min(inf.z - 0.035, inf.w - 0.055);
		if (t < doors_t.y) {
			edge = min(v, doors_t.y - 0.035 - t);
			return p.x < 0.0 ? 2 : 4;
		}
		if (doors_t.w > 0.5) return -1;
		if (t < doors_t.z) edge = min(v, min(t - doors_t.y - 0.035, doors_t.z - 0.03 - t));
		else edge = min(v, min(t - doors_t.z - 0.05, glass_t.w - 0.16 - t));
		return p.x < 0.0 ? 3 : 5;
	}
	if (inf.x > 1.5 && inf.x < 2.5) {
		float side = inf.z - 0.075;
		if (t < glass_t.y) {
			edge = min(side, min(t - glass_t.x - 0.05, glass_t.y - 0.03 - t));
			return 0;
		}
		if (t > glass_t.z && doors_t.w < 0.5) {
			edge = min(side, min(t - glass_t.z - 0.06, glass_t.w - 0.07 - t));
			return 1;
		}
	}
	return -1;
}
float pane_state(int id) {
	if (id < 4) return glass_ok_a[id];
	return glass_ok_b[id - 4];
}
