shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;

// Flammes : planches d'images tirées d'une simulation (outils/feu.py), posées sur des panneaux debout tournés vers la caméra.
// Planche : R lumière, G suie, B et A mouvement à l'écran, qui sert à glisser d'une image à la suivante sans saccade.
// Chaque panneau : VERTEX sa place dans la voiture, UV son coin, UV2 sa taille en mètres,
// CUSTOM0 (décalage dans la boucle, niveau où il naît, niveau où il est entier, planche : 0 grand feu, 1 frange ; + 2 : à l'envers).
uniform sampler2D grand : filter_linear_mipmap, repeat_disable;
uniform sampler2D frange : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform float level = 0.0;
uniform vec3 lean = vec3(0.0);        // vent et vitesse : de combien les flammes se couchent, en part de leur hauteur
uniform float shift = 0.0;            // chaque voiture brûle à son moment
uniform float power = 1.0;

varying flat vec4 card;
varying flat float alive;
varying float height;

void vertex() {
	card = CUSTOM0;
	alive = smoothstep(card.y, card.z, level);
	// voiture sur le toit : les flammes sortent du dessous, qui est passé en haut
	vec3 base = vec3(VERTEX.x, mix(VERTEX.y, min(VERTEX.y, 0.42), smoothstep(0.1, -0.6, normalize(MODEL_MATRIX[1].xyz).y)), VERTEX.z);
	vec3 at = (MODEL_MATRIX * vec4(base, 1.0)).xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	float far = max(length(to_eye), 0.01);
	to_eye /= far;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to_eye) + vec3(1e-4, 0.0, 0.0));
	// vues de haut, les flammes se tournent un peu vers l'œil au lieu de s'écraser
	vec3 up = normalize(vec3(0.0, 1.0, 0.0) + INV_VIEW_MATRIX[1].xyz * 0.9 * abs(to_eye.y));
	vec2 size = UV2 * mix(0.35, 1.0, alive) * step(0.001, alive);
	height = UV.y;
	vec3 p = at + side * (UV.x - 0.5) * size.x + (up * (UV.y - 0.04) + lean * UV.y * UV.y) * size.y;
	p += to_eye * min(0.22, far * 0.3);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

vec4 cell(int sheet, vec2 at, float n) {
	vec2 q = (vec2(mod(n, 8.0), floor(n / 8.0)) + clamp(at, vec2(0.004), vec2(0.996))) / 8.0;
	// la finesse se choisit d'après la planche entière : pas de trait au bord d'une image
	return sheet == 0 ? textureGrad(grand, q, dFdx(at) / 8.0, dFdy(at) / 8.0) : textureGrad(frange, q, dFdx(at) / 8.0, dFdy(at) / 8.0);
}

void fragment() {
	int kind = int(card.w + 0.5);
	int sheet = kind & 1;
	vec2 uv = vec2(kind > 1 ? 1.0 - UV.x : UV.x, 1.0 - UV.y);
	// une petite flamme bat plus vite qu'un grand feu
	float speed = (sheet == 0 ? 0.390625 : 0.46875) * mix(1.35, 1.0, alive);
	float t = fract(TIME * speed + card.x + shift) * 64.0;
	float now = floor(t);
	float next = mod(now + 1.0, 64.0);
	float k = t - now;
	vec2 go = (cell(sheet, uv, now).ba - 0.5) * 0.28;
	vec2 come = (cell(sheet, uv, next).ba - 0.5) * 0.28;
	vec2 a = cell(sheet, uv - go * k, now).rg;
	vec2 b = cell(sheet, uv + come * (1.0 - k), next).rg;
	vec2 s = mix(a, b, k);
	float light = -log(max(1.0 - s.r * s.r, 0.02));
	float fade = smoothstep(0.0, 0.25, alive);

	// contact doux avec la tôle et la route
	float scene = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	fade *= smoothstep(0.0, 0.30, gap) * smoothstep(0.25, 0.9, -VERTEX.z);

	light *= fade;
	float soot = s.g * fade;
	// rouge sombre au bout des flammes, orangé, jaune puis presque blanc au cœur
	vec3 hot = 1.0 - exp(-light * vec3(2.6, 0.74, 0.115));
	ALBEDO = hot * hot * vec3(2.5, 2.15, 1.9) * power * (1.0 - 0.45 * soot);
	ALPHA = clamp(1.0 - exp(-light * 0.85) * (1.0 - 0.72 * soot), 0.0, 1.0);
}
