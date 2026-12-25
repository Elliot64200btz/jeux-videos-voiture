shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://shaders/car_deform.gdshaderinc"
#include "res://shaders/car_burnt.gdshaderinc"

// Plaque d'immatriculation : fond blanc réfléchissant, bandes bleues et numéro.
uniform int glyphs[9];
uniform sampler2D atlas : filter_linear_mipmap_anisotropic;
uniform vec3 center_f;
uniform vec3 right_f = vec3(-1.0, 0.0, 0.0);
uniform vec3 up_f = vec3(0.0, 1.0, 0.0);
uniform vec3 center_r;
uniform vec3 right_r = vec3(1.0, 0.0, 0.0);
uniform vec3 up_r = vec3(0.0, 1.0, 0.0);
uniform float dirt_amount = 0.0;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;

void vertex() {
	car_pos = VERTEX + part_offset;
	car_nor = NORMAL;
	deform(VERTEX, NORMAL, car_pos);
	// la plaque passe devant le pare-chocs froissé derrière elle
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	seen.xyz *= 1.0 - 0.045 / max(length(seen.xyz), 0.5);
	POSITION = PROJECTION_MATRIX * seen;
}

float glyph(int g, vec2 uv, float far) {
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return 0.0;
	}
	vec2 cell = vec2(float(g % 8), float(g / 8));
	return textureLod(atlas, (cell + uv) / vec2(8.0, 5.0), clamp(log2(far) - 1.0, 0.0, 4.0)).r;
}

void fragment() {
	float far = max(length(VERTEX), 0.1);
	bool front = car_pos.z < 0.0;
	vec3 d = car_pos - (front ? center_f : center_r);
	vec2 q = vec2(dot(d, front ? right_f : right_r), dot(d, front ? up_f : up_r));
	vec3 col = vec3(0.80, 0.80, 0.78);
	float band = step(0.222, abs(q.x));
	col = mix(col, vec3(0.010, 0.045, 0.30), band);
	float ink = 0.0;
	vec2 t = vec2((q.x + 0.207) / 0.046, 0.5 - q.y / 0.080);
	int i = int(floor(t.x));
	if (i >= 0 && i < 9) {
		ink = glyph(glyphs[i], vec2(fract(t.x), t.y), far);
	}
	col = mix(col, vec3(0.008), ink);
	if (band > 0.5) {
		vec2 b = vec2((abs(q.x) - 0.241) * sign(q.x), q.y);
		float mark = 0.0;
		if (q.x < 0.0) {
			mark = glyph(5, vec2(0.5 + b.x / 0.017, 0.5 - (b.y + 0.026) / 0.028), far);
			vec2 s = b - vec2(0.0, 0.022);
			float a = atan(s.y, s.x) * 12.0 / 6.28318;
			vec2 star = vec2((fract(a) - 0.5) * 0.0062, length(s) - 0.0115);
			vec3 gold = vec3(0.75, 0.60, 0.02);
			col = mix(col, gold, 1.0 - smoothstep(0.0012, 0.0019, length(star)));
		}
		col = mix(col, vec3(0.85), mark);
	}
	float n = texture(noise_texture, car_pos.xy * 1.9).r;
	float dirt = clamp(dirt_amount * (0.15 + n * 0.75 + smoothstep(0.03, -0.06, q.y) * 0.35), 0.0, 0.85);
	float matte = 0.0;
	if (!burn_soft(car_pos, vec3(0.0, 0.0, 1.0), n, texture(noise_texture, car_pos.xy * 7.0).r, col, matte)) {
		discard;
	}
	ALBEDO = mix(col, vec3(0.155, 0.125, 0.088), dirt * 0.7 * (1.0 - matte));
	ROUGHNESS = min(0.35 + dirt * 0.5 + matte * 0.6, 1.0);
	SPECULAR = 0.5;
}
