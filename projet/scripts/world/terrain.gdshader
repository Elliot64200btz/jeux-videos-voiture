shader_type spatial;
render_mode diffuse_burley, cull_disabled;
// Relief de la région : la carte d'altitude déforme une grille, puis on peint prés, cultures, bois et rochers.

uniform sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D slopes : filter_linear, repeat_disable;
uniform sampler2D ground : filter_linear, repeat_disable;
uniform sampler2D parcels : filter_nearest, repeat_disable;
uniform sampler2D lawn : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lawn_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dry : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_pbr : filter_linear_mipmap_anisotropic, repeat_enable;      // relief x, relief y, rugosité, creux
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec2 origin = vec2(-1024.0, -1224.0);
uniform float cell = 2.0;
uniform float count = 1025.0;
global uniform float wetness;

varying vec3 at;

#include "res://scripts/world/meadow.gdshaderinc"

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ivec2 t = clamp(ivec2(round((w.xz - origin) / cell)), ivec2(0), ivec2(int(count) - 1));
	float h = texelFetch(heights, t, 0).r;
	VERTEX.y = h + VERTEX.y * 9.0;       // les bords de tuile plongent pour cacher les raccords
	NORMAL = vec3(0.0, 1.0, 0.0);
	at = vec3(w.x, h, w.z);
}

// Numéro de la parcelle : celui qui pèse le plus lourd parmi les quatre points voisins. Lu tel quel, il dessinait des
// marches d'escalier au bord des champs.
float parcel_at(vec2 uv) {
	ivec2 size = textureSize(parcels, 0);
	vec2 t = uv * vec2(size) - 0.5;
	ivec2 i = ivec2(floor(t));
	vec2 f = t - floor(t);
	ivec2 last = size - ivec2(1);
	float a = texelFetch(parcels, clamp(i, ivec2(0), last), 0).r;
	float b = texelFetch(parcels, clamp(i + ivec2(1, 0), ivec2(0), last), 0).r;
	float c = texelFetch(parcels, clamp(i + ivec2(0, 1), ivec2(0), last), 0).r;
	float d = texelFetch(parcels, clamp(i + ivec2(1, 1), ivec2(0), last), 0).r;
	vec4 w = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
	const float same = 0.002;
	float wa = w.x + (abs(a - b) < same ? w.y : 0.0) + (abs(a - c) < same ? w.z : 0.0) + (abs(a - d) < same ? w.w : 0.0);
	float wb = w.y + (abs(b - c) < same ? w.z : 0.0) + (abs(b - d) < same ? w.w : 0.0);
	float wc = w.z + (abs(c - d) < same ? w.w : 0.0);
	float best = a;
	float most = wa;
	if (wb > most) { best = b; most = wb; }
	if (wc > most) { best = c; most = wc; }
	return w.w > most ? d : best;
}

void fragment() {
	vec2 p = at.xz;
	vec2 uv = ((p - origin) / cell + 0.5) / count;
	vec2 s = texture(slopes, uv).rg;
	vec3 n = vec3(s.x, sqrt(max(0.04, 1.0 - dot(s, s))), s.y);
	vec4 g = texture(ground, uv);
	float dist = length(VERTEX);
	float n1 = texture(noise, p * 0.0045).r;
	float n2 = texture(noise, p * 0.026 + vec2(0.5)).r;
	float n5 = texture(noise, p * 0.026).r;

	// pré, comme dans le village
	vec3 close = texture(lawn, p * 0.42).rgb;
	float broad = dot(texture(lawn, p * 0.047 + vec2(0.37, 0.11)).rgb, vec3(0.333));
	vec3 col = meadow(close, broad, texture(dry, p * 0.22).rgb, n1, n2);
	float n0 = texture(noise, p * 0.0013 + vec2(0.21, 0.67)).r;
	float n4 = texture(noise, p * 0.0125 + vec2(0.7, 0.3)).r;
	float far_ = smoothstep(14.0, 60.0, dist);
	col *= mix(1.0, (0.62 + 0.42 * n0 + 0.34 * n4) * 0.90, far_);
	col = mix(col, col * vec3(0.90, 0.98, 0.92), far_);
	vec3 soil = texture(dirt, p * 0.3).rgb;
	float grain = broad * 8.0;

	// cultures
	float inside = smoothstep(0.25, 0.75, g.g + (n2 - 0.5) * 0.3);
	float crop = 0.0;
	if (inside > 0.0) {
		// limite un peu mangée par l'herbe
		crop = parcel_at(uv + (vec2(n2, n5) - 0.5) * 2.4 / (cell * count));
	}
	float a = floor(crop * 60.0) * 1.7;
	float row = dot(p, vec2(cos(a), sin(a)));
	float rows = 0.5 + 0.5 * sin(row * 4.2);
	rows = mix(rows, 0.5, smoothstep(60.0, 260.0, dist));
	if (crop > 0.45 && crop <= 0.64) {
		vec3 wheat = vec3(0.42, 0.30, 0.105) * (0.62 + 0.42 * grain) * (0.86 + 0.24 * rows);
		col = mix(col, wheat, inside);
	} else if (crop > 0.64 && crop <= 0.80) {
		vec3 earth = soil * vec3(0.62, 0.45, 0.32) * (0.62 + 0.62 * rows);
		col = mix(col, earth, inside);
	} else if (crop > 0.22 && crop <= 0.45) {
		col = mix(col, col * vec3(1.16, 1.18, 0.85), inside);
	} else if (crop > 0.80) {
		col = mix(col, col * vec3(0.72, 0.86, 0.72), inside);
	}
	// sous-bois : feuilles mortes de près, masse sombre des cimes de loin
	vec2 px = dFdx(p);
	vec2 py = dFdy(p);
	float wood = smoothstep(0.30, 0.62, g.r + (n2 - 0.5) * 0.35);
	if (wood > 0.0) {
		vec3 floor_ = mix(textureGrad(litter, p * 0.34, px * 0.34, py * 0.34).rgb * vec3(0.62, 0.58, 0.46), col * 0.55, smoothstep(0.50, 0.66, n2) * 0.7);
		floor_ = mix(floor_, vec3(0.030, 0.050, 0.018) * (0.7 + 0.6 * n2), smoothstep(110.0, 340.0, dist));
		col = mix(col, floor_, wood);
	}
	// rocher sur les pentes raides
	float bare = smoothstep(0.35, 0.62, g.b + (n2 - 0.5) * 0.5);
	float stone_rough = 0.95;
	vec3 stone_n = vec3(0.0);
	vec3 ax = dFdx(at);
	vec3 ay = dFdy(at);
	if (bare > 0.0) {
		bool aside = abs(s.x) > abs(s.y);
		vec2 wall = aside ? at.zy : at.xy;
		vec2 wx = aside ? ax.zy : ax.xy;
		vec2 wy = aside ? ay.zy : ay.xy;
		vec2 one = vec2(0.11, 0.13);
		vec2 two = vec2(0.037, 0.031);
		vec4 fine = textureGrad(rock_pbr, wall * one, wx * one, wy * one);
		vec3 stone = mix(textureGrad(rock, wall * one, wx * one, wy * one).rgb, textureGrad(rock, wall.yx * two + vec2(0.4), wx.yx * two, wy.yx * two).rgb, 0.5);
		stone = mix(stone, vec3(dot(stone, vec3(0.33))), 0.35) * vec3(1.02, 1.0, 0.96) * mix(0.75, 1.2, n2) * (0.72 + 0.42 * fine.a);
		col = mix(col, stone, bare);
		stone_rough = fine.b;
		vec2 slope = fine.rg * 2.0 - 1.0;
		stone_n = (aside ? vec3(0.0, -slope.y, slope.x) : vec3(slope.x, -slope.y, 0.0)) * bare;
	}
	col = mix(col, soil * vec3(0.70, 0.61, 0.48), smoothstep(0.30, 0.70, g.a + (n2 - 0.5) * 0.45));

	vec2 bump = texture(lawn_nor, p * 0.42).rg * 2.0 - 1.0;
	n = normalize(n + vec3(bump.x, 0.0, -bump.y) * 0.55 * (1.0 - smoothstep(20.0, 90.0, dist)) * (1.0 - bare) + stone_n * 0.9 * (1.0 - smoothstep(60.0, 260.0, dist)));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col * mix(1.0, 0.62, wetness);
	ROUGHNESS = mix(mix(0.95, stone_rough, bare), mix(0.62, 0.42, bare), wetness);
	SPECULAR = 0.15;
}
