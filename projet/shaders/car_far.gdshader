shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/car_deform.gdshaderinc"
#include "res://shaders/car_burnt.gdshaderinc"

// Voiture vue de loin : vitres, optiques, plastiques et roues en un seul objet (outils/voitures_loin.py).
// Couleur et ombre viennent du sommet. UV.x : métal ; UV.y : 0 mat, 1 verre, 2 phare, 3 feu arrière, 4 jante, 5 clignotant.
uniform vec4 rim_color : source_color = vec4(0.6, 0.6, 0.63, 1.0);
uniform float dirt_amount = 0.0;
uniform float faded = 0.0;         // plastique blanchi par le soleil
uniform float head = 0.0;          // phares allumés
uniform float glow_strength = 0.0; // feux arrière
uniform float glow_left = 0.0;     // clignotants
uniform float glow_right = 0.0;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
instance uniform float panel_growth : instance_index(6) = 0.0;

varying vec3 tint;
varying float shade;
varying vec2 kind;

void vertex() {
	tint = COLOR.rgb * COLOR.rgb;
	shade = COLOR.a;
	kind = UV;
	car_pos = VERTEX + part_offset;
	car_nor = NORMAL;
	deform(VERTEX, NORMAL, car_pos);
}

void fragment() {
	float n = texture(noise_texture, car_pos.zy * 1.3 + car_pos.x * 0.7).r;
	int sort = int(kind.y + 0.5);
	bool rim = sort == 4;
	bool shiny = sort == 1 || sort == 2 || sort == 3 || sort == 5;
	vec3 col = rim ? rim_color.rgb : tint;
	if (sort == 0) {
		col = mix(col, vec3(dot(col, vec3(0.33))) * 1.4 + 0.045, faded * (1.0 - kind.x) * smoothstep(0.35, 0.7, n) * smoothstep(-0.4, 0.8, car_nor.y + 0.3) * step(0.4, car_pos.y));
	}
	float dirt = clamp(dirt_amount * (smoothstep(0.95, 0.12, car_pos.y) * (0.30 + n * 0.9) + (1.0 - shade) * 0.25), 0.0, 1.0) * (sort == 1 ? 0.35 : 0.8);
	col = mix(col, vec3(0.155, 0.125, 0.088) * mix(0.45, 1.0, shade), dirt);
	float green = panel_growth * smoothstep(0.30, 0.75, n + 0.15) * (shiny ? 0.5 : 0.7);
	col = mix(col, vec3(0.060, 0.075, 0.028), green);
	float metal = clamp(kind.x, 0.0, 1.0) * (1.0 - dirt) * (1.0 - green);
	float matte = 0.0;
	if (panel_burnt > 0.001) {
		// vitres tombées : on devine l'habitacle noir ; pneus et plastiques en cendres, le reste en tôle recuite
		float shine = 1.0;
		float unused = 0.0;
		vec4 spots = vec4(n, texture(noise_texture, car_pos.xz * 2.3).r, n, 0.0);
		if (sort == 1 || kind.x < 0.05) {
			col = mix(col, vec3(0.012, 0.011, 0.010), smoothstep(0.15, 0.6, panel_burnt));
			matte = smoothstep(0.15, 0.6, panel_burnt);
		} else {
			burn_metal(car_pos, normalize(car_nor), spots, n, spots.g, col, matte, shine, metal, unused);
		}
		shiny = shiny && matte < 0.3;
	}
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = clamp((shiny ? 0.08 : mix(0.66, 0.30, metal)) + dirt * 0.45 + green * 0.5 + matte * 0.6 - wetness * 0.10, 0.05, 1.0);
	SPECULAR = shiny ? 0.6 : 0.4;
	AO = shade;
	AO_LIGHT_AFFECT = 0.25;
	vec3 glow = vec3(0.0);
	if (sort == 2 && car_pos.z < 0.0 && car_pos.y > 0.53) {      // pas les antibrouillards
		glow = vec3(1.0, 0.93, 0.80) * head;
	} else if (sort == 3) {
		glow = vec3(1.0, 0.02, 0.01) * glow_strength;
	} else if (sort == 5) {
		glow = vec3(1.0, 0.30, 0.01) * 0.45 * (car_pos.x < 0.0 ? glow_left : glow_right);
	}
	EMISSION = glow * (1.0 - matte);
}
