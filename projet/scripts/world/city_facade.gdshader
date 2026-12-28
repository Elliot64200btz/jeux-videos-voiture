shader_type spatial;
render_mode diffuse_burley;
// Façades de Grandval. Un immeuble n'est fait que de quelques grands murs plats : les fenêtres en retrait, les châssis,
// les joints, les vitrines et les pièces derrière les vitres sont calculés ici, en suivant le regard dans l'épaisseur du mur.
// UV = mètres depuis le bas à gauche ; UV2 = taille du mur ; COLOR = teinte, et numéro de l'immeuble ;
// CUSTOM0 = (style, largeur d'une travée, hauteur d'un étage, hauteur du rez-de-chaussée).

uniform sampler2DArray diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray nor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D homes : source_color, filter_linear_mipmap, repeat_disable;     // 8 pièces habitées de jour, puis le soir
uniform sampler2D works : source_color, filter_linear_mipmap, repeat_disable;     // 4 bureaux et 4 boutiques, pareil
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float evening = 0.0;                // les lampes se voient
uniform float late = 0.0;                   // 0 en soirée, 1 en pleine nuit
global uniform vec3 far_light;
global uniform float wetness;

varying vec3 at;
varying vec3 out_dir;
varying vec3 side;
varying flat vec4 plan;
varying flat vec4 tone;

const int STONE = 1;                        // pierre de taille, balcons filants
const int BRICK = 2;                        // brique et linteaux clairs
const int FLATS = 3;                        // habitat des années 70 : bandes d'enduit, baies larges
const int GRID = 4;                         // trame de béton
const int CURTAIN = 5;                      // mur de verre
const int RIBBON = 6;                       // bandeaux vitrés
const int FINS = 7;                         // lames verticales sombres

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_dir = normalize(mat3(MODEL_MATRIX) * NORMAL);
	side = normalize(cross(vec3(0.0, 1.0, 0.0), out_dir) + vec3(1e-6, 0.0, 0.0));
	plan = CUSTOM0;
	tone = COLOR;
	TANGENT = side;
	BINORMAL = vec3(0.0, 1.0, 0.0);
}

float hash1(float x) {
	return fract(sin(x * 127.1) * 43758.5453);
}

float hash3(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

// part couverte d'un pixel par une bande |x| < half
float band(float x, float half_size, float px) {
	return clamp((half_size - abs(x)) / px + 0.5, 0.0, 1.0);
}

float slot(vec2 q, vec2 half_size, float px) {
	return band(q.x, half_size.x, px) * band(q.y, half_size.y, px);
}

// point de la planche que l'on voit dans une pièce de taille « room », regard « ray » entrant au point « from »
vec2 look_in(vec3 room, vec3 from, vec3 ray, float flip) {
	vec3 reach = (sign(ray) * room - from) / (ray + vec3(1e-5));
	reach.z = room.z / ray.z;
	vec3 hit = from + ray * min(reach.x, min(reach.y, reach.z));
	return clamp(0.5 + 0.5 * vec2(hit.x * flip / room.x, -hit.y / room.y) * room.z / (room.z + hit.z), 0.012, 0.988);
}

void fragment() {
	int style = int(plan.x + 0.5);
	vec2 p = UV;
	vec2 foot = max(abs(dFdx(UV)), abs(dFdy(UV)));
	float px = clamp(max(foot.x, foot.y), 0.0005, 3.0);
	float seed = floor(tone.a * 255.0 + 0.5);
	vec3 v = normalize(at - CAMERA_POSITION_WORLD);
	vec3 ray = vec3(dot(v, side), v.y, max(0.05, -dot(v, out_dir)));

	// --- le mur --------------------------------------------------------------------------------------
	float layer = style == STONE ? 6.0 : (style == BRICK ? 7.0 : (style == FLATS ? 0.0 : 18.0));
	float span = style == STONE ? 1.6 : (style == BRICK ? 2.0 : (style == FLATS ? 4.0 : 2.0));
	vec3 grain = texture(diff, vec3(p / span * vec2(1.0, -1.0), layer)).rgb;
	vec3 fine = texture(nor, vec3(p / span * vec2(1.0, -1.0), layer)).rgb;
	float clouds = texture(noise, p * vec2(0.021, 0.013) + seed * 0.37).r;
	float streaks = texture(noise, vec2(p.x * 0.31, p.y * 0.012) + seed * 0.11).r;
	vec3 wall = grain * tone.rgb * (0.80 + 0.36 * clouds) * mix(1.0, 0.80, smoothstep(0.52, 0.82, streaks));
	wall *= mix(0.70, 1.0, smoothstep(0.0, 1.6, p.y));
	vec3 metal_tone = tone.rgb;
	float rough = clamp(fine.b, 0.4, 1.0);
	vec2 bend = fine.rg - 0.5;
	float shade = 1.0;

	// --- la trame --------------------------------------------------------------------------------------
	float base = plan.w;
	bool shop = p.y < base && base > 0.1;
	float columns = max(1.0, round(UV2.x / (shop ? max(plan.y * (plan.y < 2.2 ? 3.0 : (plan.y < 3.4 ? 2.0 : 1.0)), 3.0) : plan.y)));
	float wide = UV2.x / columns;
	float high = shop ? base : plan.z;
	float floors = floor((UV2.y - base) / plan.z + 0.02);
	float i = clamp(floor(p.x / wide), 0.0, columns - 1.0);
	float j = shop ? -1.0 : floor((p.y - base) / plan.z);
	bool blind = style == 0 || (!shop && j >= floors);
	vec2 q = vec2(p.x - (i + 0.5) * wide, shop ? p.y - base * 0.5 : p.y - base - (j + 0.5) * high);
	float id = hash3(vec3(i + 3.0, j + 7.0, seed + 11.0 + floor(out_dir.x * 2.0 + 2.5) * 5.0 + floor(out_dir.z * 2.0 + 2.5) * 23.0));
	float id2 = fract(id * 57.31);
	float id3 = fract(id * 311.7);

	// ouverture : demi-taille, centre, retrait, épaisseur du châssis, nombre de vantaux et de traverses
	vec2 hole = vec2(wide, high) * 0.5;
	vec2 middle = vec2(0.0);
	float deep = 0.18;
	float frame = 0.055;
	float leaves = 2.0;
	float rows = 1.0;
	vec3 frame_tone = vec3(0.60, 0.59, 0.56);
	float mirror = 0.10;
	vec3 glass_tone = vec3(0.02, 0.024, 0.026);
	if (shop) {
		hole = vec2(wide * 0.5 - 0.28, high * 0.5 - 0.62);
		middle = vec2(0.0, -0.32);
		deep = style >= CURTAIN ? 0.10 : 0.26;
		frame = 0.06;
		float shade_id = hash1(seed + floor(i / 2.0) * 3.0);
		frame_tone = shade_id < 0.3 ? vec3(0.035, 0.040, 0.045) : (shade_id < 0.5 ? vec3(0.05, 0.13, 0.10) : (shade_id < 0.7 ? vec3(0.16, 0.035, 0.03) : (shade_id < 0.85 ? vec3(0.04, 0.07, 0.15) : vec3(0.10, 0.075, 0.05))));
		if (style >= CURTAIN) {
			hole = vec2(wide * 0.5 - 0.06, high * 0.5 - 0.30);
			middle = vec2(0.0, -0.10);
			frame_tone = vec3(0.10, 0.105, 0.11);
		}
	} else if (style == STONE) {
		hole = vec2(0.58, high * 0.5 - (j < 0.5 || j > floors - 1.5 ? 0.42 : 0.36));
		middle = vec2(0.0, -0.08);
		deep = 0.30;
		rows = 3.0;
		frame_tone = vec3(0.66, 0.65, 0.61);
	} else if (style == BRICK) {
		hole = vec2(0.68, 0.88);
		middle = vec2(0.0, -0.02);
		deep = 0.20;
		rows = 2.0;
		frame_tone = hash1(seed) < 0.5 ? vec3(0.62, 0.61, 0.58) : vec3(0.06, 0.09, 0.08);
	} else if (style == FLATS) {
		hole = vec2(wide * 0.5 - 0.42, mod(i, 3.0) < 0.5 ? 1.08 : 0.72);
		middle = vec2(0.0, mod(i, 3.0) < 0.5 ? -0.14 : 0.20);
		deep = mod(i, 3.0) < 0.5 ? 0.9 : 0.14;
		frame = 0.05;
	} else if (style == GRID) {
		hole = vec2(wide * 0.5 - 0.30, high * 0.5 - 0.42);
		deep = 0.42;
		frame = 0.045;
		frame_tone = vec3(0.07, 0.075, 0.08);
		mirror = 0.24;
	} else if (style == CURTAIN) {
		hole = vec2(wide * 0.5 - 0.035, high * 0.5 - 0.035);
		deep = 0.045;
		frame = 0.02;
		leaves = 1.0;
		mirror = 0.46;
		frame_tone = vec3(0.24, 0.25, 0.26);
		glass_tone = tone.rgb;
	} else if (style == RIBBON) {
		hole = vec2(wide * 0.5 - 0.03, high * 0.5 - 0.62);
		middle = vec2(0.0, 0.10);
		deep = 0.12;
		frame = 0.02;
		leaves = 1.0;
		mirror = 0.36;
		frame_tone = vec3(0.13, 0.135, 0.14);
		glass_tone = vec3(0.05, 0.065, 0.075);
	} else if (style == FINS) {
		hole = vec2(wide * 0.5 - 0.13, high * 0.5 - 0.16);
		deep = 0.55;
		frame = 0.03;
		leaves = 1.0;
		mirror = 0.34;
		frame_tone = vec3(0.05, 0.05, 0.055);
		glass_tone = vec3(0.035, 0.040, 0.048);
	}
	vec2 o = q - middle;

	// --- habillage du mur -----------------------------------------------------------------------------------
	if (style == STONE && !blind) {
		float over = band(o.y - hole.y - 0.16, 0.09, px) * band(o.x, hole.x + 0.20, px);           // linteau et chambranle
		float jamb = slot(o, hole + vec2(0.14, 0.10), px);
		wall = mix(wall, wall * 1.16, max(over, jamb));
		shade *= 1.0 - 0.35 * band(o.y - hole.y - 0.05, 0.03, px) * band(o.x, hole.x + 0.2, px);
		float floor_line = band(q.y + high * 0.5 - 0.06, 0.07, px);
		wall = mix(wall, wall * 1.10, floor_line);
		shade *= 1.0 - 0.40 * band(q.y + high * 0.5 + 0.05, 0.05, px) - 0.30 * band(q.y - high * 0.5 + 0.03, 0.05, px);
	} else if (style == BRICK && !blind) {
		float trim = max(band(o.y - hole.y - 0.11, 0.11, px), band(o.y + hole.y + 0.07, 0.07, px)) * band(o.x, hole.x + 0.16, px);
		vec3 pale = texture(diff, vec3(p / 2.0, 18.0)).rgb * vec3(1.05, 1.0, 0.90) * 1.15;
		wall = mix(wall, pale, trim);
		wall = mix(wall, pale * 0.95, j < 0.5 ? band(q.y + high * 0.5 - 0.12, 0.12, px) : 0.0);
		shade *= 1.0 - 0.4 * band(o.y + hole.y + 0.17, 0.03, px) * band(o.x, hole.x + 0.16, px);
	} else if (style == FLATS && !blind) {
		float strip = band(q.y + high * 0.5, 0.16, px);
		wall = mix(wall, grain * vec3(0.62, 0.61, 0.58), strip);
		float fill = step(0.5, mod(i, 3.0)) * band(o.y, hole.y + 0.05, px) * (1.0 - band(o.x, hole.x, px));
		wall = mix(wall, grain * mix(tone.rgb * 0.35, vec3(0.30, 0.13, 0.05), step(0.5, hash1(seed + 4.0))), fill * 0.85);
	} else if (style >= GRID && !blind && !shop) {
		// joints entre panneaux
		float joint = max(band(abs(q.y) - high * 0.5, 0.012, px), style == GRID ? band(abs(q.x) - wide * 0.5, 0.012, px) : 0.0);
		wall *= 1.0 - 0.55 * joint * min(1.0, 0.024 / px);
	}
	if (style == RIBBON || style == FINS || style == CURTAIN) {
		// tôle laquée, pas de grain de béton
		vec3 sheet = metal_tone * (0.86 + 0.20 * clouds) * mix(0.8, 1.0, smoothstep(0.0, 3.0, p.y));
		if (style == CURTAIN) {
			sheet = frame_tone;
		}
		wall = blind || shop ? sheet * 0.8 : sheet;
		rough = 0.38;
		bend *= 0.1;
	}

	// enseigne au-dessus des vitrines
	float sign_glow = 0.0;
	if (shop && style < CURTAIN) {
		vec2 s = vec2(q.x, p.y - base + 0.36);
		float board = slot(s, vec2(wide * 0.5 - 0.10, 0.24), px);
		wall = mix(wall, frame_tone * 1.1, max(board, band(q.x, wide * 0.5 - 0.12, px) * step(p.y, base - 0.6)));
		shade *= 1.0 - 0.5 * band(s.y + 0.27, 0.04, px);
		rough = mix(rough, 0.45, board);
		sign_glow = board;
	}

	vec3 col = wall;
	vec3 glow = vec3(0.0);
	float metal = 0.0;
	vec3 n_side = vec3(0.0);
	float open = blind ? 0.0 : slot(o, hole, px);
	if (open > 0.001) {
		// le regard descend dans l'épaisseur du mur : tableau, appui ou linteau, sinon la vitre
		vec2 slope = ray.xy / ray.z;
		vec2 g = o + slope * deep;
		vec2 over = abs(g) - hole;
		vec3 c;
		vec3 e = vec3(0.0);
		float r = 0.05;
		float m = 0.0;
		if (over.x > 0.0 || over.y > 0.0) {
			float way = max(over.x / max(abs(slope.x), 1e-4), over.y / max(abs(slope.y), 1e-4)) ;
			float inward = clamp(1.0 - way / deep, 0.0, 1.0);
			bool jamb = over.x / max(abs(slope.x), 1e-4) > over.y / max(abs(slope.y), 1e-4);
			c = (style >= CURTAIN || shop ? frame_tone : wall) * mix(0.85, 0.45, inward) * (jamb ? 0.80 : (g.y > 0.0 ? 0.45 : 1.05));
			r = 0.7;
			n_side = jamb ? side * -sign(g.x) : vec3(0.0, -sign(g.y), 0.0);
		} else {
			// châssis
			float leaf_w = hole.x * 2.0 / leaves;
			float lx = abs(mod(g.x + hole.x, leaf_w) - leaf_w * 0.5);
			float pane = band(lx, leaf_w * 0.5 - frame, px) * band(g.y, hole.y - frame, px);
			if (rows > 1.5) {
				float step_y = (hole.y - frame) * 2.0 / rows;
				float bar = abs(mod(g.y + hole.y - frame + step_y * 0.5, step_y) - step_y * 0.5);
				pane *= 1.0 - band(bar, 0.014, px) * step(0.05, hole.y - frame - abs(g.y));
			}
			if (shop && style < CURTAIN) {
				pane *= 1.0 - band(g.y - hole.y + 0.55, 0.03, px);
				pane *= step(-hole.y + 0.42, g.y) * 0.0 + step(-hole.y + 0.38, g.y);              // soubassement
			}
			float spandrel = style == CURTAIN && !shop ? 1.0 - smoothstep(-px * 0.5, px * 0.5, g.y + hole.y - 0.72) : 0.0;
			// derrière la vitre : une pièce, sa lampe et ce qui cache un peu la vue (store, voilage)
			bool office = style >= GRID && !shop;
			float cell = i;
			vec3 room = vec3(1.9, high * 0.5, 3.6);
			vec3 from = vec3(g.x * min(1.0, 1.85 / hole.x), clamp(g.y + middle.y, -high * 0.5, high * 0.5), 0.0);
			float one = id;
			float kind = floor(id * 7.999);
			float lit = step(id2, mix(0.60, 0.16, late)) * 1.25;
			vec3 lamp = mix(vec3(1.0, 0.84, 0.62), vec3(1.0, 0.96, 0.90), id3);
			float day = 0.17;
			float idle = 0.0;
			if (shop) {
				room = vec3(wide * 0.5, base * 0.5, 5.5);
				from.x = g.x;
				kind = style >= CURTAIN && mod(i, 5.0) < 1.5 ? 3.0 : 4.0 + mod(seed * 3.0 + floor(i / 2.0) * 5.0 + floor(seed / 4.0), 4.0);
				lit = 1.15 * (1.0 - (kind == 6.0 ? 0.2 : 0.75) * late);                      // le restaurant ferme tard
				lamp = vec3(1.0);
				day = 0.36;
				idle = 0.16;
			} else if (office) {
				float bay = max(1.0, round(3.2 / wide));                                     // une pièce couvre plusieurs travées
				cell = floor(i / bay);
				room = vec3(wide * bay * 0.5, high * 0.5, 5.4);
				from.x = g.x + (i - cell * bay + 0.5) * wide - room.x;
				one = hash3(vec3(cell + 5.0, j + 3.0, seed + floor(out_dir.x * 3.0 + 4.5) * 7.0 + floor(out_dir.z * 3.0 + 4.5)));
				float whole = hash3(vec3(j + 9.0, seed + 2.0, 4.0));                          // plateau entier éteint ou allumé
				kind = floor(fract(one * 17.0) * 2.999);
				lit = 0.92 * step(one * 0.65 + whole * 0.35, mix(0.62, 0.13, late));
				lamp = mix(vec3(0.86, 0.95, 1.0), vec3(1.0, 0.86, 0.66), step(0.55, fract(one * 41.0)));
				day = 0.13;
				idle = 0.05 * lit;
			}
			vec2 uv = (vec2(mod(kind, 4.0), floor(kind / 4.0)) + look_in(room, from, ray, fract(one * 91.0) < 0.5 ? 1.0 : -1.0)) * 0.25;
			float lod = clamp(log2(px * 90.0), 0.0, 6.0);
			vec3 by_day;
			vec3 by_night;
			if (style >= GRID || shop) {
				by_day = textureLod(works, uv, lod).rgb;
				by_night = textureLod(works, uv + vec2(0.0, 0.5), lod).rgb;
			} else {
				by_day = textureLod(homes, uv, lod).rgb;
				by_night = textureLod(homes, uv + vec2(0.0, 0.5), lod).rgb;
			}
			vec3 inside = by_day * far_light * day + by_night * lamp * mix(idle, lit, evening);
			if (!shop) {
				float hang = (g.x + slope.x * 0.08) / hole.x;
				float blind_y = hole.y * (1.0 - 1.5 * fract(one * 7.0));
				float fold = office ? 0.86 + 0.14 * sin(g.y * 125.0) * clamp(1.0 - px * 30.0, 0.0, 1.0) : 0.72 + 0.28 * sin(hang * hole.x * 62.0 + seed) * clamp(1.0 - px * 20.0, 0.0, 1.0);
				float veil = office ? step(0.55, fract(one * 23.0)) * step(blind_y, g.y) * 0.92 : (id3 < 0.42 ? step(0.62, abs(hang)) : (id3 < 0.70 ? 0.72 : 0.0));
				vec3 linen = !office && id2 > 0.7 ? vec3(0.40, 0.20, 0.13) : vec3(0.56, 0.54, 0.50);
				inside = mix(inside, linen * fold * (far_light * 0.22 + lamp * vec3(1.0, 0.85, 0.65) * lit * evening * 0.45), veil);
			}
			c = mix(frame_tone, glass_tone, pane);
			c = mix(c, glass_tone * 1.4 + 0.01, spandrel * pane);
			float graze = pow(1.0 - ray.z, 4.0);
			e = inside * pane * (1.0 - spandrel) * (1.0 - mirror) * (1.0 - 0.75 * graze);
			r = mix(0.45, 0.035, pane);
			m = mirror * pane;
			// chaque vitre penche un peu : le ciel s'y casse d'un carreau à l'autre
			vec2 tip = (vec2(id, id2) - 0.5) * (style >= GRID ? 0.016 : 0.030);
			vec2 wave = vec2(texture(noise, p * 0.13 + id).r, texture(noise, p * 0.13 + id + 0.4).r) - 0.5;
			n_side = (side * (tip.x + wave.x * 0.022) + vec3(0.0, tip.y + wave.y * 0.022, 0.0)) * pane;
			c = mix(c * 0.72, c, smoothstep(0.0, 0.25, min(hole.y - g.y, hole.x - abs(g.x))));
		}
		col = mix(col, c, open);
		glow = e * open;
		rough = mix(rough, r, open);
		metal = m * open;
		bend *= 1.0 - open;
	}
	vec3 n = normalize(out_dir + n_side * open + side * bend.x * 0.9 + vec3(0.0, bend.y * 0.9, 0.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float soaked = wetness * (0.3 + 0.7 * smoothstep(5.0, 0.0, p.y)) * (1.0 - open);
	ALBEDO = mix(col, col * 0.66, soaked) * shade;
	EMISSION = glow + frame_tone * sign_glow * evening * (1.0 - 0.7 * late) * 0.35;
	ROUGHNESS = mix(rough, rough * 0.6, soaked);
	METALLIC = metal;
	SPECULAR = mix(0.35, 0.6, open);
	AO = shade;
}
