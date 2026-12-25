shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Feuillage des forêts : mêmes feuilles que dans le village, affichées seulement à la bonne distance.
// INSTANCE_CUSTOM = (teinte, espèce, hasard, taille)

uniform sampler2D leaf : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec2 reach = vec2(0.0, 40.0);
uniform float glow = 0.55;
uniform float sharp = -0.9;           // garde un peu plus de détail que la distance ne le voudrait
uniform float cut = 0.42;
uniform float gain = 0.05;            // les nouveaux rameaux sont assez fournis pour garder leurs trous de loin
global uniform float wind;

varying float shade;
varying float hollow;
varying vec3 nuance;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float d = distance(root.xz, MAIN_CAM_INV_VIEW_MATRIX[3].xz);
	shade = INSTANCE_CUSTOM.x;
	hollow = COLOR.r;
	nuance = mix(vec3(0.70, 0.76, 0.74), vec3(1.26, 1.20, 0.98), COLOR.g);
	if (d < reach.x || d >= reach.y) {
		VERTEX = vec3(0.0);
	} else {
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float height = clamp(VERTEX.y / 4.0, 0.0, 1.0);
		float force = 0.6 + wind * 1.8;
		VERTEX.x += (sin(TIME * 1.1 + at.x * 0.35 + at.z * 0.21) * 0.055 * height + sin(TIME * 3.7 + at.x * 2.1 + at.y * 1.7) * 0.014) * force;
		VERTEX.z += cos(TIME * 0.9 + at.z * 0.3) * 0.035 * height * force;
	}
}

void fragment() {
	vec4 c = texture(leaf, UV, sharp);
	// de loin, la moyenne des feuilles et des trous ferait disparaître le feuillage : on compense
	vec2 px = UV * vec2(textureSize(leaf, 0));
	float lod = max(0.0, 0.25 * log2(max(1e-6, dot(dFdx(px), dFdx(px)) * dot(dFdy(px), dFdy(px)))) + sharp);
	// un rameau vu par la tranche s'efface, sinon il dessine une grande lame
	float facing = abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), normalize(VERTEX)));
	vec3 col = c.rgb * tint * nuance * shade;
	// sous les branches, la lumière a déjà traversé des feuilles : elle est verte, pas bleue comme le ciel
	col *= mix(vec3(1.12, 1.0, 0.50), vec3(1.0, 1.0, 0.92), hollow);
	ALBEDO = col * mix(0.30, 1.05, hollow);
	ALPHA = c.a * (1.0 + lod * gain) * smoothstep(0.10, 0.36, facing);
	ALPHA_SCISSOR_THRESHOLD = cut;
	ROUGHNESS = 0.85;
	BACKLIGHT = col * glow * hollow;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
