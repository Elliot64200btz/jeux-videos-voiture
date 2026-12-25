shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;
#include "res://shaders/car_deform.gdshaderinc"
#include "res://shaders/car_burnt.gdshaderinc"

// Verre : teinte, reflets, crasse balayée par les essuie-glaces, gouttes, étoiles du pare-brise feuilleté
// et vitres trempées qui tombent en miettes en laissant des dents dans le joint.
uniform vec4 tint : source_color = vec4(0.012, 0.022, 0.026, 1.0);
uniform float opacity = 0.30;
uniform float dirt_amount = 0.0;
uniform float flutes = 0.0;        // stries des vieilles glaces de phare
uniform float glass_state[8];      // par vitre : 0 intacte, 1 tombée (1 pare-brise, 2 lunette, 3-4 arrière d/g, 5-6 avant d/g)
uniform vec4 stars[4];             // impacts du pare-brise : position, rayon
uniform int star_count = 0;
uniform vec4 wiper = vec4(0.10, -0.52, 0.0, 0.0);   // pivots (x, x), hauteur et recul de la base du pare-brise
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform sampler2D star_texture : filter_linear_mipmap, repeat_disable;     // fissures.png
uniform sampler2D dice_texture : filter_linear_mipmap, repeat_enable;      // verre_trempe.png
uniform sampler2D moss_texture : source_color, filter_linear_mipmap, repeat_enable;
instance uniform float part_worn : instance_index(4) = 0.0;                // optique cassée
instance uniform float panel_growth : instance_index(6) = 0.0;

varying float edge;
varying flat float window;

void vertex() {
	edge = COLOR.r;
	window = floor(COLOR.b * 8.0 + 0.5);
	car_pos = VERTEX + part_offset;
	car_nor = NORMAL;
	deform(VERTEX, NORMAL, car_pos);
}

float sector(vec2 at, float pivot, float reach) {
	vec2 q = vec2(at.x - pivot, at.y - 0.015);
	float r = length(q);
	float a = atan(q.y, q.x);
	return smoothstep(0.10, 0.12, r) * (1.0 - smoothstep(reach - 0.02, reach, r)) * smoothstep(0.06, 0.10, a) * (1.0 - smoothstep(1.78, 1.84, a));
}

void fragment() {
	vec3 facing_car = normalize(car_nor);
	bool sideways = abs(facing_car.x) > 0.6;
	// lunette et pare-brise penchés : la longueur suit la pente, sinon les éclats s'étirent en glaçons
	float lean = clamp(abs(facing_car.y) / max(length(facing_car.yz), 0.01), 0.0, 1.0);
	vec2 flat_uv = sideways ? car_pos.zy : (lean > 0.62 ? car_pos.xz : car_pos.xy) * vec2(1.0, 1.0 / max(lean > 0.62 ? lean : sqrt(1.0 - lean * lean), 0.6));
	int id = int(window + 0.5);
	float state = flutes > 0.0 ? 0.0 : glass_state[clamp(id, 0, 7)];
	float n = texture(noise_texture, car_pos.zy * 0.8 + car_pos.x).r;
	float fine = texture(noise_texture, flat_uv * 5.0).r;

	float crack = 0.0;
	float milk = 0.0;
	float glint = 0.0;
	float soot = 0.0;
	if (panel_burnt > 0.001) {
		// la vitre s'enfume, puis tombe : les optiques fondent, le pare-brise s'affaisse en lambeaux noirs
		float go = fire_front(car_pos, n) + (flutes > 0.0 ? 0.25 : 0.35);
		soot = smoothstep(0.10, 0.62, go + (fine - 0.5) * 0.3);
		if (go > (flutes > 0.0 ? 0.70 : 1.02) + (fine - 0.5) * 0.30 + edge * 0.35) {
			discard;
		}
	}
	if (id == 1) {
		vec2 at = vec2(car_pos.x, length(car_pos.yz - wiper.zw) * sign(car_pos.y - wiper.z));
		for (int i = 0; i < star_count; i++) {
			vec2 c = vec2(stars[i].x, length(stars[i].yz - wiper.zw));
			vec2 q = (at - c) / stars[i].w;
			float a = float(i) * 2.1 + stars[i].x * 7.0;
			q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * q;
			if (max(abs(q.x), abs(q.y)) < 1.0) {
				vec3 t = texture(star_texture, q * 0.5 + 0.5).rgb;
				crack = max(crack, t.r);
				milk = max(milk, t.g);
				glint += t.b - 0.5;
			}
		}
	} else if (state > 0.02) {
		// verre trempé : il se fend en dés, puis tombe ; il reste des dents le long du joint
		vec3 dice = texture(dice_texture, flat_uv * 3.6).rgb;
		float teeth = 0.50 + 0.42 * (texture(noise_texture, flat_uv * 1.3 + 0.2).r - 0.5) * 2.0 + (dice.g - 0.5) * 0.16;
		if (state > 0.98 && edge < teeth) {
			discard;
		}
		crack = dice.r * 0.85;
		milk = 0.10 + 0.35 * dice.g * dice.g;
		glint = dice.g - 0.5;
	} else if (part_worn > 0.05) {
		// glace d'optique : morceaux manquants et fêlures
		vec3 dice = texture(dice_texture, flat_uv * 1.05).rgb;
		float lost = texture(noise_texture, flat_uv * 2.2 + 0.4).r * 0.75 + dice.g * 0.35;
		if (lost < part_worn * 0.82) {
			discard;
		}
		crack = dice.r * smoothstep(0.12, 0.0, lost - part_worn * 0.82) + smoothstep(0.75, 1.0, dice.r) * part_worn * 0.4;
	}

	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 5.0);
	float grime = dirt_amount;
	float moss = 0.0;
	vec3 lawn = vec3(0.0);
	if (panel_growth > 0.01) {
		lawn = texture(moss_texture, flat_uv * 3.1).rgb;
		float wet = edge * 0.75 * (0.4 + 0.6 * smoothstep(0.0, 0.5, facing_car.y + 0.3)) + n * 0.30 + fine * 0.14;
		moss = smoothstep(1.12 - 0.36 * panel_growth, 1.18 - 0.36 * panel_growth, wet);
		grime = max(grime, panel_growth * (0.75 + 0.7 * edge));
	}
	float film = clamp(grime * (0.18 + 0.34 * n + 0.22 * edge + 0.25 * (fine - 0.4) * step(0.01, panel_growth)), 0.0, 0.9) * (1.0 - wetness * 0.5);
	if (id == 1) {
		// arcs balayés par les essuie-glaces : on y voit clair
		vec2 at = vec2(car_pos.x, length(car_pos.yz - wiper.zw));
		float clean = max(sector(at, wiper.x, 0.56), sector(at, wiper.y, 0.58));
		film *= 1.0 - clean * 0.86;
		moss *= 1.0 - clean;
	}
	vec3 col = mix(tint.rgb, mix(vec3(0.20, 0.175, 0.14), vec3(0.105, 0.120, 0.055), clamp(panel_growth, 0.0, 1.0) * 0.7), film);
	col = mix(col, vec3(0.72, 0.78, 0.77), clamp(crack + milk, 0.0, 1.0));
	col = mix(col, lawn * 0.9, moss);
	ALBEDO = mix(col, vec3(0.014, 0.012, 0.011), soot);
	ALPHA = clamp(max(max(opacity + fresnel * 0.68 + film * 0.75, crack * 0.88), max(max(milk * 0.92, moss), soot * 0.94)), 0.0, 1.0);
	ROUGHNESS = 0.03 + film * 0.5 + max(crack, milk) * 0.4 + moss * 0.9 + soot * 0.6;
	SPECULAR = 0.75 * (1.0 - max(moss * 0.7, soot * 0.8));
	METALLIC = 0.0;
	if (glint != 0.0) {
		// chaque éclat renvoie la lumière sous un angle un peu différent
		NORMAL = normalize(NORMAL + (normalize(dFdx(VERTEX)) * glint + normalize(dFdy(VERTEX)) * (fract(glint * 7.3) - 0.5)) * 0.16);
	}
	if (flutes > 0.0) {
		float wave = sin(car_pos.x * flutes) * 0.075 * (1.0 - smoothstep(1.5, 4.5, length(VERTEX)));
		NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX * vec3(wave, 0.0, 0.0));
	}
	if (wetness > 0.02) {
		// gouttes : deux semis de tailles et de places au hasard ; de loin, elles se fondent en un léger voile
		float close = 1.0 - smoothstep(2.5, 7.0, length(VERTEX));
		vec2 slope = vec2(0.0);
		float drop = 0.0;
		for (int k = 0; k < 2; k++) {
			vec2 uv = flat_uv * (k == 0 ? 78.0 : 36.0);
			uv.x += fract(sin(floor(uv.y) * 12.9898) * 43758.5);
			vec2 cell = floor(uv) + float(k) * 31.0;
			vec4 rnd = fract(sin(vec4(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)), dot(cell, vec2(419.2, 371.9)), dot(cell, vec2(85.3, 512.7)))) * 43758.5);
			float size = mix(0.09, 0.34, rnd.z * rnd.z);
			vec2 q = (fract(uv) - size - rnd.xy * (1.0 - 2.0 * size)) / size;
			float d = (1.0 - smoothstep(0.55, 1.0, length(q))) * step(rnd.w, wetness * 0.55);
			slope += q * d;
			drop = max(drop, d);
		}
		drop *= close;
		NORMAL = normalize(NORMAL + (normalize(dFdx(VERTEX)) * slope.x + normalize(dFdy(VERTEX)) * -slope.y) * close * 0.8);
		ALPHA = max(ALPHA, max(drop * 0.35, (1.0 - close) * wetness * 0.12));
		ALBEDO = mix(ALBEDO, vec3(0.45, 0.50, 0.52), drop * 0.4);
	}
	// sol reflété sous l'horizon (l'émission est ensuite pondérée par l'opacité)
	EMISSION = ground_light * ground_mirror(mat3(INV_VIEW_MATRIX) * VIEW, mat3(INV_VIEW_MATRIX) * NORMAL, car_pos.y, 0.0)
		* (0.05 + 0.95 * fresnel) * (1.0 - film) * (1.0 - moss) * (1.0 - soot) / max(ALPHA, 0.2);
}
