shader_type spatial;
// Porte d'entrée en bois peint : panneaux en creux, imposte vitrée, plinthe et boîte aux lettres.

uniform vec2 size = vec2(1.05, 2.25);
uniform float lit = 0.0;
global uniform float wetness;
#include "res://scripts/world/facade.gdshaderinc"

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wall_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(up, wall_n) + vec3(1e-5, 0.0, 0.0));
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * size;
	vec3 center = at - side * p.x - up * p.y;
	float seed = hash3(floor(center * 4.0 + 0.5) * 0.37);
	const vec3 PAINTS[6] = { vec3(0.10, 0.045, 0.022), vec3(0.030, 0.075, 0.045), vec3(0.035, 0.065, 0.125),
		vec3(0.125, 0.020, 0.022), vec3(0.20, 0.125, 0.065), vec3(0.30, 0.31, 0.29) };
	vec3 col = PAINTS[int(hash1(seed) * 5.99)];
	vec2 h = size * 0.5;
	vec2 tilt = vec2(0.0);
	float shade = 1.0;
	float rough = 0.42;
	vec3 glow = vec3(0.0);
	vec2 q = vec2(abs(p.x), p.y);
	bool window_top = hash1(seed + 2.0) < 0.6;
	for (int k = 0; k < 3; k++) {
		float y0 = -h.y + (k == 0 ? 0.22 : (k == 1 ? 0.86 : 1.40));
		float y1 = -h.y + (k == 0 ? 0.78 : (k == 1 ? 1.32 : 2.10));
		vec2 low = vec2(0.045, y0);
		vec2 high = vec2(h.x - 0.10, y1);
		if (inside_box(q, low, high) > 0.5) {
			vec2 b = bevel(q, low, high, 0.022);
			tilt = vec2(b.x * sign(p.x), b.y);
			vec2 in_ = min(q - low, high - q);
			float d = min(in_.x, in_.y);
			shade = mix(0.55, 1.0, smoothstep(0.0, 0.020, d));
			if (k == 2 && window_top && d > 0.03) {
				col = vec3(0.022, 0.026, 0.030);
				rough = 0.05;
				tilt = vec2(0.0);
				float on = step(hash1(seed + 7.0), 0.4) * lit;
				glow = vec3(1.0, 0.62, 0.30) * on * 0.6;
			} else if (d > 0.055) {
				vec2 low2 = low + 0.055;
				vec2 b2 = -bevel(q, low2, high - 0.055, 0.02);
				tilt = vec2(b2.x * sign(p.x), b2.y);
			}
		}
	}
	shade *= mix(0.55, 1.0, smoothstep(-h.y, -h.y + 0.28, p.y));                  // bas de porte sali
	vec3 n = normalize(wall_n + side * tilt.x * 0.8 + up * tilt.y * 0.8);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col * shade;
	EMISSION = glow;
	ROUGHNESS = rough;
}
