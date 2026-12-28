shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/car_deform.gdshaderinc"

// Carcasses d'une montagne de la casse, dessinées par dizaines en une seule fois. Chaque exemplaire porte ses réglages dans
// INSTANCE_CUSTOM : teinte (numéro), rouille, mousse, décalage des motifs. Même tôle et même rouille que carcasse.gdshader, en plus court.
uniform bool paint = false;                 // tôle peinte (sinon tout le reste : plastique, tissu, fonte)
uniform vec4 tints[10] : source_color;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform sampler2D corrosion : filter_linear_mipmap, repeat_enable;
uniform sampler2D rust_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_texture : source_color, filter_linear_mipmap, repeat_enable;

varying vec3 tint;
varying float shade;
varying vec2 kind;                 // x : métal, y : rouille par plaques comme une tôle
varying flat vec4 own;
varying vec3 high;                 // normale dans le monde : la mousse et la poussière regardent le ciel, même sur une voiture retournée

void vertex() {
	own = INSTANCE_CUSTOM;
	if (paint) {
		tint = tints[int(own.x + 0.5)].rgb;
		shade = COLOR.g;
		kind = vec2(0.0, 1.0);
	} else {
		tint = COLOR.rgb * COLOR.rgb;
		shade = COLOR.a;
		kind = UV;
	}
	car_pos = VERTEX + vec3(0.0, 0.0, own.w);
	car_nor = NORMAL;
	high = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 p = car_pos;
	vec3 w = axis_weights(normalize(car_nor));
	float sky = normalize(high).y;
	float n = three(noise_texture, p * 1.7, w).r;
	vec4 cor = three(corrosion, p * 1.25 + 0.3, w);
	float iron = clamp(kind.y, 0.0, 1.0);
	float metal = clamp(kind.x, 0.0, 1.0);

	vec3 col = tint * (0.80 + 0.40 * n);
	float sun = smoothstep(-0.3, 0.9, sky) * smoothstep(0.32, 0.72, n);      // peinture et plastique brûlés par le soleil
	col = mix(col, vec3(dot(col, vec3(0.33))) * 1.3 + 0.03, sun * (paint ? 0.45 : 0.6 * (1.0 - iron)));
	float seed = cor.r * 0.62 + n * 0.30 + (1.0 - shade) * 0.10;
	float limit = 1.00 - own.y * mix(0.38, 0.70, iron);
	float rust = smoothstep(limit, limit + 0.03, seed) * max(iron, metal);
	vec3 rust_col = three(rust_texture, p * 1.7, w).rgb * mix(0.75, 1.25, cor.g);
	col = mix(col, col * vec3(0.72, 0.50, 0.34), smoothstep(limit - 0.16, limit, seed) * iron);
	col = mix(col, rust_col, rust);

	float dirt = clamp(max(sky, 0.0) * (0.25 + 0.5 * n) + (1.0 - shade) * 0.35, 0.0, 1.0);
	col = mix(col, vec3(0.120, 0.094, 0.062) * mix(0.25, 1.0, shade) * (0.7 + 0.6 * n), dirt * 0.66);
	float line = 1.04 - 0.40 * own.z;
	float wet = smoothstep(-0.05, 0.75, sky) * 0.34 + (1.0 - shade) * 0.40 + n * 0.44;
	float moss = smoothstep(line, line + 0.055, wet) * step(0.01, own.z);
	col = mix(col, vec3(0.062, 0.078, 0.028) * (0.6 + 0.9 * n), smoothstep(line - 0.36, line, wet) * own.z * 0.5);
	if (moss > 0.0) {
		col = mix(col, three(moss_texture, p * 3.1, w).rgb * 0.8, moss);
	}

	ALBEDO = FRONT_FACING ? col : col * 0.35;
	METALLIC = metal * (1.0 - rust) * (1.0 - dirt * 0.9) * (1.0 - moss);
	ROUGHNESS = clamp((paint ? 0.50 : mix(0.72, 0.42, metal)) + rust * 0.45 + dirt * 0.35 + moss * 0.5 - wetness * 0.15, 0.05, 1.0);
	AO = shade;
	AO_LIGHT_AFFECT = 0.45;
}
