shader_type spatial;
render_mode diffuse_burley;
// Fenêtre à deux vantaux : bois peint, petits carreaux, rideaux et pièce sombre derrière la vitre.

uniform vec2 size = vec2(0.94, 1.24);
uniform float lit = 0.0;
#include "res://scripts/world/facade.gdshaderinc"

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wall_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(up, wall_n) + vec3(1e-5, 0.0, 0.0));
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * size;                 // mètres, depuis le centre
	vec3 center = at - side * p.x - up * p.y;
	float seed = hash3(floor(center * 4.0 + 0.5) * 0.37);
	vec2 h = size * 0.5;
	float leaf = sign(p.x);
	vec2 q = vec2(abs(p.x), p.y);                                  // un vantail
	// cadre du vantail, puis deux petits-bois
	vec2 low = vec2(0.055, -h.y + 0.085);
	vec2 high = vec2(h.x - 0.055, h.y - 0.075);
	float glass = inside_box(q, low, high);
	float third = (high.y - low.y) / 3.0;
	float bar = abs(mod(q.y - low.y + third * 0.5, third) - third * 0.5);
	float near_edge = min(q.y - low.y, high.y - q.y);
	glass *= 1.0 - step(bar, 0.012) * step(0.05, near_edge);
	vec2 tilt = bevel(q, low - 0.018, high + 0.018, 0.018) * (1.0 - glass);
	tilt.x *= leaf;
	float joint = 1.0 - smoothstep(0.0015, 0.004, abs(p.x));
	vec3 paint = mix(vec3(0.70, 0.69, 0.64), vec3(0.56, 0.52, 0.44), step(0.7, hash1(seed + 3.0)));
	paint = mix(paint, vec3(0.20, 0.12, 0.07), step(0.86, hash1(seed + 9.0)));
	vec3 col = paint * mix(1.0, 0.35, joint) * mix(0.72, 1.0, smoothstep(-h.y, -h.y + 0.12, p.y) );
	float rough = 0.55;
	vec3 glow = vec3(0.0);
	if (glass > 0.5) {
		vec3 v = normalize(CAMERA_POSITION_WORLD - at);
		vec3 vt = vec3(dot(v, side), dot(v, up), max(0.12, dot(v, wall_n)));
		vec2 cloth = p - vt.xy / vt.z * 0.07;                       // rideau, 7 cm derrière la vitre
		vec2 room = p - vt.xy / vt.z * 0.9;
		float style = hash1(seed + 1.0);
		float folds = 0.5 + 0.5 * sin(cloth.x * 95.0 + sin(cloth.y * 3.0 + seed * 20.0) * 1.2);
		vec3 linen = mix(vec3(0.52, 0.50, 0.45), vec3(0.36, 0.09, 0.06), step(0.62, hash1(seed + 5.0)));
		linen = mix(linen, vec3(0.11, 0.17, 0.27), step(0.84, hash1(seed + 5.0)));
		float veil = 0.0;
		if (style < 0.30) {
			veil = step(cloth.y, -0.02 + 0.012 * sin(cloth.x * 60.0)) * 0.85;       // brise-bise
			linen = vec3(0.58, 0.57, 0.53);
		} else if (style < 0.72) {
			veil = step(h.x * (0.50 + 0.12 * (0.5 - cloth.y)), abs(cloth.x));       // rideaux tirés sur les côtés
		} else if (style < 0.86) {
			veil = 0.8;                                                             // voilage entier
			linen = vec3(0.50, 0.50, 0.48);
		}
		float depth = 0.35 + 0.65 * smoothstep(-0.9, 0.9, room.y);
		vec3 dark = vec3(0.030, 0.028, 0.026) * depth + vec3(0.02) * step(0.0, sin(room.x * 5.0 + seed * 40.0)) * depth;
		col = mix(dark, linen * mix(0.45, 1.0, folds) * 0.55, veil);
		rough = 0.04;
		if (lit > 0.0) {
			float r = hash1(seed + 7.0);
			float on = step(r, 0.42) * smoothstep(0.0, 0.4, lit - r * 0.8);
			vec3 warm = mix(vec3(1.0, 0.60, 0.27), vec3(0.72, 0.82, 1.0), step(0.9, fract(r * 57.0)));
			float lamp = 1.0 - 0.55 * smoothstep(0.0, 1.1, length(room - vec2(0.25, 0.35)));
			glow = warm * on * (0.45 + 0.5 * fract(r * 131.0)) * lamp * mix(1.0, 0.55 + 0.3 * folds, veil);
		}
		tilt = vec2(0.0);
	}
	vec3 n = normalize(wall_n + side * tilt.x * 0.9 + up * tilt.y * 0.9);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	EMISSION = glow;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	METALLIC = glass > 0.5 ? 0.25 : 0.0;
}
