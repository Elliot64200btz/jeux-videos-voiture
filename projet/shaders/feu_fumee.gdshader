shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;

// Fumée du feu : chaque particule joue une bouffée simulée (outils/feu.py) qui roule et s'étale.
// Les planches donnent la lumière reçue de six côtés : le soleil l'éclaire d'un côté, les flammes rougissent son ventre.
uniform sampler2D six_a : filter_linear_mipmap, repeat_disable;   // droite, gauche, haut, bas
uniform sampler2D six_b : filter_linear_mipmap, repeat_disable;   // devant, derrière, épaisseur, opacité
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 soot : source_color = vec4(0.045, 0.041, 0.038, 1.0);
uniform float density = 1.0;
uniform float milk : hint_range(0.0, 1.0) = 0.0;   // 0 : suie, qui avale la lumière ; 1 : fumée blanche, où elle rebondit jusqu'au cœur
uniform vec3 glow = vec3(0.0);        // lumière des flammes prises dans la fumée
uniform vec3 hearth = vec3(0.0);      // où est le feu
uniform float reach = 3.0;
uniform float carpet = 0.0;           // mètres au-dessus de la route où une vieille bouffée finit de s'épaissir : la nappe n'a pas de bord net
instance uniform vec4 road : instance_index(12) = vec4(0.0, 1.0, 0.0, 1000.0);   // plan de la route sous le pneu : perpendiculaire, décalage

varying flat vec3 play;               // image en cours, suivante, part de la suivante
varying flat vec2 turned;
varying float hot;
varying flat vec2 own;                // âge et teinte de cette bouffée

void vertex() {
	float age = clamp(INSTANCE_CUSTOM.y, 0.0, 0.999);
	float start = fract(INSTANCE_CUSTOM.z) * 6.0;
	float t = start + pow(age, 0.72) * (63.0 - start);
	play = vec3(floor(t), min(floor(t) + 1.0, 63.0), fract(t));
	own = vec2(age, fract(INSTANCE_CUSTOM.z * 7.31));
	turned = vec2(cos(INSTANCE_CUSTOM.x), sin(INSTANCE_CUSTOM.x));
	vec3 at = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec2 q = vec2(VERTEX.x * turned.x - VERTEX.y * turned.y, VERTEX.x * turned.y + VERTEX.y * turned.x) * size;
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	hot = exp(-distance(at, hearth) / reach);
	VERTEX = seen + vec3(q, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	MODELVIEW_MATRIX = mat4(1.0);
	MODELVIEW_NORMAL_MATRIX = mat3(1.0);
}

vec4 cell(sampler2D sheet, vec2 at, float n) {
	vec2 q = (vec2(mod(n, 8.0), floor(n / 8.0)) + clamp(at, vec2(0.004), vec2(0.996))) / 8.0;
	return textureGrad(sheet, q, dFdx(at) / 8.0, dFdy(at) / 8.0);
}

varying vec4 lit_a;
varying vec2 lit_b;

void fragment() {
	vec4 b = mix(cell(six_b, UV, play.x), cell(six_b, UV, play.y), play.z);
	vec4 a = mix(cell(six_a, UV, play.x), cell(six_a, UV, play.y), play.z);
	lit_a = mix(a * a, 0.07 + 0.40 * a * a, milk);
	lit_b = mix(b.rg * b.rg, 0.09 + 0.40 * b.rg * b.rg, milk);
	float fade = COLOR.a * density;
	float scene = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene, 1.0);
	behind.xyz /= behind.w;
	fade *= smoothstep(0.0, 0.8, VERTEX.z - behind.z) * smoothstep(0.4, 1.8, -VERTEX.z);
	if (carpet > 0.0) {
		float above = dot((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, road.xyz) + road.w;
		float low = smoothstep(-0.05, mix(0.14, carpet, smoothstep(0.0, 0.35, own.x)), above);
		fade *= low;
	}
	ALBEDO = soot.rgb * COLOR.rgb * mix(1.0, 0.80 + 0.20 * own.y, milk);
	ALPHA = clamp(b.a * fade, 0.0, 1.0);
	ROUGHNESS = 1.0;
	AO = mix(0.35 + 0.65 * lit_a.z, 0.55 + 0.45 * a.z, milk);
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = glow * hot * hot * (0.25 * lit_a.w + 0.35 * (1.0 - b.b)) ;
}

void light() {
	vec3 l = vec3(LIGHT.x * turned.x + LIGHT.y * turned.y, LIGHT.y * turned.x - LIGHT.x * turned.y, LIGHT.z);
	vec3 w = l * l;
	float lit = w.x * (l.x > 0.0 ? lit_a.x : lit_a.y) + w.y * (l.y > 0.0 ? lit_a.z : lit_a.w) + w.z * (l.z > 0.0 ? lit_b.x : lit_b.y);
	DIFFUSE_LIGHT += lit * ATTENUATION * LIGHT_COLOR * (LIGHT_IS_DIRECTIONAL ? 1.0 : 0.4);
}
