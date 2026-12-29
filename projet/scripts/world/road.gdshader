shader_type spatial;
render_mode diffuse_burley;
// Route : enrobé usé, rustines, traces de roues, marquage français, eau de pluie.
// UV = (mètres depuis l'axe, mètres parcourus)
// COLOR = (ligne continue, demi-largeur / 10, marquage présent, style : 1 = simple dalle)

uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_pbr : filter_linear_mipmap_anisotropic, repeat_enable;      // relief x, relief y, rugosité, creux
uniform sampler2D dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint = vec3(0.72, 0.72, 0.74);
uniform bool earth = false;           // chemin de terre
global uniform float wetness;
global uniform float rainfall;

varying vec3 at;
varying vec4 info;

// même photo, tournée et décalée : casse la répétition
vec2 turned(vec2 p) {
	return vec2(p.x * 0.8290 - p.y * 0.5592, p.x * 0.5592 + p.y * 0.8290) * 0.131 + vec2(0.37, 0.61);
}

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float stripe(float d, float width) {
	float aa = fwidth(d) + 0.002;
	return 1.0 - smoothstep(width * 0.5 - aa * 0.5, width * 0.5 + aa * 0.5, abs(d));
}

float dash(float along, float on, float period) {
	float f = fract(along / period) * period;
	float aa = fwidth(along) + 0.02;
	return smoothstep(0.0, aa, f) * (1.0 - smoothstep(on, on + aa, f));
}

// anneaux des gouttes dans les flaques : deux grilles de ronds qui s'élargissent
vec2 rings(vec2 p, float time) {
	vec2 sum = vec2(0.0);
	for (int k = 0; k < 2; k++) {
		vec2 g = p * (k == 0 ? 2.3 : 3.7) + float(k) * 7.3;
		vec2 cell = floor(g);
		float t = time * 1.4 + hash(cell.x * 3.7 + cell.y * 9.1 + float(k));
		vec2 q = fract(g) - 0.5 - 0.3 * (vec2(hash(floor(t) + cell.x * 1.7 + cell.y), hash(floor(t) * 1.3 + cell.y * 2.3 + cell.x)) - 0.5);
		float r = max(length(q), 0.001);
		float front = r - fract(t) * 0.42;
		sum += q / r * sin(front * 42.0) * smoothstep(0.09, 0.0, abs(front)) * (1.0 - fract(t));
	}
	return sum;
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	info = COLOR;
	// au loin la route passe devant le relief simplifié
	float d = distance(at, CAMERA_POSITION_WORLD);
	VERTEX.y += max(0.0, d - 180.0) * 0.003;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = at.xz;
	float n1 = texture(noise, p * 0.013).r;
	float n2 = texture(noise, p * 0.11 + vec2(0.3)).r;
	float half_w = info.g * 10.0;
	vec4 fine = texture(asphalt_pbr, p * 0.16);
	bool lane = info.a < 0.9;
	float side = abs(UV.x);
	vec3 col;
	float rough;
	float rut = 0.0;
	if (earth) {
		col = mix(texture(dirt, p * 0.3).rgb, texture(dirt, turned(p) * 1.35).rgb, smoothstep(0.42, 0.58, n2)) * vec3(0.92, 0.82, 0.68);
		col *= mix(0.72, 1.22, n1) * mix(0.88, 1.10, n2);
		if (lane) {
			rut = 1.0 - smoothstep(0.18, 0.46, abs(side - 0.78));
			col *= mix(1.0, 0.78, rut);
			// herbe au milieu du chemin
			col = mix(col, vec3(0.075, 0.105, 0.030) * (0.6 + n2), (1.0 - smoothstep(0.15, 0.45, side + (n2 - 0.5) * 0.5)) * 0.8);
		} else {
			col = mix(col, vec3(0.080, 0.100, 0.034) * (0.6 + n2), smoothstep(0.60, 0.72, n1 * 0.6 + n2 * 0.4) * 0.6);
		}
		rough = 0.95;
	} else {
		// deux prises de la même photo : les fissures ne se répètent pas à l'œil
		col = mix(texture(asphalt, p * 0.16).rgb, texture(asphalt, turned(p)).rgb, smoothstep(0.47, 0.53, n1)) * tint;
		if (!lane) {
			// parkings : taches d'huile et reprises d'enrobé
			col *= mix(0.80, 1.12, texture(noise, p * 0.0043 + vec2(0.7)).r);
			col *= mix(1.0, 0.62, smoothstep(0.66, 0.74, n2));
		}
		col *= mix(0.86, 1.10, n1);
		rough = clamp(0.84 + (fine.b - 0.77) * 1.1, 0.5, 1.0);
		col *= 0.80 + 0.32 * fine.a;
		if (lane) {
			// traces de roues, plus sombres et plus lisses
			rut = 1.0 - smoothstep(0.12, 0.55, abs(abs(side - half_w * 0.5) - 0.74));
			col *= mix(1.0, 0.84, rut * (0.5 + n1));
			rough -= 0.10 * rut;
			// rustines de goudron
			float id = floor(UV.y / 17.0);
			float h = hash(id + floor(half_w * 7.0));
			float s = h > 0.5 ? 1.0 : -1.0;
			vec2 c = vec2(s * half_w * (0.35 + 0.3 * hash(id + 5.0)), 17.0 * (0.3 + 0.4 * hash(id + 9.0)));
			vec2 q = abs(vec2(UV.x, UV.y - id * 17.0) - c) - vec2(0.5 + 0.7 * hash(id + 2.0), 0.8 + 3.0 * hash(id + 3.0));
			float box = max(q.x, q.y);
			if (h < 0.30 || h > 0.72) {
				float inside = 1.0 - smoothstep(-0.02, 0.02, box);
				col = mix(col, col * 0.66, inside);
				col = mix(col, vec3(0.018), stripe(box, 0.05) * 0.7);
			}
			// bord rongé par les gravillons
			float edge = half_w - side;
			col = mix(col, texture(dirt, p * 0.3).rgb * vec3(0.66, 0.58, 0.47), 1.0 - smoothstep(0.0, 0.16, edge - n2 * 0.26));
			// marquage
			float paint = 0.0;
			float solid = step(0.5, info.r);
			if (info.a > 0.1) {
				paint = max(paint, stripe(UV.x, 0.12) * max(solid, dash(UV.y, 3.0, 13.0)));
			}
			if (info.a > 0.4) {
				paint = max(paint, stripe(side - half_w + 0.38, 0.17) * max(solid, dash(UV.y, 3.0, 6.5)));
			}
			float worn = smoothstep(0.24, 0.52, n2 + 0.12) * (1.0 - 0.45 * rut);
			paint *= mix(0.55, 1.0, worn) * info.b;
			col = mix(col, vec3(0.74, 0.74, 0.71), paint * 0.92);
			rough = mix(rough, 0.6, paint);
		}
	}
	// pluie : le sol fonce, l'eau reste dans les creux
	float pool = smoothstep(0.42, 0.58, n1 * 0.72 + n2 * 0.16 + rut * 0.12 + 0.04 + (0.58 - fine.a) * 0.10);
	if (lane && !earth) {
		pool = max(pool, smoothstep(0.75, 0.20, half_w - side + (n2 - 0.5) * 0.9));       // elle court le long des bordures
	}
	pool *= smoothstep(0.35, 1.0, wetness);
	col *= mix(1.0, earth ? 0.62 : 0.55, wetness);
	rough = mix(rough, earth ? 0.6 : 0.16 + 0.12 * fine.a, wetness);
	ALBEDO = mix(col, col * 0.5, pool);
	ROUGHNESS = mix(rough, 0.03, pool);
	SPECULAR = mix(0.4, 0.6, wetness);
	vec2 slope = fine.rg - 0.5;
	slope *= 0.9 * (1.0 - 0.35 * wetness) * (1.0 - pool);
	float near = 1.0 - smoothstep(8.0, 30.0, distance(at, CAMERA_POSITION_WORLD));
	if (pool * rainfall * near > 0.01) {
		slope += rings(p, TIME) * 0.055 * pool * rainfall * near;
	}
	NORMAL_MAP = vec3(slope + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
}
