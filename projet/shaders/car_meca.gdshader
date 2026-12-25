shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#define DESSOUS
#include "res://shaders/car_deform.gdshaderinc"
#include "res://shaders/car_burnt.gdshaderinc"

// Mécanique et habitacle vus de près : une seule matière, dont chaque sommet choisit l'aspect dans une palette
// (outils/detail.py). Fonte, alu coulé, caoutchouc, échappement bleui, bacs translucides, ailettes, étiquettes…
const int UNI = 0;
const int CAST = 1;
const int RUBBER = 2;
const int HEAT = 3;
const int TANK = 4;
const int FINS = 5;
const int LOOM = 6;
const int LABEL = 7;
const int BELT = 8;
const int QUILT = 9;
const int BRAID = 10;
const int PAINT = 11;
const int CRACKLE = 12;
const int FABRIC = 13;
const int LEATHER = 14;
const int CARPET = 15;
const int GLOW = 16;
const int WOOD = 17;

uniform vec4 pal_color[64];              // couleur linéaire, rugosité
uniform vec4 pal_shape[64];              // métal, genre, taille du grain, force du relief
uniform vec4 pal_wear[64];               // rouille, poussière, huile, arêtes usées
uniform sampler2D labels : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform sampler2D corrosion : filter_linear_mipmap, repeat_enable;
uniform sampler2D rust_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 paint_color : source_color = vec3(0.3, 0.04, 0.035);   // tôle du compartiment : teinte de la voiture
uniform float base_age = 0.16;           // même entretenu, un compartiment moteur n'est jamais neuf
uniform vec3 roll_center = vec3(0.0);    // le bloc se balance autour du vilebrequin
uniform bool lengthwise = false;
uniform float crank_radius = 0.066;
// Habitacle
uniform bool cabin = false;              // ni rouille ni huile ; sièges à la teinte de la voiture
uniform sampler2D dials : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 seat_color : source_color = vec3(0.30);
uniform vec3 weave_a = vec3(0.1);
uniform vec3 weave_b = vec3(0.3);
uniform int motif = 0;
uniform float torn = 0.0;
uniform vec3 night_color = vec3(0.30, 1.0, 0.50);
uniform float dash_light = 0.0;
instance uniform float part_worn : instance_index(4) = 0.0;
instance uniform float panel_growth : instance_index(6) = 0.0;
instance uniform vec4 engine_motion : instance_index(10) = vec4(0.0);   // angles (vilebrequin, ventilateur), roulis, secousse
instance uniform vec2 engine_state : instance_index(11) = vec2(0.0);    // régime (0 à 1), température (0 à 1)

varying flat vec4 v_color;
varying flat vec4 v_shape;
varying flat vec4 v_wear;
varying flat int v_name;
varying float shade;
varying float held;                      // part du mouvement du bloc

void vertex() {
	int k = int(UV2.x * 64.0);
	v_name = k;
	v_color = pal_color[k];
	v_shape = pal_shape[k];
	v_wear = pal_wear[k];
	shade = cabin ? 0.32 + 0.68 * COLOR.g : COLOR.g;      // grands panneaux : l'ombre des bords ne doit pas les noircir
	held = UV2.y;
	float code = COLOR.b;
	if (code > 0.02) {
		// poulies et ventilateur : rotation autour du point rangé dans UV
		bool fan = code > 0.97;
		float angle = fan ? engine_motion.y : engine_motion.x * (code - 0.1) * 5.0;
		float s = sin(angle);
		float c = cos(angle);
		mat2 turn = mat2(vec2(c, s), vec2(-s, c));
		if (fan || lengthwise) {
			VERTEX.xy = UV + turn * (VERTEX.xy - UV);
			NORMAL.xy = turn * NORMAL.xy;
		} else {
			vec2 at = vec2(-UV.x, UV.y);
			VERTEX.zy = at + turn * (VERTEX.zy - at);
			NORMAL.zy = turn * NORMAL.zy;
		}
	}
	if (int(v_shape.y + 0.5) == BELT) {
		VERTEX += NORMAL * sin(UV.x * 55.0 + engine_motion.x * 1.7) * 0.0011 * engine_state.x;
	}
	car_pos = VERTEX + part_offset;
	car_nor = NORMAL;
	if (held > 0.01) {
		float a = engine_motion.z * held;
		vec3 q = VERTEX - roll_center;
		mat2 lean = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		if (lengthwise) {
			q.xy = lean * q.xy;
		} else {
			q.zy = lean * q.zy;
		}
		VERTEX = roll_center + q;
		VERTEX.y += engine_motion.w * held;
	}
	deform(VERTEX, NORMAL, car_pos);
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

// Tissus des années 80 et 90 ; q : largeur et longueur de l'assise, en mètres.
vec3 woven(vec2 q, vec3 base) {
	if (motif == 0) {            // velours à rayures
		float t = fract(q.x / 0.036);
		vec3 c = mix(base, weave_a, smoothstep(0.30, 0.36, t) - smoothstep(0.66, 0.72, t));
		return mix(c, weave_b, (1.0 - smoothstep(0.02, 0.05, abs(t - 0.15))) * 0.75);
	}
	if (motif == 1) {            // écossais
		vec2 t = fract(q / 0.058);
		vec2 broad = smoothstep(vec2(0.08), vec2(0.11), t) - smoothstep(vec2(0.46), vec2(0.49), t);
		vec2 thin = 1.0 - smoothstep(vec2(0.012), vec2(0.028), abs(t - 0.74));
		return mix(mix(base, weave_a, (broad.x + broad.y) * 0.5), weave_b, max(thin.x, thin.y) * 0.65);
	}
	if (motif == 2) {            // pied-de-poule
		vec2 t = q / 0.013;
		float a = step(0.5, fract(t.x * 0.5));
		float b = step(0.5, fract(t.y * 0.5));
		float on = abs(a - b) < 0.5 ? a : step(0.5, fract(t.x + t.y));
		return mix(mix(base, weave_b, on), base * 0.75 + weave_b * 0.25, smoothstep(0.25, 0.7, fwidth(t.x)));
	}
	if (motif == 3) {            // traits jetés
		vec2 size = vec2(0.0085, 0.034);
		vec2 g = q / size + vec2(0.0, fract(sin(floor(q.x / size.x) * 91.7) * 47.3));
		float r = fract(sin(dot(floor(g), vec2(12.9898, 78.233))) * 43758.5453);
		vec2 f = fract(g);
		float dash = step(0.66, r) * step(0.18, f.x) * step(f.x, 0.72) * step(0.06, f.y) * step(f.y, 0.35 + 0.6 * fract(r * 17.0));
		return mix(base, fract(r * 31.0) > 0.5 ? weave_a : weave_b, dash * 0.9);
	}
	if (motif == 4) {            // chevrons
		float t = fract((abs(fract(q.x / 0.040) - 0.5) * 0.052 + q.y) / 0.020);
		return mix(mix(base, weave_a, smoothstep(0.42, 0.50, t)), weave_b, (1.0 - smoothstep(0.04, 0.09, abs(t - 0.22))) * 0.6);
	}
	return mix(base, weave_a, 0.30 * step(0.5, fract(q.y / 0.026)));
}

void fragment() {
	vec3 p = car_pos;
	vec3 facing = normalize(car_nor);
	vec3 w = axis_weights(facing);
	int kind = int(v_shape.y + 0.5);
	float size = v_shape.z;
	float relief = v_shape.w;
	float far = length(VERTEX);
	float close = 1.0 - smoothstep(1.6, 4.5, far);
	float n = three(noise_texture, p * 2.3, w).r;
	float fine = three(noise_texture, p * 17.0 + 0.31, w).r;
	float micro = three(noise_texture, p * 61.0 / size + 0.17, w).r;
	float age = clamp(max(part_worn, base_age), 0.0, 1.0);
	vec3 col = kind == PAINT ? paint_color : v_color.rgb;
	float rough = v_color.a;
	float metal = v_shape.x;
	float height = 0.0;
	float gloss = 0.0;
	// arêtes : la courbure trahit les bords des pièces, que l'usage polit
	float bend = length(fwidth(facing)) / max(length(fwidth(p)), 1e-6);
	float worn_edge = smoothstep(110.0, 420.0, bend) * v_wear.w * close * smoothstep(0.25, 0.75, fine + age * 0.3) * float(!cabin);
	vec3 lit = vec3(0.0);

	if (kind == UNI) {
		col *= 0.92 + 0.16 * fine;
		height = micro * 0.00010 * relief;
		rough += (micro - 0.5) * 0.12 * relief;
	} else if (kind == CAST) {
		// moulage au sable : grain, petites cuvettes, teinte irrégulière
		float pits = smoothstep(0.62, 0.80, micro);
		col *= (0.80 + 0.26 * fine + 0.14 * n) * (1.0 - 0.28 * pits);
		height = (micro * 0.00034 + fine * 0.00050 - pits * 0.00016) * relief;
		rough += (fine - 0.5) * 0.18 + pits * 0.12;
	} else if (kind == RUBBER) {
		col *= 0.86 + 0.3 * fine;
		height = micro * 0.00012 * relief;
		rough += (n - 0.5) * 0.20;
	} else if (kind == HEAT) {
		float t = clamp(UV.x + (n - 0.5) * 0.42 + (fine - 0.5) * 0.12, 0.0, 1.0);
		vec3 blued = temper(t);
		col = mix(col * (0.75 + 0.5 * fine), blued * mix(0.75, 1.15, fine), metal > 0.8 ? 0.85 : 0.42);
		height = micro * 0.00030 * relief;
		rough += (fine - 0.5) * 0.22 + 0.10 * ramp(t, 0.75, 1.0);
	} else if (kind == TANK) {
		// plastique laiteux : le liquide se voit au travers, le haut jaunit avec l'âge
		float level = (UV.y - 0.5) * 0.25;
		int fluid = int(UV.x * 4.0 + 0.5);
		vec3 liquid = fluid == 0 ? vec3(0.20, 0.42, 0.10) : (fluid == 1 ? vec3(0.07, 0.24, 0.52) : vec3(0.50, 0.30, 0.06));
		col = mix(col, col * vec3(0.92, 0.74, 0.42), age * (0.35 + 0.5 * n));
		float under = smoothstep(0.0012, -0.0012, level);
		col = mix(col, liquid * (0.55 + 0.45 * col), under * 0.72);
		col *= 1.0 - 0.35 * exp(-abs(level) * 900.0);
		BACKLIGHT = col * 0.35;
	} else if (kind == FINS) {
		// faisceau de radiateur : tubes plats horizontaux, ailettes en accordéon entre eux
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
		float scuff = smoothstep(0.62, 0.86, fine * 0.6 + micro * 0.4 + age * 0.22);
		col = mix(print.rgb, vec3(0.55, 0.54, 0.50), scuff * 0.55);
		rough = mix(0.34, 0.7, scuff);
	} else if (kind == BELT) {
		float along = UV.x + engine_motion.x * crank_radius;
		float seen = 1.0 - engine_state.x;
		float notch = smoothstep(0.30, 0.45, abs(fract(along / 0.0085) - 0.5));
		float print = step(0.93, fract(along / 0.16)) * step(0.3, UV.y) * step(UV.y, 0.7);
		col *= 1.0 - 0.35 * notch * seen;
		col = mix(col, vec3(0.42, 0.42, 0.40), print * 0.5 * seen);
		col = mix(col, col * 1.8, smoothstep(0.6, 0.9, fine) * age);
		height = notch * 0.0005 * seen;
	} else if (kind == QUILT) {
		// matelas isolant : piqûres en losange, fibres
		vec2 q = vec2(p.x + p.z, p.y - 0.25 * p.z) / 0.062;
		vec2 grid = abs(fract(vec2(q.x + q.y, q.x - q.y)) - 0.5);
		float seam = 1.0 - smoothstep(0.0, 0.10, 0.5 - max(grid.x, grid.y));
		col *= (0.70 + 0.6 * micro) * (1.0 - 0.45 * seam);
		height = (1.0 - seam) * 0.0045 * relief + micro * 0.0006;
		rough += (micro - 0.5) * 0.1;
	} else if (kind == BRAID) {
		vec2 q = vec2(UV.x / 0.0052, UV.y * 9.0);
		vec2 cross_ = fract(vec2(q.x + q.y, q.x - q.y));
		float strand = max(sin(cross_.x * PI), sin(cross_.y * PI));
		float seen = 1.0 - smoothstep(0.3, 0.9, fwidth(q.x));
		col *= mix(0.72, 0.35 + 0.75 * strand, seen);
		height = strand * 0.0005 * seen;
	} else if (kind == PAINT) {
		// tôle peinte sans vernis : voile d'apprêt, léger grain
		col *= 0.80 + 0.12 * n + 0.10 * fine;
		height = (n * 0.0010 + fine * 0.00016 + micro * 0.00004) * relief;
		rough += (n - 0.5) * 0.12;
		gloss = 0.35;
	} else if (kind == CRACKLE) {
		// peinture craquelée des cache-culbuteurs
		float a = abs(micro - 0.5) * 2.0;
		float b = abs(three(noise_texture, p * 43.0 + 0.7, w).r - 0.5) * 2.0;
		float vein = smoothstep(0.05, 0.34, min(a, b));
		col *= 0.70 + 0.40 * vein;
		height = vein * 0.00026 * relief;
		rough += 0.10 * (1.0 - vein);
	} else if (kind == FABRIC) {
		// tissu : fil visible de près, velours plus clair en lumière rasante, plis cousus au milieu des sièges
		bool seat = v_wear.x > 0.5;
		vec2 q = w.x > 0.6 ? vec2(p.z, p.y) : vec2(p.x, p.z + p.y);
		col = seat ? seat_color : col;
		if (seat && motif == 6) {
			float crease = abs(micro - 0.5) * 2.0;
			col *= 0.78 + 0.26 * smoothstep(0.0, 0.3, crease) + 0.10 * n;
			height = smoothstep(0.0, 0.3, crease) * 0.00022;
			rough = mix(0.46, 0.34, age * n) + 0.14 * (1.0 - smoothstep(0.0, 0.3, crease));
		} else {
			col = seat && size > 1.5 ? woven(q, col) : col;
			float seen = 1.0 - smoothstep(0.25, 0.8, max(fwidth(q.x), fwidth(q.y)) / 0.0026);
			vec2 knit = abs(fract(q / 0.0026 + vec2(0.0, step(0.5, fract(q.x / 0.0052)) * 0.5)) - 0.5) * 2.0;
			float thread = 1.0 - max(knit.x, knit.y);
			col *= mix(1.0, 0.62 + 0.95 * thread, seen) * (0.82 + 0.36 * fine);
			height = thread * 0.00030 * seen * relief;
			float graze = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
			col = mix(col, col * 1.7 + 0.010, graze * 0.7);
		}
		if (seat && size > 1.5) {
			float fold = smoothstep(0.78, 1.0, abs(fract(q.y / (motif == 5 ? 0.026 : 0.084)) - 0.5) * 2.0);
			height -= fold * fold * 0.0040;
			col *= 1.0 - 0.45 * smoothstep(0.6, 1.0, fold);
		}
		if (seat) {
			// assise fatiguée : trame usée et auréoles
			col = mix(col, col * vec3(0.72, 0.64, 0.52), smoothstep(0.45, 0.75, n) * age * 0.8);
		}
	} else if (kind == LEATHER) {
		// grain des plastiques et du cuir ; les mains lustrent volant et poignées
		float a = abs(micro - 0.5) * 2.0;
		float b = abs(three(noise_texture, p * 47.0 / size + 0.7, w).r - 0.5) * 2.0;
		float vein = smoothstep(0.0, 0.28, min(a, b));
		col *= (0.78 + 0.26 * vein) * (0.92 + 0.16 * n);
		height = vein * 0.00016 * relief;
		rough += 0.12 * (1.0 - vein);
		rough = mix(rough, 0.24, v_wear.w * smoothstep(0.12, 0.7, age) * smoothstep(0.30, 0.65, n * 0.5 + fine * 0.5) * 0.75);
	} else if (kind == CARPET) {
		// deux semis de boucles de tailles et de sens différents : aucun carrelage visible
		float tuft = three(noise_texture, p.zxy * 37.0 + 0.5, w.zxy).r;
		float pile = three(noise_texture, (p.yzx + p.zxy * 0.4) * 21.0, w.yzx).r;
		col *= (0.36 + 0.40 * micro + 0.45 * tuft + 0.40 * pile) * (0.85 + 0.3 * n);
		height = (tuft + pile) * 0.0008 * relief;
	} else if (kind == GLOW) {
		// façades imprimées : de nuit, seuls les repères s'éclairent
		vec4 print = texture(dials, UV);
		col = print.rgb;
		float hue = max(col.r, max(col.g, col.b)) - min(col.r, min(col.g, col.b));
		lit = mix(night_color * dot(col, vec3(0.45)), col, smoothstep(0.15, 0.45, hue)) * print.a;
		rough += (fine - 0.5) * 0.08;
	} else if (kind == WOOD) {
		float along = three(noise_texture, vec3(p.x * 0.9, p.y * 15.0, p.z * 15.0), w).r;
		float vein = 0.5 + 0.5 * sin((n * 5.0 + along * 3.5 + p.y * 60.0) * 3.0);
		col *= 0.40 + 1.1 * (vein * 0.55 + along * 0.45);
		gloss = 1.0;
	}
	col = mix(col, metal > 0.5 ? col * 1.35 + 0.05 : vec3(0.36, 0.355, 0.345), worn_edge * 0.65);
	metal = mix(metal, 0.9, worn_edge * step(0.02, v_wear.w) * 0.5);
	rough = mix(rough, 0.30, worn_edge * 0.6);

	float rust = 0.0;
	float seep = 0.0;
	float hollow = 1.0 - shade;
	if (cabin && torn > 0.01 && v_wear.x > 0.5) {
		// déchirures : la mousse jaunie sort du tissu
		vec4 tear = three(corrosion, p * 1.9 + 0.7, w);
		float gap = tear.r + (n - 0.5) * 0.35 - (1.06 - torn * 0.44);
		float foam = smoothstep(0.0, 0.012, gap);
		col = mix(col, vec3(0.38, 0.29, 0.13) * (0.55 + 0.7 * tear.g), foam);
		col *= 1.0 - 0.7 * smoothstep(-0.03, 0.0, gap) * (1.0 - foam);
		height -= foam * 0.002;
		rough = mix(rough, 0.95, foam);
	}
	if (!cabin) {
		// --- rouille : par plaques, d'abord dans les creux et sur les arêtes nues
		float pitted = three(corrosion, p * 2.1 + 0.15, w).r * 0.62 + n * 0.30 + (1.0 - shade) * 0.12;
		float line = 1.03 - age * 0.62;
		rust = smoothstep(line, line + 0.05, pitted) * v_wear.x;
		vec3 rust_col = three(rust_texture, p * 1.9, w).rgb * mix(0.55, 1.1, fine);
		col = mix(col, col * vec3(0.74, 0.55, 0.40), smoothstep(line - 0.18, line, pitted) * v_wear.x * 0.8);
		col = mix(col, rust_col, rust);
		metal *= 1.0 - rust;
		rough = mix(rough, 0.92, rust);
		height += rust * 0.0004;
		// aluminium terni : voile gris, piqûres farineuses
		float chalk = metal * (1.0 - v_wear.x) * age;
		col = mix(col, vec3(dot(col, vec3(0.33))) * vec3(0.66, 0.65, 0.62), chalk * 0.55);
		col = mix(col, vec3(0.42, 0.41, 0.38), chalk * smoothstep(0.60, 0.80, pitted) * 0.6);
		rough = mix(rough, 0.72, chalk * 0.6);

		// --- huile : elle suinte sous les plans de joint, coule en traînées et reste brillante
		float run = three(noise_texture, vec3(p.x * 13.0, p.y * 1.7, p.z * 13.0) + 0.5, w).r;
		seep = smoothstep(0.88 - age * 0.62, 1.02 - age * 0.40, run * 0.45 + hollow * 0.62 + n * 0.28) * v_wear.z;
		seep *= mix(0.55, 1.0, held) * (0.35 + 0.65 * smoothstep(0.6, -0.4, facing.y));
		col = mix(col, vec3(0.020, 0.015, 0.010), seep * 0.82);
		rough = mix(rough, 0.30 + 0.35 * fine, seep * 0.75);
		metal *= 1.0 - seep * 0.7;
	}
	// --- poussière : collée partout où c'est gras ou horizontal
	float lie = smoothstep(0.10, 0.95, facing.y + (n - 0.5) * 0.7);
	float dust = clamp(lie * (0.25 + 1.0 * age) + hollow * 0.55 * age + (fine - 0.5) * 0.25 * age, 0.0, 1.0) * v_wear.y * (1.0 - seep * 0.6);
	dust *= smoothstep(0.0, 0.25, age);
	col = mix(col, vec3(0.175, 0.145, 0.105) * (0.65 + 0.6 * fine), dust * 0.62);
	metal *= 1.0 - dust * 0.8;
	rough = mix(rough, 0.95, dust * 0.75);

	if (panel_growth > 0.01) {
		vec3 lawn = three(moss_texture, p * 3.1, w).rgb;
		float tuft = dot(lawn, vec3(1.4));
		float wet = smoothstep(-0.05, 0.75, facing.y) * 0.34 + hollow * 0.40 + n * 0.44 + (fine - 0.5) * 0.10;
		float edge = 1.02 - 0.40 * panel_growth;
		float moss = smoothstep(edge, edge + 0.055, wet + tuft * 0.06);
		float algae = smoothstep(edge - 0.36, edge, wet) * (1.0 - moss) * panel_growth;
		col = mix(col, vec3(0.062, 0.078, 0.028) * (0.6 + 0.9 * fine), algae * 0.65);
		col = mix(col, lawn * mix(0.55, 1.05, tuft), moss);
		metal *= (1.0 - moss) * (1.0 - algae * 0.7);
		rough = mix(rough, 1.0, max(moss, algae * 0.6));
		height = mix(height, 0.0020 + tuft * 0.0055, moss);
		gloss *= 1.0 - moss;
	}
	if (panel_burnt > 0.001) {
		if (v_shape.x > 0.3 || kind == PAINT || kind == CRACKLE) {
			float shine = 1.0;
			burn_metal(p, facing, three(corrosion, p * 1.25 + 0.3, w), n, fine, col, rough, shine, metal, height);
			gloss *= shine;
		} else if (!burn_soft(p, facing, n, fine, col, rough)) {
			discard;
		}
	}
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = 0.5 * mix(0.35, 1.0, shade);
	CLEARCOAT = gloss * (1.0 - dust) * (1.0 - rust) * (1.0 - seep);
	CLEARCOAT_ROUGHNESS = 0.35;
	NORMAL = mix(NORMAL, bump(NORMAL, VERTEX, height), close);
	EMISSION = lit * (0.05 + 2.8 * dash_light) * (1.0 - smoothstep(0.2, 0.5, panel_burnt));
	AO = shade;
	AO_LIGHT_AFFECT = 0.55;
}
