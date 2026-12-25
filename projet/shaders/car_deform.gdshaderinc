// Commun à toutes les matières d'une voiture : tôle froissée par les chocs, relief fin, pluie.
// Les chocs sont rangés dans le repère de la voiture ; part_offset y replace la pièce.
uniform int impact_count = 0;
uniform vec4 impact_pos[12];      // point du choc, rayon
uniform vec4 impact_dir[12];      // sens d'enfoncement, profondeur (m)
uniform vec2 impact_rub[12];      // tôle râpée par le bitume ou un mur : force (0 à 1), sens de la glissade vu de dessus
uniform float impact_wide[12];    // demi-largeur de l'obstacle (m) : un mur écrase tout l'avant, un poteau creuse un V
uniform sampler2D dent_texture : filter_linear_mipmap, repeat_enable;   // froisse.png : pente (RG), hauteur, arête vive
#ifdef DESSOUS
uniform float tuck = 0.0;
#endif
instance uniform vec3 part_offset : instance_index(0) = vec3(0.0);
instance uniform float part_dent : instance_index(1) = 1.0;   // 0 : pièce neuve, 1 : pièce d'origine du choc
instance uniform vec4 part_fold : instance_index(7) = vec4(0.0);   // capot ou coffre plié : hauteur du pli, z avant, z arrière
uniform vec4 wheel_zone = vec4(0.0);     // roues : z avant, z arrière, hauteur, rayon
uniform float wheel_face = 9.0;          // face extérieure des pneus
global uniform float wetness;
global uniform vec3 ground_light;           // clarté du sol alentour (météo) : la photo du ciel n'a pas de sol éclairé

varying vec3 car_pos;
varying vec3 car_nor;

// Part d'un choc ressentie en p : la tôle s'écrase au contact, puis la compression s'épuise en profondeur.
// spread : élargit la zone, pour les grandes plaques du dessous qui doivent reculer au moins autant que la tôle voisine.
float crush(vec3 p, int i, float spread, out float along) {
	vec3 r = p - impact_pos[i].xyz;
	vec3 way = impact_dir[i].xyz;
	along = dot(r, way);
	r -= way * along;
	vec3 side = vec3(way.z, 0.0, -way.x);
	r -= side * clamp(dot(r, side), -impact_wide[i] - spread, impact_wide[i] + spread);
	float across = length(r) / impact_pos[i].w;
	if (across >= 1.0) {
		return 0.0;
	}
	float reach = 0.24 + impact_dir[i].w * 2.6;
	float f = 1.0 - across * across;
	return f * f * (1.0 - smoothstep(0.0, reach, along)) * (1.0 - smoothstep(0.25, 0.6, -along));
}

vec3 crumple(vec3 p, float spread, out float press) {
	vec3 d = vec3(0.0);
	press = 0.0;                             // force de l'écrasement ici, de 0 à 1
	for (int i = 0; i < impact_count; i++) {
		float along;
		float f = crush(p, i, spread, along);
		if (f > 0.001) {
			float depth = impact_dir[i].w;
			press = max(press, f * smoothstep(0.015, 0.07, depth) * part_dent);
			// plis d'accordéon en travers du choc, cassés par un relief irrégulier
			vec2 uv = p.zy * 0.62 + p.xx * vec2(0.31, 0.47) + float(i) * 0.37;
			float rough = textureLod(dent_texture, uv, 3.5).b - 0.5;
			float wave = abs(fract((along + rough * 0.10) * 5.2 + float(i) * 0.31) - 0.5) * 2.0 - 0.5;
			// second réseau de plis, en biais : la tôle flambe en losanges
			float slant = abs(fract(dot(p, vec3(2.4, 2.9, 0.8)) + rough * 0.30 + float(i) * 0.17) - 0.5) * 2.0 - 0.5;
			float ends = smoothstep(0.45, 0.85, abs(impact_dir[i].z));
			float buckle = clamp(depth * 1.1, 0.0, 0.17) * f;
			d += impact_dir[i].xyz * depth * f * (1.0 + 0.55 * rough);
			// Les plis ne dépendent que de l'endroit, jamais du sens de la surface : la tôle, sa doublure,
			// les baguettes et les optiques bougent ensemble, et rien ne perce au travers.
			d += impact_dir[i].xyz * buckle * mix(0.12 * wave + 0.26 * slant + 0.40 * rough, 0.30 * wave - 0.42 * slant + 0.40 * rough, ends);
			d.y += buckle * ends * (0.44 * wave + 0.34 * slant + 0.42 * rough);
			d.x += buckle * ends * clamp(p.x * 2.0, -1.0, 1.0) * (0.22 + 0.34 * wave - 0.30 * slant);
		}
	}
	d *= part_dent;
	if (impact_count > 0 && abs(p.x) > wheel_face - 0.02) {
		// la roue résiste : la tôle se plaque contre elle au lieu de la traverser
		vec3 q = p + d;
		float dz = min(abs(q.z - wheel_zone.x), abs(q.z - wheel_zone.y));
		float over = 1.0 - smoothstep(wheel_zone.w * 0.98, wheel_zone.w * 1.16, length(vec2(dz, q.y - wheel_zone.z)));
		float x = abs(q.x);
		x = mix(x, max(x, min(abs(p.x), wheel_face + 0.012)), over);
		d.x = sign(p.x) * x - p.x;
	}
	if (part_fold.x > 0.001) {
		// capot plié en V renversé
		float t = (p.z - part_fold.y) / (part_fold.z - part_fold.y);
		float ridge = 0.47 + 0.05 * sin(p.x * 4.0 + 1.0) + 0.02 * sin(p.x * 13.0);
		float up = t < ridge ? t / ridge : (1.0 - t) / (1.0 - ridge);
		up = clamp(up, 0.0, 1.0);
		d.y += part_fold.x * (up * 0.75 + up * up * 0.25) * (1.0 - 0.35 * abs(p.x));
		press = max(press, clamp(part_fold.x * 5.0, 0.0, 1.0));
	}
	return d;
}

// Déplace le sommet et recalcule la normale de la tôle froissée.
void deform(inout vec3 vertex, inout vec3 normal, vec3 where) {
	if ((impact_count == 0 || part_dent < 0.01) && part_fold.x < 0.001) {
		return;
	}
	vec3 n0 = normalize(normal);
	vec3 a = normalize(cross(n0, abs(n0.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 b = cross(n0, a);
	const float e = 0.014;
	float press;
	float unused;
#ifdef DESSOUS
	float spread = n0.y < -0.7 ? 0.24 : 0.0;
#else
	const float spread = 0.0;
#endif
	vec3 p0 = crumple(where, spread, press);
	if (part_fold.x < 0.001 && dot(p0, p0) < 1e-9) {
		return;                  // loin de tout choc : inutile de recalculer la normale
	}
	vec3 pa = a * e + crumple(where + a * e, spread, unused) - p0;
	vec3 pb = b * e + crumple(where + b * e, spread, unused) - p0;
	vec3 n = normalize(cross(pa, pb));
	normal = dot(n, n0) < 0.0 ? -n : n;
	// La doublure d'un panneau a de plus grandes facettes que sa tôle : on soulève un peu la tôle et ce qu'elle porte.
	// Les dessous (doublures, plancher) ne bougent pas, sinon ils dépasseraient sous la caisse.
	vertex += p0 + n0 * mix(0.020, 0.036, max(n0.y, 0.0)) * smoothstep(-0.75, -0.15, n0.y) * press;
#ifdef DESSOUS
	vertex.xz -= normalize(where.xz / vec2(0.8, 2.1) + vec2(1e-4)) * tuck * press;   // plancher et tapis rentrent sous la tôle
#endif
}

// Force des chocs autour d'un point : 1 au centre, 0 au bord. « crumpled » : part de tôle chiffonnée,
// forte à l'avant et à l'arrière qui s'écrasent en accordéon, faible sur un flanc qui se creuse d'un bloc.
// rub : tôle râpée à cet endroit (force, sens).
float hit(vec3 p, out float crumpled, out vec2 rub) {
	float h = 0.0;
	crumpled = 0.0;
	rub = vec2(0.0);
	for (int i = 0; i < impact_count; i++) {
		float along;
		float force = crush(p, i, 0.0, along);
		float worn = smoothstep(0.0, 0.35, force) * impact_rub[i].x * smoothstep(0.0, 0.12, part_dent);
		rub = worn > rub.x ? vec2(worn, impact_rub[i].y) : rub;
		float f = smoothstep(0.02, 0.62, force) * clamp(impact_dir[i].w * 6.5, 0.0, 1.0);
		h = max(h, f);
		crumpled = max(crumpled, f * f * (0.16 + 0.84 * smoothstep(0.45, 0.85, abs(impact_dir[i].z))));
	}
	h *= part_dent;
	crumpled *= part_dent;
	if (part_fold.x > 0.001) {
		// sur un capot plié, la peinture craque le long du pli ; ailleurs elle est seulement gondolée
		float t = (p.z - part_fold.y) / (part_fold.z - part_fold.y);
		float ridge = 0.47 + 0.05 * sin(p.x * 4.0 + 1.0) + 0.02 * sin(p.x * 13.0);
		h = max(h, clamp(part_fold.x * 2.6, 0.0, 0.55) * (0.22 + 0.78 * exp(-pow((t - ridge) / 0.035, 2.0))));
	}
	return h;
}

vec3 axis_weights(vec3 n) {
	vec3 w = abs(n);
	w = w * w * w;
	return w / max(w.x + w.y + w.z, 1e-5);
}

// Une image projetée selon les trois axes de la voiture.
#define three(t, p, w) (texture(t, (p).zy) * (w).x + texture(t, (p).xz) * (w).y + texture(t, (p).xy) * (w).z)

// Facettes de la tôle froissée : pente dans le repère de la voiture, et arêtes vives dans .a
vec4 facets(vec3 p, vec3 w) {
	vec4 a = texture(dent_texture, p.zy);
	vec4 b = texture(dent_texture, p.xz);
	vec4 c = texture(dent_texture, p.xy);
	vec3 slope = vec3(0.0, a.g - 0.5, a.r - 0.5) * w.x + vec3(b.r - 0.5, 0.0, b.g - 0.5) * w.y + vec3(c.r - 0.5, c.g - 0.5, 0.0) * w.z;
	return vec4(slope * 16.0, a.a * w.x + b.a * w.y + c.a * w.z);
}

// Les mêmes pentes, adoucies : grands creux d'une tôle enfoncée.
vec3 hollows(vec3 p, vec3 w) {
	vec2 a = texture(dent_texture, p.zy, 3.0).rg - 0.5;
	vec2 b = texture(dent_texture, p.xz, 3.0).rg - 0.5;
	vec2 c = texture(dent_texture, p.xy, 3.0).rg - 0.5;
	return (vec3(0.0, a.g, a.r) * w.x + vec3(b.r, 0.0, b.g) * w.y + vec3(c.r, c.g, 0.0) * w.z) * 16.0;
}

// Relief fin tiré d'une hauteur en mètres (sans dépliage de texture).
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

// Part du sol vue par une surface mate tournée vers n (repère du monde).
float ground_fill(vec3 n) {
	return 0.55 - 0.55 * n.y;
}

// Reflet du sol dans une surface lisse. v : vers l'œil, high : hauteur au-dessus du sol, wave : ondulation du vernis.
// Au pied de la voiture le sol est à l'ombre ; une ligne sombre (arbres, murs) le sépare du ciel.
float ground_mirror(vec3 v, vec3 n, float high, float wave) {
	float dive = -reflect(-v, n).y + wave;
	float reach = max(high, 0.05) / max(dive, 0.02);
	return smoothstep(0.035, 0.11, dive) * mix(0.25, 1.0, smoothstep(0.5, 2.6, reach));
}
