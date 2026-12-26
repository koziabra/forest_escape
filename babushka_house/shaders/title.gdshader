shader_type canvas_item;
// Название игры: краска облезла, буквы изредка вздрагивают
uniform sampler2D n : repeat_enable, filter_linear_mipmap;
uniform float wear = 0.29;
varying vec2 pp;

void vertex() {
	float s = floor(TIME * 11.0);
	float r = fract(sin(s * 12.9898) * 43758.5453);
	float r2 = fract(sin(floor(TIME * 0.37) * 78.233) * 43758.5453);
	pp = VERTEX;
	VERTEX.x += step(0.93, r) * step(0.45, r2) * (r - 0.965) * 90.0;
}
void fragment() {
	float a = texture(n, pp * vec2(0.0017, 0.0024)).r;
	float b = texture(n, pp * vec2(0.0083, 0.0110) + 0.3).r;
	float c = texture(n, pp * vec2(0.0300, 0.0016) + 0.7).r;       // вертикальные потёки
	float k = a * 0.10 + b * 0.55 + c * 0.35;
	COLOR.a *= smoothstep(wear - 0.11, wear + 0.03, k);
	COLOR.rgb *= 0.72 + 0.5 * b;
}
