shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#define DESSOUS
#include "res://shaders/car_deform.gdshaderinc"
#include "res://shaders/car_burnt.gdshaderinc"

// Matière simple d'une pièce : plastique, chrome, caoutchouc, métal, tissu, tôle intérieure.
uniform vec4 albedo : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float roughness = 0.6;
uniform float metallic = 0.0;
uniform float grain = 0.0;         // plastique grainé, tissu
uniform float dirt_amount = 0.0;
uniform float worn = 0.0;          // graisse et rouille des pièces mécaniques
uniform float rusty = 0.0;         // 1 : tôle ou fonte, qui rouille par plaques comme la carrosserie
uniform float torn = 0.0;          // tissu et mousse de siège : déchirures
uniform float faded = 0.0;         // plastique blanchi par le soleil
uniform float melts = 0.0;         // 1 : tissu, mousse, plastique, caoutchouc, qui disparaissent dans un incendie
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float glow_strength = 0.0;
uniform float mast_top = 99.0;     // antenne couchée par un tonneau : hauteur du pavillon
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform sampler2D corrosion : filter_linear_mipmap, repeat_enable;
uniform sampler2D rust_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D scratch_texture : filter_linear_mipmap_anisotropic, repeat_enable;
instance uniform float part_worn : instance_index(4) = 0.0;
instance uniform float part_glow : instance_index(5) = 1.0;
instance uniform float panel_growth : instance_index(6) = 0.0;

varying float shade;

void vertex() {
	shade = COLOR.g;
	car_pos = VERTEX + part_offset;
	car_nor = NORMAL;
	deform(VERTEX, NORMAL, car_pos);
	// ce qui fond se ratatine et s'affaisse
	float shrunk = melts * smoothstep(0.35, 1.0, panel_burnt);
	VERTEX -= NORMAL * shrunk * 0.022;
	VERTEX.y -= shrunk * 0.05 * smoothstep(0.35, 0.9, car_pos.y);
	float mast = max(car_pos.y - mast_top, 0.0);
	VERTEX += vec3(mast * 0.45, -mast * 0.94, 0.0);
}

void fragment() {
	vec3 p = car_pos;
	vec3 facing = normalize(car_nor);
	vec3 w = abs(facing);
	w /= w.x + w.y + w.z;
	float n = texture(noise_texture, p.zy * 1.7).r * w.x + texture(noise_texture, p.xz * 1.7).r * w.y + texture(noise_texture, p.xy * 1.7).r * w.z;
	float fine = texture(noise_texture, p.zy * 19.0).r * w.x + texture(noise_texture, p.xz * 19.0).r * w.y + texture(noise_texture, p.xy * 19.0).r * w.z;
	float close = 1.0 - smoothstep(3.0, 9.0, length(VERTEX));
	float old = max(worn, part_worn);
	float height = 0.0;
	vec3 col = albedo.rgb * (1.0 + (fine - 0.5) * grain);
	col = mix(col, vec3(dot(col, vec3(0.33))) * 1.4 + 0.045, faded * (0.35 + 0.65 * smoothstep(0.35, 0.7, n)) * smoothstep(-0.4, 0.8, facing.y + 0.3));
	float rust = smoothstep(0.78 - old * 0.42, 0.90 - old * 0.42, n * 0.7 + fine * 0.3) * old * metallic;
	vec3 rust_col = vec3(0.16, 0.070, 0.028) * (0.6 + fine);
	if (rusty > 0.5 && old > 0.01) {
		vec4 cor = three(corrosion, p * 1.25 + 0.3, w);
		float seed = cor.r * 0.62 + n * 0.30 + (1.0 - shade) * 0.10 + smoothstep(0.55, 0.20, p.y) * 0.12;
		float limit = 1.02 - old * 0.68;
		rust = smoothstep(limit, limit + 0.02, seed);
		rust_col = three(rust_texture, p * 1.7, w).rgb * mix(0.75, 1.25, cor.g);
		col = mix(col, col * vec3(0.72, 0.50, 0.34), smoothstep(limit - 0.16, limit, seed));
		height = rust * cor.g * 0.0010;
	}
	float grease = smoothstep(0.55, 0.95, n + (1.0 - shade) * 0.4) * old;
	col = mix(col, rust_col, rust);
	col = mix(col, vec3(0.022, 0.018, 0.014), grease * 0.6 * (1.0 - rusty * 0.6));
	float crust = 0.0;
	if (part_worn > 0.02 && rusty < 0.5) {
		// mécanique jamais nettoyée : croûte d'huile dans les creux, poussière collée dessus, aluminium terni
		col = mix(col, vec3(dot(col, vec3(0.33))) * vec3(0.62, 0.60, 0.56), part_worn * metallic * 0.55);
		crust = smoothstep(0.46, 0.92, n * 0.55 + (1.0 - shade) * 0.60 + (fine - 0.5) * 0.30 + 0.30 * part_worn) * min(1.0, part_worn * 1.5);
		col = mix(col, vec3(0.036, 0.028, 0.020) * (0.6 + 0.8 * fine), crust * 0.88);
		float dust = smoothstep(0.15, 0.95, facing.y + (n - 0.5) * 0.5) * min(1.0, part_worn * 1.3);
		col = mix(col, vec3(0.175, 0.142, 0.100) * (0.7 + 0.6 * fine), dust * 0.62);
		crust = max(crust, dust);
		// fonte et visserie mangées par la rouille, aluminium farineux
		vec4 bite = three(corrosion, p * 2.3 + 0.15, w);
		float edge = 0.66 - part_worn * 0.30;
		float eaten = smoothstep(edge, edge + 0.05, bite.r * 0.62 + n * 0.30 + (1.0 - shade) * 0.08) * min(1.0, part_worn * 1.8) * mix(0.35, 1.0, metallic);
		float chalk = smoothstep(0.50, 0.78, bite.g * 0.6 + fine * 0.4) * metallic * part_worn;
		col = mix(col, vec3(0.30, 0.29, 0.26), chalk * 0.55 * (1.0 - eaten));
		col = mix(col, vec3(0.215, 0.088, 0.032) * (0.45 + 0.95 * bite.g), eaten * 0.86);
		crust = max(crust, max(eaten, chalk * 0.6));
	}
	float foam = 0.0;
	if (torn > 0.01) {
		vec4 tear = three(corrosion, p * 1.9 + 0.7, w);
		float gap = tear.r + (n - 0.5) * 0.35 - (1.06 - torn * 0.44);
		foam = smoothstep(0.0, 0.012, gap);
		col = mix(col, vec3(0.38, 0.29, 0.13) * (0.55 + 0.7 * tear.g), foam);
		col *= 1.0 - 0.7 * smoothstep(-0.03, 0.0, gap) * (1.0 - foam);
		height -= foam * 0.002;
	}
	float dirt = clamp(dirt_amount * (smoothstep(0.95, 0.12, p.y) * (0.35 + n * 0.8) + (1.0 - shade) * 0.3 + max(facing.y, 0.0) * 0.25), 0.0, 1.0);
	col = mix(col, vec3(0.155, 0.125, 0.088) * mix(0.22, 1.0, shade), dirt * 0.75);
	float crumpled;
	vec2 rub;
	float h = hit(p, crumpled, rub);
	float force = max(h, rub.x);
	if (force > 0.01) {
		// plastique et métal griffés, blanchis sur les arêtes, avec des cassures
		vec4 f = facets(p * 2.1 + 0.4, axis_weights(facing));
		vec3 rake = texture(scratch_texture, vec2((p.x + p.z) * 0.80, p.y * 1.30)).rgb;
		float keep = 0.60 - force * 0.50;
		float mark = max(max(smoothstep(keep, keep + 0.16, rake.r), rake.g * 0.45) * (1.0 - 0.6 * crumpled), smoothstep(0.55, 0.8, f.a + h * 0.15) * crumpled) * smoothstep(0.03, 0.4, force);
		col = mix(col, col * 2.2 + 0.055, mark * 0.75);
		vec3 dent = f.xyz * 0.022 * mix(h * 0.35, h, crumpled);
		dent -= facing * dot(facing, dent);
		NORMAL = normalize(NORMAL - (VIEW_MATRIX * MODEL_MATRIX * vec4(dent, 0.0)).xyz);
	}
	float moss = 0.0;
	if (panel_growth > 0.01) {
		vec3 lawn = three(moss_texture, p * 3.1, w).rgb;
		float tuft = dot(lawn, vec3(1.4));
		float wet = smoothstep(-0.05, 0.75, facing.y) * 0.34 + (1.0 - shade) * 0.40 + n * 0.44 + (fine - 0.5) * 0.10;
		float line = 1.02 - 0.40 * panel_growth;
		moss = smoothstep(line, line + 0.055, wet + tuft * 0.06);
		float algae = smoothstep(line - 0.36, line, wet) * (1.0 - moss) * panel_growth;
		col = mix(col, vec3(0.062, 0.078, 0.028) * (0.6 + 0.9 * fine), algae * 0.65);
		dirt = max(dirt, algae * 0.7);
		col = mix(col, lawn * mix(0.55, 1.05, tuft), moss);
		height = mix(height, 0.0020 + tuft * 0.0055, moss);
	}
	float matte = 0.0;
	if (panel_burnt > 0.001) {
		if (melts > 0.5) {
			if (!burn_soft(p, facing, n, fine, col, matte)) {
				discard;
			}
			crust = max(crust, matte);
		} else {
			float shine = 1.0;
			float metal = 1.0;
			burn_metal(p, facing, three(corrosion, p * 1.25 + 0.3, w), n, fine, col, matte, shine, metal, height);
			crust = max(crust, 1.0 - metal);
		}
	}
	ALBEDO = col;
	METALLIC = metallic * (1.0 - rust) * (1.0 - crust * 0.9) * (1.0 - dirt) * (1.0 - moss) * (1.0 - foam);
	ROUGHNESS = clamp(roughness + (fine - 0.5) * grain * 0.25 + rust * 0.5 + crust * 0.35 + dirt * 0.5 + moss * 0.6 + foam * 0.4 + grease * 0.1 + matte * 0.5 - wetness * 0.10, 0.02, 1.0);
	if (height != 0.0 || moss > 0.0 || rust > 0.0) {
		NORMAL = mix(NORMAL, bump(NORMAL, VERTEX, height), close);
	}
	EMISSION = glow.rgb * glow_strength * part_glow * (1.0 - smoothstep(0.2, 0.5, panel_burnt));
	float mirrored = METALLIC * (1.0 - smoothstep(0.10, 0.40, ROUGHNESS));
	if (mirrored > 0.01) {
		// chromes : le sol éclairé sous la ligne d'horizon
		EMISSION += ALBEDO * ground_light * mirrored * 0.7 * ground_mirror(mat3(INV_VIEW_MATRIX) * VIEW, mat3(INV_VIEW_MATRIX) * NORMAL, p.y, 0.0);
	}
	AO = shade;
	AO_LIGHT_AFFECT = 0.45;
}
