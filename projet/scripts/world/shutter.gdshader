shader_type spatial;
// Volets de bois : à lames inclinées (persiennes) ou pleins, avec leur écharpe en Z.

uniform vec3 tint : source_color = vec3(0.1, 0.2, 0.4);
uniform bool slats = true;
uniform vec2 size = vec2(0.46, 1.32);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
global uniform float wetness;
#include "res://scripts/world/facade.gdshaderinc"

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wall_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(up, wall_n) + vec3(1e-5, 0.0, 0.0));
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * size;
	vec2 h = size * 0.5;
	vec2 tilt = vec2(0.0);
	float dark = 1.0;
	float far = smoothstep(10.0, 40.0, length(VERTEX));
	if (slats) {
		for (int k = 0; k < 2; k++) {
			vec2 low = vec2(-h.x + 0.05, k == 0 ? -h.y + 0.07 : 0.035);
			vec2 high = vec2(h.x - 0.05, k == 0 ? -0.035 : h.y - 0.06);
			if (inside_box(p, low, high) > 0.5) {
				float f = fract((p.y - low.y) / 0.042);
				tilt.y = mix(0.75, 0.0, far);
				dark = mix(mix(0.22, 1.0, smoothstep(0.0, 0.30, f)), 0.80, far);
				dark *= mix(0.6, 1.0, smoothstep(0.0, 0.012, min(p.x - low.x, high.x - p.x)));
			}
		}
	} else {
		float plank = fract((p.x + h.x) / 0.115);
		dark = mix(0.35, 1.0, smoothstep(0.0, 0.07, min(plank, 1.0 - plank)));
		float bars = min(abs(p.y - h.y * 0.62), abs(p.y + h.y * 0.62));
		float brace = abs(p.x * 0.96 - (p.y / (h.y * 0.62)) * h.x * 0.80 * 0.96) * 0.95;
		float on = max(step(bars, 0.045), step(brace, 0.040) * step(abs(p.y), h.y * 0.62));
		float edge = min(abs(bars - 0.045), mix(1.0, abs(brace - 0.040), step(abs(p.y), h.y * 0.62)));
		dark = mix(dark, 1.06, on) * mix(0.62, 1.0, smoothstep(0.0, 0.010, edge));
	}
	float wear = texture(noise, vec2(dot(at, side) * 0.9, at.y * 0.23)).r;
	vec3 col = tint * mix(0.82, 1.22, wear);
	col = mix(col, vec3(dot(col, vec3(0.33))) * 1.5 + 0.03, 0.22 + 0.18 * smoothstep(0.5, 0.75, wear));   // peinture passée
	vec3 n = normalize(wall_n + side * tilt.x + up * tilt.y * 0.6);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col * dark * mix(1.0, 0.75, wetness);
	ROUGHNESS = mix(0.62, 0.35, wetness);
}
