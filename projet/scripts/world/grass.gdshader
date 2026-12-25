shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Touffes d'herbe en 3D autour de la caméra : une grille qui suit le joueur, chaque touffe restant
// à la même place dans le monde. Leur couleur est celle du sol juste en dessous.
// Texture des brins : rouge = clarté, vert = part de paille, bleu = hauteur.
// Quatre cases : touffe sauvage, gazon, blé, autre gazon.

uniform sampler2D tuft : filter_linear_mipmap, repeat_disable;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D soft_mask : filter_linear, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D lawn : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dry : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 center;
uniform float spacing = 0.36;
uniform int side = 76;
uniform float inner = 0.0;             // l'anneau lointain commence là où la grille proche s'arrête
uniform float grow = 1.0;
uniform vec4 cars[6];                  // voitures proches : position (x, z) et direction (x, z)
uniform vec2 half_size = vec2(220.0, 170.0);
uniform sampler2D heights : filter_nearest, repeat_disable;
uniform sampler2D ground : filter_linear, repeat_disable;
uniform sampler2D parcels : filter_nearest, repeat_disable;
uniform vec2 origin = vec2(-1024.0, -1224.0);
global uniform float wind;
global uniform float wetness;

varying vec3 soil;
varying vec3 straw;
varying float shade;
varying float foot;
varying vec3 spot;
varying float mean;
varying float above;                   // 0 : vue rasante, 1 : vue plongeante
varying float lawnlike;

#include "res://scripts/world/meadow.gdshaderinc"

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float blocked_at(vec2 pos) {
	return textureLod(mask, (pos + half_size) / (2.0 * half_size), 0.0).r;
}

float altitude(vec2 pos) {
	vec2 t = clamp((pos - origin) / 2.0, vec2(0.0), vec2(1023.9));
	ivec2 i = ivec2(floor(t));
	vec2 f = t - floor(t);
	float a = texelFetch(heights, i, 0).r;
	float b = texelFetch(heights, i + ivec2(1, 0), 0).r;
	float c = texelFetch(heights, i + ivec2(0, 1), 0).r;
	float d = texelFetch(heights, i + ivec2(1, 1), 0).r;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	vec2 cell = vec2(float(INSTANCE_ID % side), float(INSTANCE_ID / side)) - float(side) * 0.5 + floor(center / spacing);
	float h1 = hash(cell);
	float h2 = hash(cell + 17.3);
	float h3 = hash(cell + 41.9);
	vec2 pos = (cell + vec2(h1, h2)) * spacing;
	float away = distance(pos, center);
	float radius = float(side) * spacing * 0.5;
	float fade = 1.0 - smoothstep(radius * 0.72, radius - 0.6, away);
	fade *= inner > 0.0 ? smoothstep(inner - 3.5, inner + 0.5, away) : 1.0;
	if (fade < 0.02) {
		VERTEX = vec3(0.0, -1000.0, 0.0);
	} else {
		float blocked = max(blocked_at(pos), max(max(blocked_at(pos + vec2(0.35, 0.0)), blocked_at(pos - vec2(0.35, 0.0))),
				max(blocked_at(pos + vec2(0.0, 0.35)), blocked_at(pos - vec2(0.0, 0.35)))));
		float n1 = textureLod(noise, pos * 0.0045, 0.0).r;
		float n2 = textureLod(noise, pos * 0.026 + vec2(0.5), 0.0).r;
		float n3 = textureLod(noise, pos * 0.11, 0.0).r;
		bool village = abs(pos.x) < half_size.x && abs(pos.y) < half_size.y;
		float keep = 1.0;
		float tall = mix(0.55, 1.0, smoothstep(0.30, 0.62, n2 * 0.6 + n3 * 0.4));
		tall *= mix(1.0, 1.65, smoothstep(0.60, 0.74, n2) * step(0.35, h2));
		float base = -0.015;
		vec3 dye = vec3(1.0);
		float ripe = smoothstep(0.42, 0.72, n1);
		bool wheat = false;
		bool turf = village ? h2 < 0.97 : h3 < 0.74;
		float spread = 1.0;
		if (village) {
			// ni sur les chemins, ni sur la terre nue de leurs bords (même calcul que ground.gdshader)
			float edge = textureLod(soft_mask, (pos + half_size) / (2.0 * half_size), 0.0).r;
			float bare = smoothstep(0.16, 0.46, edge + (n2 - 0.5) * 0.45);
			keep = step(blocked, 0.2) * step(bare, 0.15 + 0.65 * h3 * h3);
			tall *= 1.0 - 0.45 * bare;
			tall *= turf ? 0.50 : 0.80;           // pelouse tondue, avec une mauvaise herbe par-ci par-là
			if (abs(blocked_at(pos) - 0.1) < 0.04) {
				// friche entre les épaves de la casse : touffes hautes et sèches, par paquets
				turf = false;
				keep = step(blocked, 0.2) * step(0.62 - 0.55 * smoothstep(0.38, 0.62, n3), h2);
				tall = mix(0.7, 1.9, h3 * h3) * mix(0.7, 1.2, n2);
				dye = mix(vec3(1.0), vec3(1.22, 1.10, 0.72), step(0.55, h1));
			}
		} else {
			vec2 uv = ((pos - origin) / 2.0 + 0.5) / 1025.0;
			vec4 g = textureLod(ground, uv, 0.0);
			float crop = textureLod(parcels, uv, 0.0).r;
			base = altitude(pos) - 0.03;
			keep *= step(g.a, 0.42) * step(g.b, 0.45);
			if (g.r > 0.45) {
				keep *= step(0.72, h2);           // quelques touffes dans les sous-bois
				turf = false;
				spread = 0.8;
				dye = vec3(0.60, 0.76, 0.46);
			} else if (g.g > 0.45 && crop > 0.45 && crop <= 0.64) {
				wheat = true;                     // blé mûr
				keep = 1.0 - step(0.42, g.a);
			} else if (g.g > 0.45 && crop > 0.64 && crop <= 0.80) {
				keep *= step(0.93, h2);           // labour : de jeunes pousses isolées
				turf = false;
				spread = 0.52;
				tall *= 0.75;
			} else if (g.g > 0.45 && crop > 0.80) {
				dye = vec3(0.72, 0.86, 0.72);
			} else if (g.g > 0.45 && crop > 0.22 && crop <= 0.45) {
				dye = vec3(1.16, 1.18, 0.85);
				tall *= 0.6;                      // pré fauché
			}
		}
		float press = 1.0;
		for (int i = 0; i < 6; i++) {
			vec2 d = pos - cars[i].xy;
			vec2 f = cars[i].zw;
			vec2 local = vec2(dot(d, vec2(-f.y, f.x)), dot(d, f));
			press = min(press, smoothstep(0.0, 0.35, max(abs(local.x) - 0.92, abs(local.y) - 2.15)));
		}
		keep *= step(0.08, press);
		float wide = fade * keep * mix(0.80, 1.20, h3) * grow * spread * mix(0.55, 1.0, press) * (turf || wheat ? 1.18 : 1.0);
		float high = fade * keep * mix(0.70, 1.25, h1) * tall * mix(0.22, 1.0, press) * mix(1.0, 1.15, grow - 1.0);
		above = wheat ? 0.0 : smoothstep(0.24, 0.62, (CAMERA_POSITION_WORLD.y - base) / max(distance(CAMERA_POSITION_WORLD.xz, pos), 0.05));
		lawnlike = turf && !wheat ? 1.0 : 0.0;
		if (wheat) {
			high = fade * keep * mix(2.45, 2.75, h3) * mix(0.25, 1.0, press);
		} else if (turf) {
			high *= 1.0 - 0.35 * above;
			wide *= 1.0 - 0.25 * above;
		}
		float a = h1 * 6.2831;
		mat2 rot = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		vec3 v = VERTEX * vec3(wide, high, wide);
		v.xz += NORMAL.xz * v.y * (wheat ? 0.12 : (turf ? 0.85 : 0.65)) * (0.6 + 0.8 * h2);
		v.xz = rot * v.xz;
		float push = sin(TIME * 1.7 + pos.x * 0.6 + pos.y * 0.35) * 0.11 + sin(TIME * 3.3 + h2 * 6.0) * 0.04;
		v.x += (push * (0.6 + 1.8 * wind) + (h3 - 0.5) * 0.5) * v.y;
		v.z += (h2 - 0.5) * 0.5 * v.y;
		VERTEX = v + vec3(pos.x, base, pos.y);
		spot = VERTEX;
		vec3 close = textureLod(lawn, pos * 0.42, 5.0).rgb;
		mean = max(dot(close, vec3(0.333)), 0.01);
		float broad = dot(textureLod(lawn, pos * 0.047 + vec2(0.37, 0.11), 2.0).rgb, vec3(0.333));
		soil = meadow(close, broad, textureLod(dry, pos * 0.22, 5.0).rgb, n1, n2) * dye;
		straw = mix(soil * vec3(1.35, 1.15, 0.95), vec3(0.30, 0.235, 0.105), mix(0.35, 0.8, ripe));
		if (wheat) {
			soil = vec3(0.40, 0.285, 0.10) * (0.80 + 0.35 * n3);
			straw = soil * vec3(1.25, 1.18, 1.05);
		}
		soil *= mix(1.0, 0.62, wetness);
		straw *= mix(1.0, 0.68, wetness);
		shade = mix(0.86, 1.14, h2);
		foot = turf ? 0.82 : 0.62;
		vec2 cell_at = wheat ? vec2(0.0, 0.5) : (turf ? vec2(0.5, h1 < 0.5 ? 0.0 : 0.5) : vec2(0.0));
		UV = cell_at + (UV * 0.976 + 0.012) * 0.5;
	}
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 c = texture(tuft, UV);
	vec2 px = UV * vec2(textureSize(tuft, 0));
	float lod = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	float up = smoothstep(0.0, 0.42, c.b);
	vec3 blade = mix(soil * vec3(1.0, 1.08, 0.94), straw, max(0.0, c.g - 0.12) * 0.62) * c.r * 1.85 * shade;
	ALBEDO = mix(soil * foot, blade * mix(0.72, 1.06, c.b), up);          // le pied de la touffe se fond dans le sol
	// le grain photographié du gazon, le même que sur le sol
	float grain = dot(texture(lawn, spot.xz * 0.42 + c.b * vec2(0.031, 0.047)).rgb, vec3(0.333)) / mean;
	ALBEDO *= mix(1.0, clamp(grain, 0.30, 2.0), 0.90 * lawnlike);
	// vu d'en haut, seul le haut des brins dépasse du gazon
	float foot_line = above * mix(0.16, 0.42, lawnlike);
	ALPHA = c.a * (1.0 + lod * 0.45) * smoothstep(foot_line - 0.10, foot_line + 0.02, c.b + 0.02);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.95;
	BACKLIGHT = blade * 0.22 * up;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
