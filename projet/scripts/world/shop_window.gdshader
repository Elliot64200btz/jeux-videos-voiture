shader_type spatial;
render_mode diffuse_burley;
// Vitrine de commerce : montants peints et vraie profondeur derrière la vitre, avec le décor du magasin.

uniform vec2 size = vec2(2.8, 1.75);
uniform int kind = 0;                 // 0 café, 1 boulangerie, 2 mairie
uniform vec4 paint : source_color = vec4(0.16, 0.05, 0.04, 1.0);
uniform float lit = 0.0;
#include "res://scripts/world/facade.gdshaderinc"

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wall_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec3 bottle(float id) {
	vec3 c = mix(vec3(0.05, 0.16, 0.06), vec3(0.28, 0.12, 0.03), step(0.35, hash1(id)));
	c = mix(c, vec3(0.45, 0.42, 0.36), step(0.7, hash1(id + 4.0)));
	return mix(c, vec3(0.42, 0.05, 0.04), step(0.88, hash1(id + 9.0)));
}

void fragment() {
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(up, wall_n) + vec3(1e-5, 0.0, 0.0));
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * size;
	vec3 center = at - side * p.x - up * p.y;
	float seed = hash3(floor(center * 4.0 + 0.5) * 0.37);
	vec2 h = size * 0.5;
	// montants, imposte
	float glass = inside_box(p, -h + 0.05, h - 0.05);
	glass *= step(0.022, abs(p.x)) * step(0.018, abs(p.y - (h.y - 0.42)));
	vec3 col = paint.rgb * mix(0.75, 1.0, smoothstep(-h.y, -h.y + 0.2, p.y));
	vec3 glow = vec3(0.0);
	float rough = 0.42;
	float metal = 0.0;
	if (glass > 0.5) {
		vec3 v = normalize(at - CAMERA_POSITION_WORLD);
		vec3 d = vec3(dot(v, side), dot(v, up), max(0.06, -dot(v, wall_n)));
		vec3 o = vec3(p, 0.0);
		vec3 low = vec3(-h.x - 0.4, -1.32, 0.0);
		vec3 high = vec3(h.x + 0.4, 1.30, 4.4);
		vec3 far = (mix(low, high, step(vec3(0.0), d)) - o) / (d + vec3(1e-5) * (step(vec3(0.0), d) * 2.0 - 1.0));
		float m = min(far.x, min(far.y, far.z));
		vec3 q = o + d * m;
		// la pièce
		vec3 c;
		vec3 wall_paint = kind == 0 ? vec3(0.42, 0.28, 0.15) : (kind == 1 ? vec3(0.62, 0.56, 0.44) : vec3(0.50, 0.50, 0.46));
		if (m == far.y) {
			vec2 tile = floor(vec2(q.x, q.z) * 3.2);
			float dark = mod(tile.x + tile.y, 2.0);
			c = d.y < 0.0 ? mix(vec3(0.45, 0.42, 0.36), kind == 0 ? vec3(0.10, 0.07, 0.05) : vec3(0.30, 0.26, 0.20), dark) : vec3(0.62, 0.61, 0.57);
		} else {
			c = wall_paint;
			if (q.y < -0.35) {
				c = (kind == 0 ? vec3(0.14, 0.07, 0.035) : vec3(0.40, 0.36, 0.30)) * (0.8 + 0.2 * step(0.08, fract((q.x + q.z) * 5.0)));
			}
			if (m == far.z) {
				if (kind == 0) {
					// étagères de bouteilles derrière le bar
					float row = floor((q.y - 0.05) / 0.30);
					float in_shelf = step(0.05, q.y) * step(q.y, 0.95) * step(abs(q.x), h.x * 0.8);
					vec2 b = vec2(fract(q.x / 0.085) - 0.5, fract((q.y - 0.05) / 0.30));
					float id = floor(q.x / 0.085) + row * 31.0 + seed * 17.0;
					float body = step(abs(b.x), 0.36) * step(b.y, 0.58) + step(abs(b.x), 0.14) * step(b.y, 0.84);
					c = mix(c, vec3(0.05, 0.03, 0.02), in_shelf);
					c = mix(c, bottle(id) * (0.8 + 0.9 * smoothstep(0.1, 0.0, abs(b.x + 0.15))), in_shelf * min(1.0, body) * step(0.12, hash1(id + 2.0)));
					c = mix(c, vec3(0.22, 0.12, 0.06), in_shelf * step(0.93, b.y));
				} else if (kind == 1) {
					// baguettes debout et miches sur les rayons
					float in_rack = step(-0.15, q.y) * step(q.y, 0.95) * step(abs(q.x), h.x * 0.85);
					vec2 b = vec2(fract(q.x / 0.075) - 0.5, (q.y + 0.10) / 0.62);
					float id = floor(q.x / 0.075) + seed * 13.0;
					float stick = smoothstep(0.42, 0.30, abs(b.x)) * step(b.y, 0.92 + 0.12 * hash1(id));
					vec3 crust = mix(vec3(0.62, 0.36, 0.13), vec3(0.40, 0.19, 0.06), hash1(id + 1.0)) * (0.75 + 0.45 * step(0.72, fract(q.y * 9.0 + b.x * 0.8)));
					c = mix(c, vec3(0.20, 0.12, 0.06), in_rack);
					c = mix(c, crust, in_rack * stick * step(q.y, 0.55));
					vec2 r = vec2(fract(q.x / 0.24) - 0.5, (q.y - 0.74) / 0.14);
					c = mix(c, vec3(0.50, 0.27, 0.10), in_rack * step(dot(r * vec2(2.3, 1.6), r * vec2(2.3, 1.6)), 1.0) * step(0.6, q.y));
				} else {
					c = mix(c, vec3(0.28, 0.18, 0.10), step(abs(q.x), 0.5) * step(q.y, 0.75));
				}
			}
		}
		float light = 0.10 + 0.62 * exp(-q.z * 0.50);
		c *= light;
		float lamp = kind == 2 ? 0.25 : 0.65;
		vec3 warm = c * lamp;
		// plans intermédiaires, du fond vers la vitre
		for (int k = 2; k >= 0; k--) {
			float z = k == 2 ? 3.0 : (k == 1 ? 1.3 : 0.30);
			float t = z / d.z;
			if (t > m) {
				continue;
			}
			vec3 w = o + d * t;
			vec3 s = vec3(0.0);
			float a = 0.0;
			float shine = 0.12 + 0.62 * exp(-z * 0.50);
			if (kind == 0) {
				if (k == 2) {
					a = step(w.y, -0.22);                                       // bar
					s = mix(vec3(0.17, 0.075, 0.03) * (0.75 + 0.25 * step(0.06, fract(w.x * 2.2))), vec3(0.45, 0.30, 0.14), step(-0.28, w.y));
				} else if (k == 1) {
					float cell = 1.35;                                          // tables et chaises de bistrot
					float x = (fract(w.x / cell + seed) - 0.5) * cell;
					float top = step(abs(x), 0.32) * step(abs(w.y + 0.52), 0.022);
					float leg = step(abs(x), 0.03) * step(w.y, -0.52) + step(abs(x), 0.2) * step(abs(w.y + 1.28), 0.03);
					float seat = step(abs(abs(x) - 0.52), 0.15) * step(abs(w.y + 0.80), 0.025) + step(abs(abs(x) - 0.66), 0.018) * step(w.y, -0.32) * step(-1.3, w.y) + step(abs(abs(x) - 0.40), 0.014) * step(w.y, -0.80);
					a = min(1.0, top + leg + seat);
					s = mix(vec3(0.05, 0.035, 0.025), vec3(0.42, 0.38, 0.32), top);
					vec2 e = vec2((fract(w.x / 1.35 + seed + 0.2) - 0.5) * 1.35, w.y - 0.62);     // suspensions
					float bulb = step(length(e), 0.085);
					a = max(a, max(bulb, step(abs(e.x), 0.006) * step(0.0, e.y)));
					s = mix(s, vec3(0.9, 0.62, 0.30), bulb);
					warm = mix(warm, vec3(1.6, 1.0, 0.45), bulb);
				} else {
					a = step(w.y, -h.y + 0.16) * 0.9;                           // brise-bise à carreaux
					s = mix(vec3(0.55, 0.53, 0.49), vec3(0.42, 0.05, 0.04), step(0.5, fract(w.x * 7.0)) * 0.7 + step(0.5, fract(w.y * 7.0)) * 0.3);
				}
			} else if (kind == 1) {
				if (k == 1) {
					a = step(w.y, -0.42);                                       // comptoir
					s = mix(vec3(0.50, 0.46, 0.38), vec3(0.30, 0.17, 0.08), step(-0.48, w.y));
				} else if (k == 0) {
					// étal en vitrine : pains ronds devant, pâtisseries au-dessus
					float shelf = step(w.y, -0.70);
					vec2 r = vec2((fract(w.x / 0.27) - 0.5) * 0.27, w.y + 0.63);
					float id = floor(w.x / 0.27) + seed * 11.0;
					float loaf = step(length(r / vec2(0.115, 0.055 + 0.03 * hash1(id))), 1.0);
					float glass_shelf = step(abs(w.y + 0.34), 0.008);
					vec2 f = vec2((fract(w.x / 0.15) - 0.5) * 0.15, w.y + 0.30);
					float id2 = floor(w.x / 0.15) + seed * 29.0;
					float cake = step(length(f / vec2(0.055, 0.035)), 1.0) * step(0.18, hash1(id2));
					a = min(1.0, shelf + loaf + glass_shelf * 0.6 + cake);
					vec3 crust = mix(vec3(0.60, 0.33, 0.11), vec3(0.36, 0.17, 0.06), hash1(id + 3.0)) * (0.7 + 0.5 * step(0.5, fract((r.x + r.y) * 22.0)));
					vec3 sweet = mix(vec3(0.60, 0.38, 0.16), vec3(0.50, 0.06, 0.09), step(0.6, hash1(id2 + 1.0)));
					sweet = mix(sweet, vec3(0.62, 0.55, 0.42), step(0.82, hash1(id2 + 1.0)));
					s = shelf > 0.5 ? vec3(0.42, 0.38, 0.31) : (loaf > 0.5 ? crust : (cake > 0.5 ? sweet : vec3(0.4, 0.45, 0.45)));
				}
			} else if (k == 0) {
				float open = h.x * (0.62 + 0.10 * (w.y / h.y));                 // rideaux de la mairie
				a = step(open, abs(w.x));
				s = vec3(0.34, 0.05, 0.05) * (0.55 + 0.45 * sin(w.x * 55.0));
			}
			if (a > 0.0) {
				float keep = 1.0 - a;
				c = c * keep + s * shine * a;
				if (!(kind == 0 && k == 1 && s.r > 0.8)) {
					warm = warm * keep + s * a * (0.55 + 0.2 * shine);
				}
			}
		}
		col = c * 0.85;
		glow = warm * (0.10 + 0.95 * lit * (kind == 0 ? 1.0 : (kind == 1 ? 0.30 : 0.12)));
		// reflet du ciel et de la rue sur la vitre, plus fort en vue rasante
		float graze = pow(1.0 - clamp(d.z, 0.0, 1.0), 3.0);
		col *= 1.0 - 0.7 * graze;
		glow *= 1.0 - 0.6 * graze;
		rough = 0.05;
		metal = 0.10 + 0.35 * graze;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(wall_n, 0.0)).xyz);
	ALBEDO = col;
	EMISSION = glow;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	METALLIC = metal;
}
