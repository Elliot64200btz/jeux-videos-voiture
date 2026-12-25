shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/car_deform.gdshaderinc"
#include "res://shaders/car_burnt.gdshaderinc"

// Peinture de carrosserie : vernis, paillettes, décors, vernis qui pèle, rouille qui écaille puis perce la tôle,
// mousse et algues des voitures abandonnées, rayures et peinture éclatée des chocs, crasse.
uniform vec4 paint_color : source_color = vec4(0.55, 0.03, 0.02, 1.0);
uniform vec4 second_color : source_color = vec4(0.9, 0.9, 0.9, 1.0);
uniform int stripes = 0;          // 0 aucune, 1 deux bandes, 2 bande basse, 3 bicolore, 4 bande décalée, 5 capot
uniform float metallic_flake = 0.3;
uniform float gloss = 1.0;        // 1 brillant, 0.35 satiné, 0 mat
uniform float age = 0.0;          // vernis brûlé par le soleil
uniform float dirt_amount : hint_range(0.0, 1.0) = 0.0;
uniform float belt_height = 0.9;
uniform float half_width = 0.8;
uniform float cabin = 99.0;       // vue du conducteur : derrière cette limite, la tôle est garnie de plastique
uniform vec3 rust_shift = vec3(0.0);   // chaque voiture rouille à sa façon
uniform sampler2D corrosion : filter_linear_mipmap_anisotropic, repeat_enable;   // R plaques, G piqûres, B coulures, A craquelures
uniform sampler2D rust_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform sampler2D scratch_texture : filter_linear_mipmap_anisotropic, repeat_enable;   // R entailles, G rayures du vernis, B traînées
uniform sampler2D livery : source_color, filter_linear_mipmap_anisotropic, repeat_disable;   // autocollants (livery.gd)
uniform float livery_on = 0.0;
uniform float car_length = 4.0;
instance uniform vec4 panel_color : source_color, instance_index(2) = vec4(0.0, 0.0, 0.0, 0.0);  // a > 0.5 : teinte propre à la pièce
instance uniform float panel_rust : instance_index(3) = 0.0;
instance uniform float panel_growth : instance_index(6) = 0.0;                                   // mousse et algues

varying float edge;
varying float shade;

void vertex() {
	edge = COLOR.r;
	shade = COLOR.g;
	car_pos = VERTEX + part_offset;
	car_nor = NORMAL;
	deform(VERTEX, NORMAL, car_pos);
}

float noise3(vec3 p, vec3 w) {
	return texture(noise_texture, p.zy).r * w.x + texture(noise_texture, p.xz).r * w.y + texture(noise_texture, p.xy).r * w.z;
}

// Autocollants : flancs vus de côté, capot, toit et coffre vus de dessus. Même découpage que dans livery.gd.
vec4 sticker(vec3 p, vec3 n, vec3 dx, vec3 dy) {
	float u = p.z / car_length + 0.5;
	if (abs(n.x) > n.y * 0.9) {
		float v = (1.45 - p.y) / 1.30;
		float keep = step(0.004, v) * step(v, 0.996) * smoothstep(0.30, 0.38, abs(n.x));
		vec2 at = n.x > 0.0 ? vec2(1.0 - u, 0.3 + v * 0.3) : vec2(u, v * 0.3);
		return textureGrad(livery, at, vec2(dx.z / car_length, dx.y * 0.2308), vec2(dy.z / car_length, dy.y * 0.2308)) * keep;
	}
	float v = 0.5 - 0.5 * p.x / half_width;
	float keep = step(0.004, v) * step(v, 0.996) * smoothstep(0.24, 0.32, n.y);
	float k = 0.2 / half_width;
	return textureGrad(livery, vec2(u, 0.6 + v * 0.4), vec2(dx.z / car_length, dx.x * k), vec2(dy.z / car_length, dy.x * k)) * keep;
}

void fragment() {
	vec3 p = car_pos;
	vec3 facing = normalize(car_nor);
	vec3 w = axis_weights(facing);
	float n1 = noise3(p * 0.55 + 0.13 + rust_shift, w);
	float n2 = noise3(p * 2.3 + 0.41 + rust_shift, w);
	float n3 = noise3(p * 7.0, w);
	float near = 1.0 - smoothstep(1.5, 5.0, length(VERTEX));
	float close = 1.0 - smoothstep(4.0, 13.0, length(VERTEX));

	vec3 base = paint_color.rgb;
	float ax = abs(p.x);
	float s = 0.0;
	if (stripes == 1) {
		s = smoothstep(0.052, 0.055, ax) * (1.0 - smoothstep(0.215, 0.218, ax)) * step(0.35, w.y + w.z * 0.8);
	} else if (stripes == 2) {
		float z = p.y - belt_height * 0.40;
		s = (1.0 - smoothstep(0.050, 0.053, abs(z))) * step(0.5, w.x);
		s = max(s, (1.0 - smoothstep(0.008, 0.010, abs(z - 0.075))) * step(0.5, w.x));
	} else if (stripes == 3) {
		s = smoothstep(-0.002, 0.002, belt_height * 0.62 - p.y);
	} else if (stripes == 4) {
		float x = p.x - half_width * 0.42;
		s = (1.0 - smoothstep(0.105, 0.108, abs(x))) * step(0.35, w.y + w.z * 0.8);
		s = max(s, (1.0 - smoothstep(0.010, 0.012, abs(x + 0.145))) * step(0.35, w.y + w.z * 0.8));
	} else if (stripes == 5) {
		s = step(p.z, -0.75) * step(0.4, w.y) * (1.0 - smoothstep(half_width * 0.72, half_width * 0.725, ax));
	}
	base = mix(base, second_color.rgb, s);
	base = panel_color.a > 0.5 ? panel_color.rgb : base;
	float vinyl = 0.0;
	if (livery_on > 0.5) {
		vec4 film = sticker(p, facing, dFdx(p), dFdy(p)) * (panel_color.a > 0.5 ? 0.0 : 1.0);
		base = base * (1.0 - film.a) + film.rgb;
		vinyl = film.a;
	}

	float height = 0.0;               // relief fin, en mètres
	float rust_mask = 0.0;
	float primer = 0.0;
	float stain = 0.0;
	float streak = 0.0;
	float burnt = 0.0;
	float crackle = 0.0;
	float open = 0.0;                 // trou percé par la corrosion
	vec3 rust = vec3(0.0);
	float low = smoothstep(0.62, 0.18, p.y);
	vec4 cor = vec4(0.5, 0.5, 0.5, 0.0);
	if (panel_rust > 0.004 || age > 0.02) {
		vec3 q = p * 0.82 + rust_shift;
		cor = three(corrosion, q, w);
	}
	if (age > 0.02) {
		// vernis passé : il blanchit au soleil, puis pèle par plaques aux bords francs
		float sun = n1 * 0.52 + n2 * 0.16 + (1.0 - cor.r) * 0.18 + w.y * 0.20;
		burnt = smoothstep(0.80 - age * 0.34, 0.98 - age * 0.34, sun) * 0.45;
		float peel = smoothstep(0.0, 0.012, sun - (0.92 - age * 0.30));
		crackle = cor.a * smoothstep(-0.10, 0.0, sun - (0.92 - age * 0.30)) * (1.0 - peel);
		burnt = max(burnt, peel);
		height += (1.0 - peel) * 0.00022 * smoothstep(0.02, 0.0, abs(sun - (0.92 - age * 0.30))) - crackle * 0.0002;
		float grey = dot(base, vec3(0.3, 0.59, 0.11));
		base = mix(base, mix(vec3(grey), base, 0.72) * 1.05 + 0.030, burnt * 0.75);
		base = mix(base, base * 1.12 + 0.05, crackle * 0.5 * close);
	}
	if (panel_rust > 0.004) {
		// la rouille part des bords et des bas de caisse, puis gagne la tôle par grandes plaques
		float seed = edge * 0.27 + low * 0.17 + cor.r * 0.56 + n1 * 0.36 + (n2 - 0.5) * 0.10 + (cor.g - 0.5) * 0.045;
		float limit = 1.17 - 0.68 * pow(panel_rust, 0.85);
		float d = seed - limit;
		float aa = clamp(fwidth(seed) * 0.7, 0.002, 0.03);
		rust_mask = smoothstep(-aa, aa, d);
		primer = smoothstep(-0.032 - aa, -0.032 + aa, d + (cor.g - 0.5) * 0.030) * (1.0 - rust_mask);
		stain = smoothstep(-0.20, 0.0, d) * (1.0 - rust_mask);
		float blister = smoothstep(-0.13, -0.05, d) * (1.0 - smoothstep(-0.045, -0.02, d)) * smoothstep(0.45, 0.75, cor.g);
		// coulures : la rouille d'au-dessus déteint vers le bas
		vec2 side = w.x > w.z ? p.zy : p.xy;
		float above = texture(corrosion, (side + vec2(0.0, 0.075)) * 0.82 + (w.x > w.z ? rust_shift.zy : rust_shift.xy)).r * 0.56 + n1 * 0.36 + low * 0.17 + edge * 0.10;
		streak = smoothstep(limit - 0.12, limit + 0.12, above) * smoothstep(0.42, 0.78, cor.b) * (1.0 - w.y) * (1.0 - rust_mask) * smoothstep(0.1, 0.5, panel_rust);
		float deep = smoothstep(0.0, 0.32, d);
		rust = three(rust_texture, p * 1.35, w).rgb;
		rust *= mix(1.45, 0.62, deep) * mix(0.70, 1.20, cor.g);
		rust = mix(rust, rust * vec3(1.25, 0.86, 0.60) + vec3(0.05, 0.018, 0.0), (1.0 - deep) * 0.6);
		height += rust_mask * (cor.g * 0.0011 - 0.0007 + deep * 0.0004) + blister * 0.0012 * cor.g;
		open = smoothstep(0.0, 0.010, d + low * 0.26 + edge * 0.10 - 0.66 + (cor.g - 0.5) * 0.05) * step(0.55, panel_rust) * step(p.y, 0.70);
		rust *= 1.0 - 0.75 * smoothstep(-0.05, 0.0, d + low * 0.26 + edge * 0.10 - 0.66) * step(0.55, panel_rust) * step(p.y, 0.70);
	}
	if (open > 0.5) {
		discard;
	}
	// coques de rétroviseur : du plastique peint, qui ternit et verdit mais ne rouille pas
	float pod = step(belt_height - 0.02, p.y) * smoothstep(half_width - 0.075, half_width - 0.055, ax);
	if (pod > 0.0 && age > 0.02) {
		rust_mask *= 1.0 - pod;
		primer *= 1.0 - pod;
		streak *= 1.0 - pod;
		stain *= 1.0 - pod;
		height *= 1.0 - pod;
		float chalk = pod * age * (0.45 + 0.55 * smoothstep(0.30, 0.75, n2 + w.y * 0.25));
		base = mix(base, vec3(dot(base, vec3(0.3, 0.59, 0.11))) * 0.75 + 0.07, chalk * 0.70);
		burnt = max(burnt, chalk);
	}

	// chocs : arêtes vives, vernis éclaté jusqu'à l'apprêt et au métal, rayures dans le sens du frottement
	float crumpled;
	vec2 rub;
	float h = hit(p, crumpled, rub);
	// un mur plat ne touche que la partie la plus large du flanc
	rub.x *= mix(1.0, smoothstep(half_width - 0.17, half_width - 0.035, ax), smoothstep(0.35, 0.75, w.x));
	float force = max(h, rub.x);
	float worn = 0.0;                 // tôle mise à nu par le bitume
	float halo = 0.0;                 // apprêt autour
	float brushed = 0.0;
	float scratch = 0.0;
	float chipped = 0.0;
	float scuff = 0.0;
	float smear = 0.0;
	vec3 dent = vec3(0.0);
	if (force > 0.01) {
		vec4 f = facets(p * 1.55 + 0.21, w);
		vec4 g = facets(p * 4.6 + 0.57, w);
		float ridge = three(dent_texture, p * 0.47 + 0.09, w).a;
		dent = hollows(p * 0.47 + 0.09, w) * 0.075 * h * (1.0 - 0.40 * crumpled) + (f.xyz * 0.026 + g.xyz * 0.006) * crumpled;
		// la peinture saute en écailles le long des arêtes vives, pas au milieu des creux
		float flake = noise3(p * 9.0 + 0.3, w);
		float grit = noise3(p * 27.0 + 0.7, w);
		float crest = mix(ridge * 0.50, f.a * 0.55 + g.a * 0.16, crumpled);
		chipped = smoothstep(0.50, 0.54, crest + (flake - 0.5) * 0.36 + (grit - 0.5) * 0.26 + h * 0.10 + crumpled * 0.10 - 0.04) * smoothstep(0.22, 0.60, h);
		// griffures dans le sens de la marche ; sur le toit d'un tonneau, dans le sens de la glissade
		vec2 way = vec2(cos(rub.y), sin(rub.y));
		vec2 top = vec2(p.z * way.x + p.x * way.y, p.x * way.x - p.z * way.y);
		vec3 rake = texture(scratch_texture, vec2(p.z * 0.80, p.y * 1.30)).rgb * w.x + texture(scratch_texture, top * vec2(0.80, 1.30)).rgb * w.y
			+ texture(scratch_texture, vec2(p.x * 0.80, p.y * 1.30)).rgb * w.z;
		float keep = 0.62 - force * 0.52 + (n2 - 0.5) * 0.30;          // les entailles les plus fortes apparaissent les premières
		scratch = smoothstep(keep, keep + 0.16, rake.r) * smoothstep(0.03, 0.25, force) * (1.0 - 0.75 * smoothstep(0.15, 0.6, crumpled));
		scuff = rake.g * smoothstep(0.02, 0.22, force) * (1.0 - 0.5 * crumpled);
		smear = smoothstep(0.58, 0.95, rake.b + (n3 - 0.5) * 0.25) * smoothstep(0.10, 0.55, force) * (1.0 - 0.7 * crumpled);
		if (rub.x > 0.02) {
			// longue glissade : la peinture s'en va par traînées, d'abord sur les bosses et les bords
			float fine_rake = texture(scratch_texture, (w.y > w.x ? top : vec2(p.z, p.y)) * vec2(2.3, 4.1) + 0.37).g;
			brushed = mix(rake.g, fine_rake, 0.6);
			float band = texture(noise_texture, (w.y > w.x ? top : vec2(p.z, p.y)) * vec2(0.42, 2.7) + 0.61).r;
			float ground = rub.x * (0.56 + 0.34 * rake.b) + (brushed - 0.4) * 0.52 + (band - 0.5) * 0.38 + (n1 - 0.5) * 0.18 + edge * 0.08;
			worn = smoothstep(0.52, 0.78, ground);
			halo = smoothstep(0.40, 0.62, ground) * (1.0 - worn);
		}
		height -= max(chipped, scratch) * 0.00025;
	}
	float bare = max(max(chipped, scratch * 0.85), worn * 0.92) * (1.0 - rust_mask);
	scuff *= 1.0 - rust_mask;
	smear *= 1.0 - rust_mask * 0.6;

	float dirt = clamp(dirt_amount * (smoothstep(0.95, 0.12, p.y) * (0.30 + n2 * 0.9) + edge * 0.22 + (1.0 - shade) * 0.35 + w.y * 0.16 * n3), 0.0, 1.0);
	dirt = max(dirt, pod * dirt_amount * (0.30 + 0.45 * n3));
	dirt *= mix(1.0, 0.55, wetness);

	vec3 col = mix(base, base * vec3(0.70, 0.46, 0.28), max(stain * 0.55, 0.0));
	col = mix(col, vec3(0.23, 0.092, 0.030) * (0.7 + 0.6 * cor.g), streak * 0.72);
	col = mix(col, mix(vec3(0.34, 0.33, 0.31), vec3(0.26, 0.12, 0.075), step(0.5, n1)), primer * 0.85);
	col = mix(col, rust, rust_mask);
	col = mix(col, col * 1.30 + 0.045, scuff * 0.55);
	col = mix(col, vec3(0.185, 0.180, 0.170), smear * 0.42);
	// une entaille garde la même teinte sur toute sa longueur : apprêt clair ou acier
	vec3 steel = mix(vec3(0.33, 0.33, 0.325), vec3(0.17, 0.17, 0.175), smoothstep(0.35, 0.65, chipped > scratch * 0.8 ? n3 : n1));
	col = mix(col, mix(col, vec3(0.33, 0.325, 0.315), 0.62), halo * (1.0 - rust_mask));
	steel = mix(steel, vec3(0.30, 0.30, 0.305) * (0.55 + 0.95 * brushed), step(max(chipped, scratch * 0.85), worn * 0.92));
	col = mix(col, steel, bare);
	col = mix(col, vec3(0.155, 0.125, 0.088) * mix(0.45, 1.0, shade), dirt * 0.82);

	// algues et mousse : surfaces tournées vers le ciel, joints et creux humides
	float moss = 0.0;
	if (panel_growth > 0.01) {
		float up = smoothstep(-0.05, 0.75, facing.y);
		vec3 lawn = three(moss_texture, p * 3.1, w).rgb;
		float tuft = dot(lawn, vec3(1.4));
		float wet = edge * 0.34 * (0.35 + up) + up * 0.20 + (1.0 - shade) * 0.34 + n2 * 0.34 + n1 * 0.18 + (n3 - 0.5) * 0.12;
		float line = 1.10 - 0.42 * panel_growth;
		moss = smoothstep(line, line + 0.055, wet + tuft * 0.06);
		float algae = smoothstep(line - 0.34, line + 0.02, wet + (cor.b - 0.5) * 0.24 * (1.0 - w.y)) * (1.0 - moss) * panel_growth;
		col = mix(col, vec3(0.062, 0.078, 0.028) * (0.6 + 0.9 * n3), algae * 0.72);
		dirt = max(dirt, algae * 0.75);
		col = mix(col, lawn * mix(0.55, 1.05, tuft), moss);
		height = mix(height, 0.0020 + tuft * 0.0060, moss);
	}

	float rough = max(max(max(rust_mask, primer), max(dirt, moss)), burnt * 0.62);
	rough = max(rough, max(scuff * 0.45, smear * 0.60));
	float shine = gloss * (1.0 - max(rust_mask, primer)) * (1.0 - dirt * 0.92) * (1.0 - bare) * (1.0 - scuff * 0.55) * (1.0 - smear * 0.75) * (1.0 - burnt * 0.80) * (1.0 - moss) * (1.0 - streak * 0.7);
	if (panel_burnt > 0.001) {
		burn_metal(p, facing, three(corrosion, p * 0.82 + rust_shift, w), n1 * 0.65 + n2 * 0.35, n3, col, rough, shine, bare, height);
		base *= 1.0 - 0.9 * panel_burnt;
		rust_mask = max(rust_mask, panel_burnt);
	}
	// paillettes : léger grain de normale visible de près
	float sparkle = fract(sin(dot(floor(p * 900.0), vec3(12.98, 78.23, 37.71))) * 43758.5453);
	ALBEDO = col * (1.0 + (sparkle - 0.5) * 0.30 * metallic_flake * near * shine);
	METALLIC = metallic_flake * 0.55 * shine * (1.0 - vinyl) + bare * 0.55 * (1.0 - dirt) * (1.0 - moss);
	float base_rough = mix(0.58, 0.30, clamp(gloss, 0.0, 1.0));
	ROUGHNESS = mix(mix(base_rough, 0.92, rough), 0.42, bare * (1.0 - moss) * (1.0 - dirt)) - wetness * 0.12;
	SPECULAR = mix(0.5, 0.25, max(moss, rust_mask));
	CLEARCOAT = shine;
	CLEARCOAT_ROUGHNESS = mix(0.32, 0.02, gloss) + n2 * 0.018 + burnt * 0.3;
	vec3 n = NORMAL;
	if (h > 0.01) {
		dent -= facing * dot(facing, dent);
		n = normalize(n - (VIEW_MATRIX * MODEL_MATRIX * vec4(dent, 0.0)).xyz * (FRONT_FACING ? 1.0 : -1.0));
	}
	NORMAL = mix(n, bump(n, VERTEX, height), close);
	AO = mix(1.0, shade, 0.85);
	AO_LIGHT_AFFECT = 0.25;
	// le sol éclaire les flancs à l'ombre, et le vernis en montre le reflet, ondulé par sa légère peau d'orange
	vec3 eye_way = mat3(INV_VIEW_MATRIX) * VIEW;
	vec3 out_way = mat3(INV_VIEW_MATRIX) * NORMAL;
	float coat = 0.05 + 0.95 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	EMISSION = ground_light * (ALBEDO * (1.0 - 0.6 * METALLIC) * ground_fill(out_way) * shade
		+ shine * coat * ground_mirror(eye_way, out_way, p.y, (n3 - 0.5) * 0.022 + (n2 - 0.5) * 0.012));
	if (p.z > cabin && p.y > belt_height - 0.06) {
		ALBEDO = vec3(0.050, 0.050, 0.053) * (0.85 + 0.3 * n3) * (1.0 - 0.75 * panel_burnt);
		METALLIC = 0.0;
		ROUGHNESS = 0.82;
		CLEARCOAT = 0.0;
		EMISSION = vec3(0.0);
	}
	if (!FRONT_FACING) {
		ALBEDO = mix(base * 0.25, vec3(0.055, 0.026, 0.014), smoothstep(0.1, 0.7, panel_rust));
		METALLIC = 0.0;
		ROUGHNESS = 0.85;
		CLEARCOAT = 0.0;
		EMISSION = vec3(0.0);
	}
}
