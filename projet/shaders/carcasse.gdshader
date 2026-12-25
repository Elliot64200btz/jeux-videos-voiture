shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/car_deform.gdshaderinc"

// Tout ce qui n'est pas de la tôle peinte sur une carcasse de la casse, ou sur un tas de pièces : plastique, tissu,
// fonte, aluminium. Couleur et ombre viennent du sommet, métal et rouille de l'UV (voir outils/carcasses.py).
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform sampler2D corrosion : filter_linear_mipmap, repeat_enable;
uniform sampler2D rust_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_texture : source_color, filter_linear_mipmap, repeat_enable;
instance uniform float part_worn : instance_index(4) = 0.8;
instance uniform float panel_growth : instance_index(6) = 0.5;

varying vec3 tint;
varying float shade;
varying vec2 kind;                 // x : métal, y : rouille par plaques comme une tôle

void vertex() {
	tint = COLOR.rgb * COLOR.rgb;
	shade = COLOR.a;
	kind = UV;
	car_pos = VERTEX + part_offset;
	car_nor = NORMAL;
}

void fragment() {
	vec3 p = car_pos;
	vec3 facing = normalize(car_nor);
	vec3 w = axis_weights(facing);
	float n = three(noise_texture, p * 1.7, w).r;
	float fine = three(noise_texture, p * 19.0, w).r;
	vec4 cor = three(corrosion, p * 1.25 + 0.3, w);
	float close = 1.0 - smoothstep(3.0, 9.0, length(VERTEX));
	float iron = clamp(kind.y, 0.0, 1.0);
	float metal = clamp(kind.x, 0.0, 1.0);

	// plastiques et tissus blanchis par le soleil, tôle et fonte mangées par la rouille
	vec3 col = tint * (0.82 + 0.36 * fine);
	float sun = smoothstep(-0.3, 0.9, facing.y) * smoothstep(0.32, 0.72, n) * (1.0 - iron);
	col = mix(col, vec3(dot(col, vec3(0.33))) * 1.4 + 0.022, sun * 0.6);
	float seed = cor.r * 0.62 + n * 0.30 + (1.0 - shade) * 0.10;
	float limit = 1.00 - part_worn * mix(0.38, 0.70, iron);
	float rust = smoothstep(limit, limit + 0.03, seed) * max(iron, metal);
	vec3 rust_col = three(rust_texture, p * 1.7, w).rgb * mix(0.75, 1.25, cor.g);
	col = mix(col, col * vec3(0.72, 0.50, 0.34), smoothstep(limit - 0.16, limit, seed) * iron);
	col = mix(col, rust_col, rust);

	// cambouis dans les creux de la mécanique, poussière et feuilles sur ce qui regarde le ciel
	float grease = smoothstep(0.50, 0.95, n * 0.6 + (1.0 - shade) * 0.6) * metal;
	col = mix(col, vec3(0.026, 0.021, 0.016), grease * 0.75);
	float dirt = clamp(smoothstep(0.75, 0.05, car_pos.y) * (0.30 + n * 0.7) + max(facing.y, 0.0) * (0.25 + 0.5 * n) + (1.0 - shade) * 0.25, 0.0, 1.0);
	col = mix(col, vec3(0.120, 0.094, 0.062) * mix(0.25, 1.0, shade) * (0.7 + 0.6 * n), dirt * 0.74);

	float up = smoothstep(-0.05, 0.75, facing.y);
	vec3 lawn = three(moss_texture, p * 3.1, w).rgb;
	float tuft = dot(lawn, vec3(1.4));
	float wet = up * 0.34 + (1.0 - shade) * 0.40 + n * 0.44 + (fine - 0.5) * 0.10;
	float line = 1.04 - 0.40 * panel_growth;
	float moss = smoothstep(line, line + 0.055, wet + tuft * 0.06) * step(0.01, panel_growth);
	float algae = smoothstep(line - 0.36, line, wet) * (1.0 - moss) * panel_growth;
	col = mix(col, vec3(0.062, 0.078, 0.028) * (0.6 + 0.9 * fine), algae * 0.55);
	col = mix(col, lawn * mix(0.55, 1.05, tuft), moss);

	ALBEDO = FRONT_FACING ? col : col * 0.35;
	METALLIC = metal * (1.0 - rust) * (1.0 - grease * 0.8) * (1.0 - dirt * 0.9) * (1.0 - moss);
	ROUGHNESS = clamp(mix(0.72, 0.42, metal) + rust * 0.45 + dirt * 0.35 + moss * 0.5 - wetness * 0.15, 0.05, 1.0);
	NORMAL = mix(NORMAL, bump(NORMAL, VERTEX, rust * cor.g * 0.0010 + moss * tuft * 0.0055), close);
	AO = shade;
	AO_LIGHT_AFFECT = 0.45;
}
