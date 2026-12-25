shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/car_deform.gdshaderinc"
#include "res://shaders/car_burnt.gdshaderinc"

// Plastique de feu : prismes moulés, lumière intérieure quand l'ampoule s'allume.
uniform vec4 albedo : source_color = vec4(0.45, 0.01, 0.01, 1.0);
uniform vec4 glow : source_color = vec4(1.0, 0.03, 0.02, 1.0);
uniform float glow_strength = 0.0;
uniform float glow_left = 0.0;      // clignotants : un côté à la fois
uniform float glow_right = 0.0;
uniform float dirt_amount = 0.0;
uniform float rear_only = 0.0;     // feux de recul : pas les antibrouillards avant
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform sampler2D dice_texture : filter_linear_mipmap, repeat_enable;
instance uniform float part_worn : instance_index(4) = 0.0;      // plastique cassé : morceaux manquants
instance uniform float panel_growth : instance_index(6) = 0.0;
instance uniform float part_glow : instance_index(5) = 1.0;

void vertex() {
	car_pos = VERTEX + part_offset;
	car_nor = NORMAL;
	deform(VERTEX, NORMAL, car_pos);
}

void fragment() {
	vec2 uv = vec2(abs(car_nor.x) > 0.75 ? car_pos.z : car_pos.x, car_pos.y) * 95.0;
	vec2 q = abs(fract(uv) - 0.5);
	float prism = max(q.x, q.y) * 2.0;
	float near = 1.0 - smoothstep(4.0, 14.0, length(VERTEX));
	float light = glow_strength * mix(1.0, step(1.0, car_pos.z), rear_only) + (car_pos.x < 0.0 ? glow_left : glow_right);
	float hot = 0.45 + 0.75 * pow(1.0 - clamp(length(fract(uv * 0.09) - 0.5) * 1.4, 0.0, 1.0), 2.0);
	float crumpled;
	vec2 rub;
	float broken = max(hit(car_pos, crumpled, rub), rub.x * 0.7) * 0.5;
	vec3 col = albedo.rgb * (0.65 + 0.5 * mix(0.5, prism, near));
	if (part_worn > 0.05) {
		vec2 at = vec2(abs(car_nor.x) > 0.75 ? car_pos.z : car_pos.x, car_pos.y);
		vec3 dice = texture(dice_texture, at * 0.95 + 0.13).rgb;
		float lost = texture(noise_texture, at * 2.0 + 0.7).r * 0.75 + dice.g * 0.35;
		if (lost < part_worn * 0.80) {
			discard;
		}
		float rim = smoothstep(0.10, 0.0, lost - part_worn * 0.80) * dice.r;
		col = mix(col, col * 0.3 + vec3(0.30, 0.25, 0.24), max(rim, smoothstep(0.8, 1.0, dice.r) * part_worn * 0.45));
		broken = max(broken, part_worn * 0.5);
	}
	float matte = 0.0;
	float around = texture(noise_texture, car_pos.xy * 1.9 + car_pos.z).r;
	if (!burn_soft(car_pos, normalize(car_nor), around, texture(noise_texture, car_pos.xy * 9.0 + car_pos.z).r, col, matte)) {
		discard;
	}
	float film = dirt_amount * 0.35 * smoothstep(0.95, 0.2, car_pos.y);
	ALBEDO = mix(col, vec3(0.155, 0.125, 0.088), film);
	float green = panel_growth * smoothstep(0.30, 0.75, texture(noise_texture, car_pos.zy * 1.9 + car_pos.x).r + 0.15);
	ALBEDO = mix(ALBEDO, vec3(0.060, 0.075, 0.028), green * 0.62);
	ROUGHNESS = min(0.10 + dirt_amount * 0.25 + green * 0.5 + matte, 1.0);
	SPECULAR = 0.65 * (1.0 - matte * 0.7);
	CLEARCOAT = 0.6 * (1.0 - green) * (1.0 - matte);
	CLEARCOAT_ROUGHNESS = 0.03;
	EMISSION = glow.rgb * light * hot * (0.55 + 0.6 * prism) * (1.0 - broken * 0.6) * part_glow * (1.0 - smoothstep(0.2, 0.5, panel_burnt));
}
