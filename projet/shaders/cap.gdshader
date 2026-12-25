shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Casquette : six panneaux surpiqués, œillets, visière cousue, écusson brodé.
// Calotte : UV.x = tour de tête (0,5 devant), UV.y = hauteur. Visière : UV.x de 2 à 3, UV.y de 0 au bord à 1 (dessous : +2).
uniform vec3 tint : source_color = vec3(0.1);
uniform vec3 thread : source_color = vec3(0.8);
uniform sampler2D weave : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D badge : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform float grease = 0.0;

float line(float d, float half_width) {
	float aa = fwidth(d) + 1e-5;
	return 1.0 - smoothstep(half_width, half_width + aa, abs(d));
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	bool brim = uv.x > 1.6;
	vec2 cm = brim ? vec2((uv.x - 2.0) * 17.0, uv.y * 7.0) : vec2(uv.x * 57.0, uv.y * 20.0);
	vec3 w = texture(weave, cm / 27.0).rgb;
	float near = 1.0 - smoothstep(0.8, 4.0, length(VERTEX));
	vec3 col = tint * (0.86 + (w.b - 0.5) * 0.7 * near);
	float seam = 0.0;
	float stitch = 0.0;
	float height = 0.0;
	float gold = 0.0;
	if (brim) {
		float v = fract(uv.y) + (uv.y >= 0.999 && uv.y < 1.5 || uv.y > 2.99 ? 1.0 : 0.0);
		float d = (v - 0.10) * 7.0;                       // rangs de couture parallèles au bord
		float row = abs(fract(d / 0.85) - 0.5) * 0.85;
		stitch = line(row - 0.0, 0.045) * step(0.0, d) * step(0.28, fract(cm.x / 0.42)) * step(v, 0.985);
		seam = smoothstep(0.30, 0.0, abs(v - 1.0) * 7.0);
	} else {
		float turn = fract(uv.x * 6.0) - 0.5;            // coutures à chaque sixième de tour
		float d = (0.5 - abs(turn)) * 57.0 / 6.0 * clamp(1.15 - uv.y * 1.55, 0.05, 1.0);
		seam = smoothstep(0.22, 0.0, d);
		stitch = line(d - 0.42, 0.045) * step(0.30, fract(cm.y / 0.42));
		float band = (uv.y + 0.05) * 20.0;
		stitch = max(stitch, line(band - 2.6, 0.045) * step(0.30, fract(cm.x / 0.42)));
		// œillet brodé au milieu de chaque panneau
		vec2 hole = vec2(turn * 57.0 / 6.0 * clamp(1.15 - uv.y * 1.55, 0.05, 1.0), (uv.y - 0.44) * 20.0);
		float ring = length(hole);
		stitch = max(stitch, line(ring - 0.33, 0.13));
		col *= 1.0 - 0.9 * smoothstep(0.20, 0.13, ring);
		vec2 b = vec2((uv.x - 0.5) * 57.0 * 0.92, (uv.y - 0.235) * 20.0) / 4.6;
		if (abs(b.x) < 0.5 && abs(b.y) < 0.5) {
			gold = texture(badge, vec2(b.x + 0.5, 0.5 - b.y)).r;
			height = gold * 0.7;
		}
	}
	vec3 yarn = mix(thread, tint * 1.6 + 0.04, 0.35);
	col = mix(col, yarn, stitch * 0.85);
	col = mix(col, thread * (0.75 + 0.5 * step(0.5, fract((cm.x + cm.y) * 5.0)) * near), gold);
	col *= 1.0 - 0.45 * seam;
	if (grease > 0.01) {
		// la visière se salit là où on l'attrape, le bandeau garde la sueur
		float n = texture(noise_texture, cm * 0.022).r * 0.70 + texture(noise_texture, cm * 0.11).r * 0.30;
		float held = brim ? 0.20 * smoothstep(0.55, 0.05, fract(uv.y)) : 0.16 * smoothstep(0.20, 0.0, uv.y);
		col *= mix(vec3(1.0), vec3(0.34, 0.31, 0.28), smoothstep(0.48, 0.92, n + held) * grease);
	}
	ALBEDO = col;
	NORMAL = normalize(NORMAL + TANGENT * (w.r - 0.5) * 0.8 * near + BINORMAL * (w.g - 0.5) * 0.8 * near);
	ROUGHNESS = 0.92 - stitch * 0.2 - gold * 0.35;
	SPECULAR = 0.25;
	RIM = 0.25;
	RIM_TINT = 0.6;
}
