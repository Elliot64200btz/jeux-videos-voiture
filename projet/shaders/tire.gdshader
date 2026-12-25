shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/car_burnt.gdshaderinc"

// Pneu : sculptures de la bande de roulement, flanc strié, boue.
uniform float radius = 0.3;
uniform float width = 0.18;
uniform float tread = 1.0;          // 0 : pneu lisse
uniform float sport = 0.0;
uniform float dirt_amount = 0.0;
uniform float soft = 0.006;          // écrasement normal du pneu au contact du sol, en mètres
uniform float drop = 0.0;            // pneu sous-gonflé : la roue est plus basse d'autant
uniform float mossy = 0.0;           // voiture abandonnée : flancs craquelés et verdis
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
global uniform float wetness;
instance uniform float flat_tire : instance_index(8) = 0.0;    // crevaison : affaissement supplémentaire
varying vec3 pos;

void vertex() {
	pos = VERTEX;
	// pneu brûlé : il ne reste que la carcasse de fils d'acier, tassée sur la jante
	float burnt = smoothstep(0.55, 1.0, panel_burnt);
	VERTEX.yz *= 1.0 - 0.10 * burnt * smoothstep(radius * 0.7, radius, length(VERTEX.yz));
	// le pneu s'écrase sur le sol, sous l'axe de la roue, et son flanc gonfle à cet endroit
	float low = drop + flat_tire;
	float ground = radius - low;
	vec3 at = mat3(MODEL_MATRIX) * VERTEX;
	float down = -at.y;
	float press = smoothstep(ground - 0.075 - low, ground, down);
	float r = length(VERTEX.yz);
	float wall = smoothstep(radius * 0.68, radius * 0.86, r) * (1.0 - smoothstep(radius * 0.965, radius, r) * 0.5);
	if (down > ground - soft) {
		at.y = -ground;
	}
	at += normalize(MODEL_MATRIX[0].xyz) * sign(VERTEX.x) * press * wall * (soft * 0.5 + low * 0.85) * smoothstep(0.28, 0.46, abs(VERTEX.x) / width);
	VERTEX = transpose(mat3(MODEL_MATRIX)) * at;
}

void fragment() {
	float r = length(pos.yz);
	float a = atan(pos.z, pos.y);
	float x = pos.x / width;
	float band = smoothstep(radius - 0.013, radius - 0.007, r) * step(abs(x), 0.47);
	float count = mix(64.0, 40.0, sport);
	float slant = a * count / 6.28318 + abs(x) * mix(2.2, 3.4, sport) + (x > 0.0 ? 0.35 : 0.0);
	float cut = smoothstep(0.36, 0.46, abs(fract(slant) - 0.5)) * step(mix(0.10, 0.17, sport), abs(x));
	float groove = band * cut * tread;
	float near = 1.0 - smoothstep(3.0, 9.0, length(VERTEX));
	float ribs = (1.0 - band) * smoothstep(0.35, 0.5, abs(fract(a * 46.0) - 0.5)) * step(radius * 0.90, r) * near;
	vec3 col = mix(vec3(0.021, 0.021, 0.022), vec3(0.004), groove * mix(0.6, 1.0, near));
	col += ribs * 0.006;
	float mud = dirt_amount * (band * 0.5 + 0.35);
	ALBEDO = mix(col, vec3(0.10, 0.082, 0.058), mud * 0.55);
	if (mossy > 0.01) {
		vec2 uv = vec2(a * 0.9, r * 3.4 + pos.x * 2.0);
		float n = texture(noise_texture, uv).r;
		float split = smoothstep(0.42, 0.50, abs(fract(a * 31.0 + n * 1.6) - 0.5)) * (1.0 - band) * near;
		ALBEDO = mix(ALBEDO, vec3(0.052, 0.050, 0.046), 0.55 * mossy * smoothstep(0.35, 0.7, n));
		ALBEDO = mix(ALBEDO, vec3(0.050, 0.068, 0.022), mossy * 0.6 * smoothstep(0.52, 0.66, n));
		ALBEDO *= 1.0 - split * 0.7 * mossy;
	}
	if (panel_burnt > 0.001) {
		float ash = texture(noise_texture, vec2(a * 1.4, r * 5.0 + pos.x * 3.0)).r;
		float wire = smoothstep(0.30, 0.46, abs(fract(a * 26.0 + pos.x * 30.0) - 0.5));
		vec3 cords = mix(vec3(0.055, 0.050, 0.047), vec3(0.20, 0.088, 0.036), smoothstep(0.35, 0.65, ash)) * (0.45 + 0.75 * wire);
		ALBEDO = mix(ALBEDO, mix(vec3(0.010), cords, smoothstep(0.75, 1.0, panel_burnt)), smoothstep(0.35, 0.65, panel_burnt));
	}
	ROUGHNESS = mix(0.90, 0.78, 1.0 - band) - wetness * 0.35;
	SPECULAR = 0.35;
	AO = mix(1.0, 0.25, groove);
	AO_LIGHT_AFFECT = 0.6;
}
