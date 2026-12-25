shader_type spatial;
render_mode diffuse_burley;
// Maisons : murs, pierres, tuiles, menuiseries et métal dans un seul matériau (voir shell.gd et outils/facades.py).
// Le temps y passe : pied humide, coulures sous les appuis, fissures, reprises de ciment, enduit tombé, lichens.

uniform sampler2DArray diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray nor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
global uniform float wetness;
varying flat float layer;
varying flat float kind;
varying flat float age;
varying float drip;

void vertex() {
	layer = floor(CUSTOM0.x * 255.0 / 8.0);
	kind = floor(CUSTOM0.w * 255.0 / 32.0);
	age = CUSTOM0.z;
	drip = CUSTOM0.y;
	vec3 flat_dir = abs(NORMAL.y) > 0.99 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), NORMAL));
	TANGENT = flat_dir;
	BINORMAL = cross(NORMAL, flat_dir);
}

float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 q = UV2;
	vec2 gx = dFdx(UV);
	vec2 gy = dFdy(UV);
	vec3 col = textureGrad(diff, vec3(UV, layer), gx, gy).rgb;
	vec3 fine = textureGrad(nor, vec3(UV, layer), gx, gy).rgb;
	float shade = COLOR.a;
	vec3 tint = COLOR.rgb;
	float depth = 1.0;
	float rough = fine.b;
	float pool = 0.0;
	vec3 clouds = vec3(texture(noise, q * 0.047).r, texture(noise, q * 0.21 + 0.37).r, texture(noise, vec2(q.x * 0.61, q.y * 0.037)).r);
	if (kind > 0.5 && kind < 1.5) {
		// enduit ou pierre d'un mur
		bool coated = layer < 2.5;
		col *= tint * mix(vec3(1.0), vec3(0.80, 0.79, 0.77) + 0.42 * clouds.x, 0.35 + 0.65 * age);
		if (coated) {
			// l'enduit est tombé par plaques et laisse voir les moellons
			float fall = smoothstep(0.0, 0.012, clouds.y * 0.62 + clouds.x * 0.38 - mix(0.90, 0.655, age) - 0.05 * smoothstep(2.6, 0.2, q.y) * -1.0);
			vec2 su = q * vec2(1.0, -1.0) / 2.2;
			vec3 stone = textureGrad(diff, vec3(su, 4.0), dFdx(su), dFdy(su)).rgb;
			vec3 stone_n = textureGrad(nor, vec3(su, 4.0), dFdx(su), dFdy(su)).rgb;
			float lip = fall * (1.0 - fall) * 4.0;
			col = mix(col, stone, fall) * (1.0 - 0.5 * lip);
			fine = mix(fine, stone_n, fall);
			rough = mix(rough, stone_n.b, fall);
			// reprise de ciment, plus grise
			vec2 cell = floor(q / vec2(2.7, 1.9));
			vec2 in_cell = (fract(q / vec2(2.7, 1.9)) - 0.5) + (clouds.yx - 0.5) * 0.22;
			float patch_on = step(hash2(cell + 3.0), 0.16 * age);
			vec2 half_size = vec2(0.20 + 0.18 * hash2(cell + 7.0), 0.16 + 0.18 * hash2(cell + 9.0));
			vec2 gap = half_size - abs(in_cell);
			float mended = patch_on * smoothstep(0.0, 0.02, min(gap.x, gap.y)) * (1.0 - fall);
			float grey = dot(col, vec3(0.3, 0.6, 0.1));
			col = mix(col, vec3(grey * 0.92 + 0.02) * vec3(1.0, 0.985, 0.95), mended * 0.62);
			// fissures : lignes fines là où deux nuages se croisent
			float line = abs(texture(noise, q * vec2(0.083, 0.061) + 0.11).r - 0.5);
			float width = max(fwidth(line) * 0.8, 0.0016);
			float crack = (1.0 - smoothstep(0.0, width, line)) * smoothstep(0.50, 0.62, clouds.x) * age;
			col *= 1.0 - 0.55 * crack * min(1.0, 0.004 / width);
		}
		// eau qui remonte du sol, éclaboussures, mousse
		float foot = smoothstep(0.95, 0.0, q.y + (clouds.y - 0.5) * 0.9 + (clouds.z - 0.5) * 0.6);
		col *= 1.0 - (0.28 + 0.26 * age) * foot;
		col = mix(col, col * vec3(0.82, 0.93, 0.70), foot * smoothstep(0.42, 0.62, clouds.y) * age);
		// coulures noires sous les appuis et sous la gouttière
		float thread = smoothstep(0.38, 0.72, texture(noise, vec2(q.x * 1.9, q.y * 0.045)).r);
		float run = drip * (0.35 + 0.65 * thread) * (0.35 + 0.5 * age) + 0.26 * age * smoothstep(0.55, 0.85, clouds.z);
		col *= 1.0 - clamp(run, 0.0, 0.72);
		depth = 1.15;
	} else if (kind > 1.5 && kind < 2.5) {
		// toiture : tuiles inégales, lichens clairs, mousse dans les creux
		col *= tint * (0.74 + 0.52 * clouds.x);
		float lichen = smoothstep(0.56, 0.78, clouds.y) * age;
		float light = dot(col, vec3(0.3, 0.6, 0.1));
		col = mix(col, vec3(light * 1.35 + 0.02) * vec3(1.0, 0.99, 0.90), lichen * 0.42);
		float moss = smoothstep(0.60, 0.85, clouds.z * 0.5 + clouds.x * 0.5 + 0.10 * age) * smoothstep(0.10, 0.02, light);
		col = mix(col, vec3(0.055, 0.062, 0.020), moss * 0.6);
		rough = mix(rough, 0.92, 0.5);
		depth = 1.5;
	} else if (kind > 2.5 && kind < 3.5) {
		// pierre d'encadrement : arêtes salies
		col *= tint * mix(1.0, 0.70 + 0.55 * clouds.y, 0.4 + 0.6 * age);
		col *= 1.0 - 0.30 * age * smoothstep(0.45, 0.75, clouds.z);
		col *= 1.0 - 0.30 * smoothstep(0.7, 0.0, q.y);
	} else if (kind > 4.5) {
		// sol : usure, taches, joints verdis
		col *= tint * (0.72 + 0.56 * clouds.x) * mix(1.0, 0.82 + 0.36 * clouds.y, age);
		col *= 1.0 - 0.45 * smoothstep(0.70, 0.76, clouds.y) * age;
		pool = smoothstep(0.50, 0.62, clouds.x * 0.75 + clouds.y * 0.25) * smoothstep(0.35, 1.0, wetness);
	} else if (kind > 3.5) {
		// métal peint, zinc
		col *= tint * mix(1.0, 0.72 + 0.5 * clouds.y, 0.6);
		rough = 0.42 + 0.25 * clouds.y;
	} else {
		col *= tint;
	}
	float open_air = (kind > 1.5 && kind < 2.5) || kind > 4.5 ? 1.0 : smoothstep(4.5, 0.0, q.y) * 0.8 + 0.2;
	float soaked = wetness * open_air;
	ALBEDO = col * mix(0.72 + 0.28 * shade, 1.0, 0.25) * mix(1.0, 0.62, soaked);
	ROUGHNESS = mix(clamp(mix(rough, rough * 0.42, soaked), 0.05, 1.0), 0.04, pool);
	SPECULAR = mix(0.35, 0.5, step(rough, 0.2));
	METALLIC = 0.0;
	AO = shade;
	AO_LIGHT_AFFECT = 0.15;
	NORMAL_MAP = vec3(fine.rg, 1.0);
	NORMAL_MAP_DEPTH = depth * (1.0 - 0.95 * pool);
}
