// Moteurs de l'établi (outils/moteurs_pieces.py) : une seule matière, dont chaque sommet choisit l'aspect dans une palette.
// Sommets : couleur r = chaleur, g = ombre de contact, b = libre, a = numéro de palette ; UV = longueur et tour d'un tuyau, ou étiquette.
const int UNI = 0;
const int CAST = 1;
const int RUBBER = 2;
const int HEAT = 3;
const int FINS = 5;
const int LOOM = 6;
const int LABEL = 7;
const int BELT = 8;
const int BRAID = 10;
const int PAINT = 11;
const int CRACKLE = 12;
const int CHAIN = 18;
const int HONE = 19;
const int CARBON = 20;

uniform vec4 pal_color[80];              // couleur linéaire, rugosité
uniform vec4 pal_shape[80];              // métal, genre, taille du grain, force du relief
uniform vec4 pal_wear[80];               // rouille, poussière, huile, arêtes usées
uniform sampler2D labels : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform sampler2D corrosion : filter_linear_mipmap, repeat_enable;
uniform sampler2D rust_texture : source_color, filter_linear_mipmap, repeat_enable;
#ifdef COUPE
// Ce qui est à la fois au-delà de cut_a et de cut_b, ou de cut_c et de cut_d, est enlevé (xyz : direction, w : distance).
uniform vec4 cut_a = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 cut_b = vec4(0.0, 0.0, 0.0, -1.0);
uniform vec4 cut_c = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 cut_d = vec4(0.0, 0.0, 0.0, -1.0);
uniform vec3 cut_color = vec3(0.50, 0.045, 0.018);
instance uniform float sliced : instance_index(1) = 0.0;   // 1 : la pièce est coupée
instance uniform vec4 seat : instance_index(5) = vec4(0.0);  // place d'une pièce mobile qu'on coupe (rotor) : angle, x, y, z ; +100 : retournée

// Le plan de coupe, vu depuis la pièce.
vec4 cut_here(vec4 plane, vec4 at) {
	float flip = at.x > 50.0 ? -1.0 : 1.0;
	float a = at.x > 50.0 ? at.x - 100.0 : at.x;
	vec3 n = vec3(plane.x * cos(a) + plane.y * sin(a), -plane.x * sin(a) + plane.y * cos(a), plane.z);
	return vec4(n.x * flip, n.y, n.z * flip, plane.w - dot(plane.xyz, at.yzw));
}
#endif
instance uniform float worn : instance_index(0) = 0.0;     // 0 : neuve, 1 : épave
instance uniform float glow : instance_index(2) = 0.0;     // incandescence de l'échappement
instance uniform vec4 tint : instance_index(3) = vec4(0.0);   // peinture ou anodisation choisie, et sa part
instance uniform vec4 state : instance_index(4) = vec4(0.0);  // défilement (m), flou de vitesse, surbrillance, présence (0 : posée)

varying vec3 piece_pos;
varying vec3 piece_nor;
varying flat int v_name;
varying float heat;
varying float shade;

vec3 axis_weights(vec3 n) {
	vec3 w = abs(n);
	w = w * w * w;
	return w / max(w.x + w.y + w.z, 1e-5);
}

#define three(t, p, w) (texture(t, (p).zy) * (w).x + texture(t, (p).xz) * (w).y + texture(t, (p).xy) * (w).z)

vec3 bump(vec3 normal, vec3 vertex, float height) {
	vec3 px = dFdx(vertex);
	vec3 py = dFdy(vertex);
	vec3 r1 = cross(py, normal);
	vec3 r2 = cross(normal, px);
	float det = dot(px, r1);
	vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	vec3 n = normalize(abs(det) * normal - clamp(grad, vec3(-abs(det) * 1.6), vec3(abs(det) * 1.6)));
	return abs(det) < 1e-12 ? normal : n;
}

float ramp(float x, float a, float b) {
	return clamp((x - a) / (b - a), 0.0, 1.0);
}

// Couleurs de revenu de l'acier chauffé : paille, bronze, violet, bleu, gris.
vec3 temper(float t) {
	vec3 c = mix(vec3(0.52, 0.50, 0.47), vec3(0.56, 0.42, 0.20), ramp(t, 0.18, 0.36));
	c = mix(c, vec3(0.38, 0.20, 0.13), ramp(t, 0.36, 0.50));
	c = mix(c, vec3(0.24, 0.13, 0.27), ramp(t, 0.50, 0.62));
	c = mix(c, vec3(0.12, 0.19, 0.38), ramp(t, 0.62, 0.76));
	return mix(c, vec3(0.30, 0.30, 0.31), ramp(t, 0.80, 1.0));
}

void vertex() {
	v_name = int(COLOR.a * 255.0 + 0.5);
	heat = COLOR.r;
	shade = COLOR.g;
	piece_pos = VERTEX;
	piece_nor = NORMAL;
}

void fragment() {
	vec3 p = piece_pos;
	float open_sky = shade;
	vec3 normal = NORMAL;
	bool capped = false;
#ifdef COUPE
	vec4 planes[4] = vec4[4](cut_here(cut_a, seat), cut_here(cut_b, seat), cut_here(cut_c, seat), cut_here(cut_d, seat));
	if (sliced > 0.5) {
		float da = dot(p, planes[0].xyz) - planes[0].w;
		float db = dot(p, planes[1].xyz) - planes[1].w;
		float dc = dot(p, planes[2].xyz) - planes[2].w;
		float dd = dot(p, planes[3].xyz) - planes[3].w;
		if ((da > 0.0 && db > 0.0) || (dc > 0.0 && dd > 0.0)) {
			discard;
		}
	}
	if (!FRONT_FACING) {
		// Le dos d'une paroi se voit par la coupe : on peint la tranche, à l'endroit où le regard entre dans la matière.
		mat4 back = inverse(VIEW_MATRIX * MODEL_MATRIX);
		vec3 eye = back[3].xyz;
		vec3 ray = p - eye;
		float best = 1.0;
		vec3 side = -piece_nor;
		for (int i = 0; i < 4; i++) {
			float along = dot(ray, planes[i].xyz);
			float start = planes[i].w - dot(eye, planes[i].xyz);
			if (dot(planes[i].xyz, planes[i].xyz) > 0.5 && along < -1e-6 && dot(p, planes[i].xyz) < planes[i].w) {
				float t = start / along;
				vec4 mate = planes[i ^ 1];
				vec3 at = eye + ray * t;
				bool open = dot(at, mate.xyz) - mate.w > -0.0004;
				if (t > 0.0 && t < best && open) {
					best = t;
					side = planes[i].xyz;
				}
			}
		}
		if (sliced > 0.5 && best < 1.0) {
			capped = true;
			p = eye + ray * best;
			vec4 seen = VIEW_MATRIX * MODEL_MATRIX * vec4(p, 1.0);
			LIGHT_VERTEX = seen.xyz;
			normal = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(side, 0.0)).xyz);
		}
	}
#endif
	vec4 v_color = pal_color[v_name];
	vec4 v_shape = pal_shape[v_name];
	vec4 v_wear = pal_wear[v_name];
	vec3 facing = normalize(piece_nor);
	vec3 w = axis_weights(facing);
	int kind = int(v_shape.y + 0.5);
	float size = v_shape.z;
	float relief = v_shape.w;
	float close = 1.0 - smoothstep(1.6, 4.5, length(VERTEX));
	float n = three(noise_texture, p * 2.3, w).r;
	float fine = three(noise_texture, p * 17.0 + 0.31, w).r;
	float micro = three(noise_texture, p * 61.0 / size + 0.17, w).r;
	float age = clamp(worn, 0.0, 1.0);
	// grain plus fin qu'un pixel : on l'efface, sinon il scintille
	float foot = length(fwidth(piece_pos));
	float grain = 1.0 - smoothstep(0.0003, 0.0011, foot);
	float sand = 1.0 - smoothstep(0.0001, 0.00035, foot);
	bool painted = kind == PAINT || kind == CRACKLE;
	vec3 col = mix(v_color.rgb, tint.rgb, tint.a * float(painted || v_wear.w > 0.55));
	float rough = v_color.a;
	float metal = v_shape.x;
	float height = 0.0;
	float gloss = 0.0;
	float bend = length(fwidth(facing)) / max(length(fwidth(p)), 1e-6);
	float edge = smoothstep(110.0, 420.0, bend) * v_wear.w * close * smoothstep(0.25, 0.75, fine + age * 0.4) * (0.25 + 0.75 * age);

	if (kind == UNI) {
		// métal usiné : stries très fines, à peine visibles
		col *= 0.93 + 0.14 * fine;
		height = micro * 0.00009 * relief * sand;
		rough += (micro - 0.5) * 0.12 * relief;
	} else if (kind == CAST) {
		float pits = smoothstep(0.55, 0.95, micro);
		col *= (0.92 + 0.09 * fine + 0.05 * n) * (1.0 - 0.10 * pits * grain);
		height = ((micro * 0.00032 - pits * 0.00015) * sand + fine * 0.00020 * grain) * relief;
		rough += (fine - 0.5) * 0.06 + pits * 0.06 * grain;
	} else if (kind == RUBBER) {
		col *= 0.86 + 0.3 * fine;
		height = micro * 0.00012 * relief;
		rough += (n - 0.5) * 0.20;
	} else if (kind == HEAT) {
		float t = clamp(heat * (0.55 + 0.45 * age + 0.5 * glow) + ((n - 0.5) * 0.42 + (fine - 0.5) * 0.12) * (metal > 0.8 ? 0.35 : 1.0), 0.0, 1.0);
		vec3 blued = temper(t);
		col = metal > 0.8 ? mix(col, blued, 0.85) * (0.94 + 0.12 * fine) : mix(col * (0.75 + 0.5 * fine), blued * mix(0.75, 1.15, fine), 0.42);
		height = micro * 0.00030 * relief;
		rough += (fine - 0.5) * (metal > 0.8 ? 0.06 : 0.22) + 0.10 * ramp(t, 0.75, 1.0);
	} else if (kind == FINS) {
		float row = p.y / 0.0098;
		float tube = smoothstep(0.30, 0.42, abs(fract(row) - 0.5));
		float wave = abs(fract(p.x / 0.0042 + step(0.5, fract(row * 0.5)) * 0.5) - 0.5) * 2.0;
		float seen = 1.0 - smoothstep(0.25, 0.9, fwidth(p.x / 0.0042));
		float rows_seen = 1.0 - smoothstep(0.25, 0.9, fwidth(row));
		float fin = mix(0.45, smoothstep(0.25, 0.7, wave), seen);
		col = mix(col * (0.18 + 1.15 * fin), col * 1.7, mix(0.35, tube, rows_seen));
		height = (tube * 0.0008 + wave * 0.0004 * (1.0 - tube)) * rows_seen;
	} else if (kind == LOOM) {
		float turns = UV.x / (0.0042 * size);
		float seen = 1.0 - smoothstep(0.25, 0.7, fwidth(turns));
		float ring = 0.5 + 0.5 * cos(turns * TAU);
		col *= mix(0.72, 0.35 + 0.75 * ring, seen);
		height = ring * 0.0009 * size * seen;
	} else if (kind == LABEL) {
		vec4 print = texture(labels, UV);
		float scuff = smoothstep(0.62, 0.86, fine * 0.6 + micro * 0.4 + age * 0.22) * (0.3 + 0.7 * age);
		col = mix(print.rgb, vec3(0.55, 0.54, 0.50), scuff * 0.55);
		rough = mix(0.34, 0.7, scuff);
	} else if (kind == BELT) {
		float along = UV.x + state.x;
		float seen = (1.0 - state.y) * (1.0 - smoothstep(0.3, 0.9, fwidth(along / 0.0080)));
		float notch = smoothstep(0.30, 0.45, abs(fract(along / 0.0080) - 0.5));
		float print = step(0.93, fract(along / 0.16)) * step(0.3, UV.y) * step(UV.y, 0.7);
		col *= 1.0 - 0.35 * notch * seen;
		col = mix(col, vec3(0.42, 0.42, 0.40), print * 0.5 * (1.0 - state.y));
		col = mix(col, col * 1.8, smoothstep(0.6, 0.9, fine) * age);
		height = notch * 0.0009 * seen;
	} else if (kind == CHAIN) {
		// maillons : deux ronds reliés, un rang sur deux décalé ; entre eux on voit au travers
		float along = (UV.x + state.x) / 0.0080;
		float across = (UV.y - 0.5) * 2.0;
		float plate = floor(UV.y * 6.0);
		float q = fract(along * 0.5 + 0.5 * mod(plate, 2.0)) * 2.0 - 1.0;
		float blur = max(state.y, smoothstep(0.35, 1.0, fwidth(along)));
		float pin = 1.0 - smoothstep(0.16, 0.22, abs(abs(q) - 0.5));
		float gap = smoothstep(0.80, 0.90, abs(q));
		col *= mix(0.75, 0.55 + 0.75 * pin - 0.42 * gap, 1.0 - blur) * (0.75 + 0.35 * step(0.12, fract(UV.y * 6.0)));
		height = (pin * 0.0006 - gap * 0.0010) * (1.0 - blur);
		rough += 0.1 * gap;
		col *= 1.0 - 0.25 * abs(across);
	} else if (kind == BRAID) {
		vec2 q = vec2(UV.x / 0.0052, UV.y * 9.0);
		vec2 cross_ = fract(vec2(q.x + q.y, q.x - q.y));
		float strand = max(sin(cross_.x * PI), sin(cross_.y * PI));
		float seen = 1.0 - smoothstep(0.3, 0.9, fwidth(q.x));
		col *= mix(0.72, 0.35 + 0.75 * strand, seen);
		height = strand * 0.0005 * seen;
	} else if (kind == PAINT) {
		col *= 0.88 + 0.10 * n + 0.06 * fine;
		height = (n * 0.0006 + fine * 0.00012 + micro * 0.00004) * relief;
		rough += (n - 0.5) * 0.10;
		gloss = 0.45;
	} else if (kind == CRACKLE) {
		float a = abs(micro - 0.5) * 2.0;
		float b = abs(three(noise_texture, p * 43.0 + 0.7, w).r - 0.5) * 2.0;
		float vein = mix(0.72, smoothstep(0.05, 0.34, min(a, b)), sand);
		col *= 0.70 + 0.40 * vein;
		height = vein * 0.00026 * relief * sand;
		rough += 0.10 * (1.0 - vein);
	} else if (kind == HONE) {
		// pierrage croisé des cylindres
		float around = atan(facing.x, facing.z) * 0.043;
		float a = texture(noise_texture, vec2((p.y + around) * 21.0, (p.y - around) * 0.9)).r;
		float b = texture(noise_texture, vec2((p.y - around) * 21.0, (p.y + around) * 0.9 + 0.4)).r;
		col *= 0.93 + 0.07 * a + 0.07 * b;
		rough += (a + b - 1.0) * 0.07;
	} else if (kind == CARBON) {
		vec2 q = (w.y > 0.5 ? p.xz : (w.x > 0.5 ? p.zy : p.xy)) / 0.0040;
		float over = step(0.5, fract((floor(q.x) + floor(q.y)) * 0.25));
		float seen = 1.0 - smoothstep(0.3, 1.0, fwidth(q.x));
		float lit = over > 0.5 ? abs(fract(q.x) - 0.5) : abs(fract(q.y) - 0.5);
		col *= mix(1.0, 0.45 + over * 1.7 + lit, seen);
		rough = mix(rough, 0.42, 0.4 * over);
		gloss = 1.0;
	}
	col = mix(col, metal > 0.5 ? col * 1.35 + 0.05 : vec3(0.36, 0.355, 0.345), edge * 0.65);
	metal = mix(metal, 0.9, edge * step(0.02, v_wear.w) * 0.5);
	rough = mix(rough, 0.30, edge * 0.6);

	float rust = 0.0;
	float seep = 0.0;
	float hollow = 1.0 - open_sky;
	if (age > 0.02) {
		// pièce fatiguée : rouille par plaques, aluminium terni, huile cuite, poussière
		float pitted = three(corrosion, p * 2.1 + 0.15, w).r * 0.62 + n * 0.30 + hollow * 0.12;
		float line = 1.06 - age * 0.66;
		rust = smoothstep(line, line + 0.05, pitted) * v_wear.x;
		vec3 rust_col = three(rust_texture, p * 1.9, w).rgb * mix(0.55, 1.1, fine);
		col = mix(col, col * vec3(0.74, 0.55, 0.40), smoothstep(line - 0.18, line, pitted) * v_wear.x * 0.8);
		col = mix(col, rust_col, rust);
		metal *= 1.0 - rust;
		rough = mix(rough, 0.92, rust);
		height += rust * 0.0004;
		float chalk = metal * (1.0 - v_wear.x) * age;
		col = mix(col, vec3(dot(col, vec3(0.33))) * vec3(0.66, 0.65, 0.62), chalk * 0.55);
		rough = mix(rough, 0.72, chalk * 0.6);
		float run = three(noise_texture, vec3(p.x * 13.0, p.y * 1.7, p.z * 13.0) + 0.5, w).r;
		seep = smoothstep(0.98 - age * 0.72, 1.12 - age * 0.50, run * 0.45 + hollow * 0.62 + n * 0.28) * v_wear.z;
		col = mix(col, vec3(0.020, 0.015, 0.010), seep * 0.82);
		rough = mix(rough, 0.30 + 0.35 * fine, seep * 0.75);
		metal *= 1.0 - seep * 0.7;
		float lie = smoothstep(0.10, 0.95, facing.y + (n - 0.5) * 0.7);
		float dust = clamp(lie * age + hollow * 0.55 * age + (fine - 0.5) * 0.25 * age, 0.0, 1.0) * v_wear.y * (1.0 - seep * 0.6);
		col = mix(col, vec3(0.175, 0.145, 0.105) * (0.65 + 0.6 * fine), dust * 0.62);
		metal *= 1.0 - dust * 0.8;
		rough = mix(rough, 0.95, dust * 0.75);
		gloss *= (1.0 - dust) * (1.0 - rust) * (1.0 - seep);
	}
	vec3 lit = vec3(0.0);
	if (glow > 0.01) {
		// fonte et inox rougis : du sombre au vif, là où passent les gaz
		float hot = clamp(glow * heat * 1.35 - 0.30 + (n - 0.5) * 0.12, 0.0, 1.0);
		lit = mix(vec3(0.55, 0.02, 0.0), vec3(1.0, 0.30, 0.05), hot) * hot * hot * 3.2;
	}
	lit += vec3(1.0, 0.38, 0.06) * state.z * (0.10 + 0.55 * pow(1.0 - clamp(dot(normal, VIEW), 0.0, 1.0), 2.0));
#ifdef COUPE
	if (capped) {
		// tranche peinte, comme sur les moteurs d'école
		float cloud = texture(noise_texture, p.xy * 9.0 + p.z * 7.0).r;
		col = cut_color * (0.90 + 0.18 * cloud);
		metal = 0.0;
		rough = 0.46;
		height = 0.0;
		gloss = 0.0;
		lit = vec3(0.0);
		open_sky = 1.0;
	}
#endif
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = 0.5 * mix(0.35, 1.0, open_sky);
	CLEARCOAT = gloss;
	CLEARCOAT_ROUGHNESS = 0.30;
	NORMAL = capped ? normal : mix(normal, bump(normal, VERTEX, height), close);
	EMISSION = lit;
	AO = open_sky;
	AO_LIGHT_AFFECT = 0.55;
}
